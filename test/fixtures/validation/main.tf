# Plan-time validation fixture: invalid combinations must fail before any resource is planned.
terraform {
  required_version = ">= 1.11"

  required_providers {
    aws   = { source = "hashicorp/aws", version = ">= 6.75.0" }
    awscc = { source = "hashicorp/awscc", version = ">= 1.112.0" }
  }
}

# Mock credentials: validation fails before any AWS call is needed
provider "aws" {
  region                      = "us-west-2"
  access_key                  = "mock"
  secret_key                  = "mock"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

provider "aws" {
  alias                       = "pricing"
  region                      = "us-east-1"
  access_key                  = "mock"
  secret_key                  = "mock"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

provider "awscc" {
  region     = "us-west-2"
  access_key = "mock"
  secret_key = "mock"
}

variable "root" {
  description = "Set to true to plan the root module with root_inputs"
  type        = bool
  default     = false
}

variable "profiles_config" {
  type    = any
  default = {}
}

variable "genai_config" {
  type    = any
  default = {}
}

variable "domain_projects_config" {
  type    = any
  default = {}
}

variable "project_profile" {
  type    = string
  default = "SQL analytics"
}

variable "data_access_config" {
  type    = any
  default = {}
}

variable "data_lake_config" {
  type    = any
  default = {}
}

module "root" {
  count  = var.root ? 1 : 0
  source = "../../../"

  providers = {
    aws         = aws
    aws.pricing = aws.pricing
  }

  name_prefix            = "valtest"
  network_config         = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"] }
  identity_config        = { instance_arn = "arn:aws:sso:::instance/ssoins-0123456789abcdef" }
  profiles_config        = var.profiles_config
  genai_config           = var.genai_config
  domain_projects_config = var.domain_projects_config
}

module "project" {
  count  = var.root ? 0 : 1
  source = "../../../modules/project"

  providers = {
    aws         = aws
    aws.pricing = aws.pricing
  }

  project_name       = "valtest"
  profile            = var.project_profile
  data_access_config = var.data_access_config
  data_lake_config   = var.data_lake_config

  project_context = {
    name_prefix         = "valtest"
    environment_type    = "Development"
    account_id          = "123456789012"
    region              = "us-west-2"
    domain_id           = "dzd_example"
    root_domain_unit_id = "unit_example"
    project_profile_ids = { "SQL analytics" = "profile_sql" }
    vpc_id              = "vpc-0123456789abcdef0"
    subnet_ids          = ["subnet-0123456789abcdef0"]
    subnet_cidrs        = ["10.0.0.0/24"]
    kms_key_arn         = "arn:aws:kms:us-west-2:123456789012:key/example"
    lakehouse           = { catalog_name = "s3tablescatalog", data_access_role_arn = "", platform_contract = {} }
    redshift            = null
    defaults            = { redshift_base_rpu = 8, redshift_snapshot_retention_days = 1, force_destroy = true }
  }
}
