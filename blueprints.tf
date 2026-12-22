# ----
# Domain-level blueprint configurations and blueprint grants (FR-008, FR-010, FR-011)
# ----

data "aws_datazone_environment_blueprint" "this" {
  for_each = local.enabled_blueprints

  domain_id = local.domain_id
  name      = each.value
  managed   = true
}

locals {
  # Blueprints that run in the VPC get network and storage parameters for this region
  vpc_regional_parameters = {
    (local.region) = {
      VpcId      = var.network_config.vpc_id
      Subnets    = join(",", local.subnet_ids)
      S3Location = local.s3_location
    }
  }

  tooling_global_parameters = merge(
    { sagemakerQueryExecutionRoleArn = local.query_execution_role_arn },
    length(var.iam_config.project_role_policy_arns) > 0 ? {
      projectRolePolicyArns = join(",", var.iam_config.project_role_policy_arns)
    } : {},
  )
}

resource "aws_datazone_environment_blueprint_configuration" "this" {
  for_each = local.enabled_blueprints

  domain_id                = local.domain_id
  environment_blueprint_id = data.aws_datazone_environment_blueprint.this[each.value].id
  enabled_regions          = [local.region]
  provisioning_role_arn    = local.provisioning_role_arn
  manage_access_role_arn   = local.manage_access_role_arn
  regional_parameters      = local.blueprint_specs[each.value].vpc ? local.vpc_regional_parameters : null
  global_parameters        = each.value == "Tooling" ? local.tooling_global_parameters : null
}

# Projects in the root domain unit (and children) may create environments from each blueprint
resource "awscc_datazone_policy_grant" "blueprint" {
  for_each = local.enabled_blueprints

  domain_identifier = local.domain_id
  entity_type       = "ENVIRONMENT_BLUEPRINT_CONFIGURATION"
  entity_identifier = "${local.account_id}:${data.aws_datazone_environment_blueprint.this[each.value].id}"
  policy_type       = "CREATE_ENVIRONMENT_FROM_BLUEPRINT"

  detail = {
    create_environment_from_blueprint = jsonencode({})
  }

  principal = {
    project = {
      project_designation = "CONTRIBUTOR"
      project_grant_filter = {
        domain_unit_filter = {
          domain_unit                = local.root_domain_unit_id
          include_child_domain_units = true
        }
      }
    }
  }

  depends_on = [aws_datazone_environment_blueprint_configuration.this]
}
