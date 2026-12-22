# ----
# Project-owned Redshift Serverless (FR-023), off by default
# ----

# Redshift Serverless needs subnets in at least three Availability Zones
data "aws_subnet" "redshift" {
  for_each = local.redshift_serverless_enabled ? { for i, id in local.redshift_subnet_ids : tostring(i) => id } : {}

  id = each.value
}

data "aws_vpc" "this" {
  count = local.redshift_serverless_enabled ? 1 : 0

  id = local.ctx.vpc_id
}

# S3 for COPY and UNLOAD through the gateway endpoint (enhanced VPC routing)
data "aws_ec2_managed_prefix_list" "s3" {
  count = local.redshift_serverless_enabled ? 1 : 0

  name = "com.amazonaws.${local.ctx.region}.s3"
}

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

# With enhanced VPC routing all traffic stays in the VPC: S3 through the gateway endpoint, other AWS
# APIs (KMS, STS, Secrets Manager) through interface endpoints in the VPC
resource "aws_vpc_security_group_egress_rule" "redshift_s3" {
  count = local.redshift_serverless_enabled ? 1 : 0

  security_group_id = aws_security_group.redshift[0].id
  description       = "HTTPS to S3 (gateway endpoint)"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  prefix_list_id    = data.aws_ec2_managed_prefix_list.s3[0].id
}

resource "aws_vpc_security_group_egress_rule" "redshift_vpc_endpoints" {
  count = local.redshift_serverless_enabled ? 1 : 0

  security_group_id = aws_security_group.redshift[0].id
  description       = "HTTPS to interface VPC endpoints"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = data.aws_vpc.this[0].cidr_block
}

resource "aws_redshiftserverless_workgroup" "this" {
  count = local.redshift_serverless_enabled ? 1 : 0

  workgroup_name       = local.project_slug
  namespace_name       = aws_redshiftserverless_namespace.this[0].namespace_name
  base_capacity        = local.redshift_base_capacity
  max_capacity         = local.redshift_base_capacity * 4
  subnet_ids           = local.redshift_subnet_ids
  security_group_ids   = [aws_security_group.redshift[0].id]
  publicly_accessible  = false
  enhanced_vpc_routing = true

  config_parameter {
    parameter_key   = "require_ssl"
    parameter_value = "true"
  }

  tags = local.common_tags

  lifecycle {
    precondition {
      condition     = length(distinct([for s in data.aws_subnet.redshift : s.availability_zone])) >= 3
      error_message = "Redshift Serverless needs subnets in at least three Availability Zones. Set redshift_config.subnet_ids to private subnets spanning three AZs in the domain VPC."
    }
  }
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
