# Main AWS provider - uses the current region
provider "aws" {
  # This is the default provider used for VPC resources
}

# Pricing provider - always uses us-east-1 where the AWS Pricing API is available
provider "aws" {
  alias  = "pricing"
  region = "us-east-1"
}

module "main" {
  source = "../../"

  providers = {
    aws         = aws
    aws.pricing = aws.pricing
  }

  network_config = {
    vpc_id = var.vpc_id
  }
  identity_config = {
    instance_arn = var.identity_center_instance_arn
    group_ids    = var.identity_center_group_ids
  }

  name_prefix = var.name_prefix
  tags = {
    Example = "defaults"
  }
}
