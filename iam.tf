# ----
# Domain and blueprint IAM roles via modules/integration-roles (FR-003, FR-004)
# ----

# Create only the roles not supplied through iam_config. Apply modules/integration-roles on its own
# before the lakehouse and pass its iam_config output here to keep roles outside this state.
module "integration_roles" {
  source = "./modules/integration-roles"

  enabled     = var.enabled && length([for k, v in local.create_roles : k if v]) > 0
  name_prefix = local.name_prefix
  tags        = local.common_tags

  create_roles = local.create_roles
  # External Redshift credentials (FR-018); a supplied manage-access role must already allow this.
  secret_arns = var.redshift_config.enabled ? [var.redshift_config.secret_arn] : []
}

locals {
  create_roles = {
    domain_execution = var.iam_config.domain_execution_role_arn == ""
    domain_service   = var.iam_config.domain_service_role_arn == ""
    query_execution  = var.iam_config.query_execution_role_arn == ""
    provisioning     = var.iam_config.provisioning_role_arn == ""
    manage_access    = var.iam_config.manage_access_role_arn == ""
  }

  # Supplied ARN first, module-created role second
  domain_execution_role_arn = coalesce(var.iam_config.domain_execution_role_arn, module.integration_roles.iam_config.domain_execution_role_arn, "none")
  domain_service_role_arn   = coalesce(var.iam_config.domain_service_role_arn, module.integration_roles.iam_config.domain_service_role_arn, "none")
  query_execution_role_arn  = coalesce(var.iam_config.query_execution_role_arn, module.integration_roles.iam_config.query_execution_role_arn, "none")
  provisioning_role_arn     = coalesce(var.iam_config.provisioning_role_arn, module.integration_roles.iam_config.provisioning_role_arn, "none")
  manage_access_role_arn    = coalesce(var.iam_config.manage_access_role_arn, module.integration_roles.iam_config.manage_access_role_arn, "none")
}
