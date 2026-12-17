# AWS account, partition, and region data sources
data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

# ----
# Network (FR-032)
# ----

# Subnets selected by network classification tag when none are given explicitly
data "aws_subnets" "selected" {
  count = var.enabled && length(var.network_config.subnet_ids) == 0 ? 1 : 0

  filter {
    name   = "vpc-id"
    values = [var.network_config.vpc_id]
  }

  tags = {
    (var.networktags_name) = var.network_config.networktags_value
  }
}

# Keyed by position: explicit subnet IDs may be unknown at plan (subnets created alongside)
data "aws_subnet" "selected" {
  for_each = var.enabled ? { for i, id in local.subnet_ids : tostring(i) => id } : {}

  id = each.value
}

# ----
# Lakehouse identity (FR-017)
# ----

data "aws_ssoadmin_application" "lakehouse" {
  count = var.enabled && var.lakehouse_config.enabled && var.lakehouse_config.identity_center_application_arn != "" ? 1 : 0

  application_arn = var.lakehouse_config.identity_center_application_arn
}
