# Plan-time validation of the project submodule: invalid input combinations must be rejected. Every provider is mocked, so
# these runs need no AWS credentials and make no AWS API calls.

# Mocked data sources return random strings by default; give the ones the plan parses real shapes
mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012", arn = "arn:aws:iam::123456789012:user/valtest" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-west-2", name = "us-west-2" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_data "aws_iam_session_context" {
    defaults = { issuer_arn = "arn:aws:iam::123456789012:role/valtest" }
  }
  mock_data "aws_lakeformation_data_lake_settings" {
    defaults = { admins = ["arn:aws:iam::123456789012:role/valtest"] }
  }
  # availability_zone stays random, so the two subnets land in two zones
  mock_data "aws_subnet" {
    defaults = { vpc_id = "vpc-0123456789abcdef0", cidr_block = "10.0.0.0/24" }
  }
}

mock_provider "aws" {
  alias = "pricing"
}

mock_provider "awscc" {}

variables {
  project_name = "valtest"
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
    lakehouse = {
      catalog_name         = "s3tablescatalog"
      data_access_role_arn = ""
      # Shape of the kbrockhoff/lakehouse/aws platform_contract output, so data-lake runs plan the tenant
      platform_contract = {
        name_prefix          = "valtest"
        account_id           = "123456789012"
        partition            = "aws"
        region               = "us-west-2"
        environment_type     = "Development"
        baseline_environment = false
        effective = {
          bytes_scanned_cutoff_per_query = 10737418240
          query_results_expiration_days  = 7
          unreferenced_days              = 3
          non_current_days               = 7
          force_destroy                  = true
          writer_drop_enabled            = true
          monitoring_enabled             = false
          alarms_enabled                 = false
          scanned_bytes_alarm_threshold  = 107374182400
          kms_key_deletion_window_days   = 7
          table_storage_class            = "STANDARD"
        }
        shared_storage_classification = "internal"
        zones = {
          raw     = { bucket_name = "valtest-raw", bucket_arn = "arn:aws:s3tables:us-west-2:123456789012:bucket/valtest-raw", catalog_id = "123456789012:s3tablescatalog/valtest-raw" }
          curated = { bucket_name = "valtest-curated", bucket_arn = "arn:aws:s3tables:us-west-2:123456789012:bucket/valtest-curated", catalog_id = "123456789012:s3tablescatalog/valtest-curated" }
        }
        lf_tags = {
          sensitivity       = { key = "sensitivity", values = ["public", "internal", "confidential"] }
          regulations       = {}
          domain            = { key = "domain", values = ["valtest"] }
          zone              = { key = "zone", values = ["raw", "curated"] }
          tenant_key_prefix = "tenant"
        }
        regulation_designation  = {}
        kms_key_arn             = "arn:aws:kms:us-west-2:123456789012:key/example"
        data_access_role_arn    = "arn:aws:iam::123456789012:role/valtest-data-access"
        query_results           = { bucket_name = "valtest-query-results", bucket_arn = "arn:aws:s3:::valtest-query-results" }
        alarm_sns_topic_arn     = ""
        cost_estimation_enabled = false
        common_tags             = {}
        data_tags               = {}
      }
    }
    redshift = null
    defaults = { redshift_base_rpu = 8, redshift_snapshot_retention_days = 1, force_destroy = true }
  }
}

run "project_profile_outside_the_three" {
  command = plan

  module {
    source = "./modules/project"
  }

  variables {
    profile = "Custom profile"
  }

  expect_failures = [var.profile]
}

run "project_profile_not_enabled_in_domain" {
  command = plan

  module {
    source = "./modules/project"
  }

  variables {
    profile = "Generative AI"
  }

  expect_failures = [var.profile]
}

run "only_workgroup_of_external_pair" {
  command = plan

  module {
    source = "./modules/project"
  }

  variables {
    data_access_config = { athena_workgroup_name = "wg" }
  }

  expect_failures = [var.data_access_config]
}

run "external_pair_and_project_data_lake" {
  command = plan

  module {
    source = "./modules/project"
  }

  variables {
    data_access_config = { athena_workgroup_name = "wg", role_arn = "arn:aws:iam::123456789012:role/r" }
    data_lake_config   = { create = true, owner = "team@example.com" }
  }

  expect_failures = [var.data_access_config]
}
