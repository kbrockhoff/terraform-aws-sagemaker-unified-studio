# Main AWS provider - uses the current region
provider "aws" {}

# Pricing provider - always uses us-east-1 where the AWS Pricing API is available
provider "aws" {
  alias  = "pricing"
  region = "us-east-1"
}

provider "awscc" {}

module "main" {
  source = "../../"

  providers = {
    aws         = aws
    aws.pricing = aws.pricing
  }

  enabled                = var.enabled
  name_prefix            = var.name_prefix
  tags                   = var.tags
  data_tags              = var.data_tags
  environment_type       = var.environment_type
  networktags_name       = var.networktags_name
  encryption_config      = var.encryption_config
  monitoring_config      = var.monitoring_config
  alarms_config          = var.alarms_config
  cost_estimation_config = var.cost_estimation_config

  domain_description = "Complete example: generative AI, Git, alarms and a shared Redshift warehouse"

  network_config = {
    vpc_id = var.vpc_id
  }

  identity_config = {
    instance_arn              = var.identity_center_instance_arn
    group_ids                 = var.identity_center_group_ids
    project_creator_group_ids = var.identity_center_group_ids
  }

  profiles_config = {
    all_capabilities = true
    sql_analytics    = true
    generative_ai    = true
  }

  genai_config = {
    enabled              = true
    foundation_model_ids = var.foundation_model_ids
  }

  git_config = {
    enabled       = true
    provider_type = "GitHub"
  }

  redshift_config = var.redshift_config
}

# A project with its own Redshift Serverless workgroup (project-level opt-in). Redshift Serverless
# needs private subnets in three Availability Zones.
module "project" {
  source = "../../modules/project"

  providers = {
    aws         = aws
    aws.pricing = aws.pricing
  }

  enabled         = var.enabled
  project_context = module.main.project_context
  project_name    = "analytics"
  description     = "Complete example project"
  profile         = "All capabilities"
  tags            = var.tags
  data_tags       = var.data_tags

  owners = {
    group_ids = var.identity_center_group_ids
  }

  redshift_config = {
    create_serverless = var.project_redshift_serverless
    subnet_ids        = var.project_redshift_subnet_ids
  }
}
