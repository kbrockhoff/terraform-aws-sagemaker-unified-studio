# ----
# Project-owned Redshift Serverless (FR-023), off by default
# ----

resource "aws_redshiftserverless_namespace" "this" {
  count = local.redshift_serverless_enabled ? 1 : 0

  namespace_name                   = local.project_slug
  db_name                          = var.redshift_config.database_name
  admin_username                   = "admin"
  manage_admin_password            = true
  kms_key_id                       = local.ctx.kms_key_arn
  admin_password_secret_kms_key_id = local.ctx.kms_key_arn
  log_exports                      = ["userlog", "connectionlog", "useractivitylog"]

  tags = merge(local.common_data_tags, {
    # Lets the domain's manage-access role read the managed admin secret
    AmazonDataZoneDomain = local.ctx.domain_id
  })
}

resource "aws_security_group" "redshift" {
  count = local.redshift_serverless_enabled ? 1 : 0

  name        = "${local.project_slug}-redshift"
  description = "Redshift Serverless for project ${var.project_name}: SQL from the domain subnets only"
  vpc_id      = local.ctx.vpc_id

  tags = merge(local.common_tags, {
    Name = "${local.project_slug}-redshift"
  })
}

resource "aws_vpc_security_group_ingress_rule" "redshift" {
  for_each = local.redshift_serverless_enabled ? toset(local.ctx.subnet_cidrs) : toset([])

  security_group_id = aws_security_group.redshift[0].id
  description       = "SQL from domain subnet ${each.value}"
  ip_protocol       = "tcp"
  from_port         = 5439
  to_port           = 5439
  cidr_ipv4         = each.value
}

resource "aws_redshiftserverless_workgroup" "this" {
  count = local.redshift_serverless_enabled ? 1 : 0

  workgroup_name       = local.project_slug
  namespace_name       = aws_redshiftserverless_namespace.this[0].namespace_name
  base_capacity        = local.redshift_base_capacity
  max_capacity         = local.redshift_base_capacity * 4
  subnet_ids           = local.ctx.subnet_ids
  security_group_ids   = [aws_security_group.redshift[0].id]
  publicly_accessible  = false
  enhanced_vpc_routing = true

  config_parameter {
    parameter_key   = "require_ssl"
    parameter_value = "true"
  }

  tags = local.common_tags
}

# Caps monthly spend at base capacity running around the clock (base RPU x 730 hours); bursts to
# max capacity count against the same limit
resource "aws_redshiftserverless_usage_limit" "this" {
  count = local.redshift_serverless_enabled ? 1 : 0

  resource_arn  = aws_redshiftserverless_workgroup.this[0].arn
  usage_type    = "serverless-compute"
  period        = "monthly"
  amount        = local.redshift_base_capacity * 730
  breach_action = "deactivate"
}
