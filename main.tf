# ----
# SageMaker Unified Studio domain (FR-001, FR-002)
# ----

locals {
  domain_name = var.domain_name != "" ? var.domain_name : "${local.name_prefix}-studio"

  domain_id           = try(awscc_datazone_domain.main[0].domain_id, "")
  root_domain_unit_id = try(awscc_datazone_domain.main[0].root_domain_unit_id, "")

  # awscc takes tags as a set of key/value objects
  awscc_data_tags = [for k, v in local.common_data_tags : { key = k, value = v }]
}

resource "awscc_datazone_domain" "main" {
  count = var.enabled ? 1 : 0

  name                  = local.domain_name
  description           = var.domain_description != "" ? var.domain_description : null
  domain_version        = "V2"
  domain_execution_role = local.domain_execution_role_arn
  service_role          = local.domain_service_role_arn
  kms_key_identifier    = local.kms_key_id

  # Explicit Identity Center instance (FR-017) and manual assignment: only listed groups and users
  single_sign_on = {
    type             = "IAM_IDC"
    user_assignment  = "MANUAL"
    idc_instance_arn = var.identity_config.instance_arn
  }

  tags = local.awscc_data_tags

  # Roles and their policy attachments exist before the domain and are removed after it
  depends_on = [module.integration_roles, terraform_data.network_guard, terraform_data.identity_guard]
}

# ----
# Domain access (FR-002, FR-005)
# ----

resource "awscc_datazone_group_profile" "this" {
  for_each = var.enabled ? toset(var.identity_config.group_ids) : toset([])

  domain_identifier = local.domain_id
  group_identifier  = each.value
  status            = "ASSIGNED"
}

resource "aws_datazone_user_profile" "this" {
  for_each = var.enabled ? toset(var.identity_config.user_ids) : toset([])

  domain_identifier = local.domain_id
  user_identifier   = each.value
  user_type         = "SSO_USER"
  status            = "ASSIGNED"
}

# Project creators may create projects in the root domain unit. Also required before the admin
# project can be created (aws-ia domain-management-portal pattern).
resource "awscc_datazone_policy_grant" "create_project" {
  for_each = var.enabled ? toset(var.identity_config.project_creator_group_ids) : toset([])

  domain_identifier = local.domain_id
  entity_type       = "DOMAIN_UNIT"
  entity_identifier = local.root_domain_unit_id
  policy_type       = "CREATE_PROJECT"

  detail = {
    create_project = {
      include_child_domain_units = true
    }
  }

  principal = {
    group = {
      group_identifier = each.value
    }
  }

  depends_on = [awscc_datazone_group_profile.this]
}

# ----
# Input guards that need data sources
# ----

resource "terraform_data" "network_guard" {
  count = var.enabled ? 1 : 0

  lifecycle {
    precondition {
      condition     = length(local.subnet_azs) >= 2
      error_message = "The domain needs private subnets in at least two Availability Zones; found ${length(local.subnet_azs)}. Set network_config.subnet_ids or tag subnets ${var.networktags_name} = ${var.network_config.networktags_value}."
    }
    precondition {
      condition     = alltrue([for s in data.aws_subnet.selected : s.vpc_id == var.network_config.vpc_id])
      error_message = "Every subnet must be in network_config.vpc_id (${var.network_config.vpc_id})."
    }
  }
}

# The domain and the lakehouse must use the same Identity Center instance, so that lakehouse grants to
# Identity Center groups apply to the same people in the studio (FR-017).
resource "terraform_data" "identity_guard" {
  count = length(data.aws_ssoadmin_application.lakehouse)

  lifecycle {
    precondition {
      condition     = data.aws_ssoadmin_application.lakehouse[0].instance_arn == var.identity_config.instance_arn
      error_message = "The lakehouse Identity Center application belongs to ${data.aws_ssoadmin_application.lakehouse[0].instance_arn}, but identity_config.instance_arn is ${var.identity_config.instance_arn}. Both must use the same instance."
    }
  }
}
