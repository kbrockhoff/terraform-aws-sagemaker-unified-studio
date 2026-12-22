terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source                = "hashicorp/aws"
      version               = ">= 6.75.0"
      configuration_aliases = [aws.pricing]
    }
    awscc = {
      source  = "hashicorp/awscc"
      version = ">= 1.112.0"
    }
  }
}

locals {
  module_version = "v0.1.0"
}
