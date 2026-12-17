# Lakehouse integration. In production each stage is its own state, applied in order:
#   1. modules/integration-roles            (this file: module "integration_roles")
#   2. kbrockhoff/lakehouse/aws             studio_config.integration_principal_arns =
#                                           module.integration_roles.lakehouse_integration_principal_arns,
#                                           plus tenant reader/writer grants for external project roles
#   3. root module                          (module "main"), lakehouse outputs as lakehouse_config
#   4. modules/project per project          (module "project")
# This example takes the lakehouse outputs (stage 2) as variables so it can be planned on its own.

provider "aws" {}

provider "aws" {
  alias  = "pricing"
  region = "us-east-1"
}

provider "awscc" {}

module "integration_roles" {
  source = "../../modules/integration-roles"

  name_prefix = var.name_prefix
  tags        = var.tags
}

module "main" {
  source = "../../"

  providers = {
    aws         = aws
    aws.pricing = aws.pricing
  }

  name_prefix      = var.name_prefix
  tags             = var.tags
  environment_type = var.environment_type

  network_config = {
    vpc_id = var.vpc_id
  }

  identity_config = {
    instance_arn              = var.identity_center_instance_arn
    group_ids                 = var.identity_center_group_ids
    project_creator_group_ids = var.identity_center_group_ids
  }

  # Roles created in stage 1 so the lakehouse could trust them before the domain existed
  iam_config = module.integration_roles.iam_config

  lakehouse_config = {
    enabled                         = true
    catalog_name                    = var.lakehouse_catalog_name
    data_access_role_arn            = var.lakehouse_data_access_role_arn
    platform_contract               = var.lakehouse_platform_contract
    identity_center_application_arn = var.lakehouse_identity_center_application_arn
  }
}

# Project using a lakehouse tenant workgroup and a data-access role it does not manage
module "project" {
  source = "../../modules/project"

  providers = {
    aws         = aws
    aws.pricing = aws.pricing
  }

  project_context = module.main.project_context
  project_name    = "sales-analytics"
  profile         = "SQL analytics"
  tags            = var.tags

  owners = {
    group_ids = var.identity_center_group_ids
  }

  data_access_config = {
    athena_workgroup_name = var.tenant_athena_workgroup_name
    role_arn              = var.tenant_data_access_role_arn
  }
}
