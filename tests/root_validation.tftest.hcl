# Plan-time validation of the root module: invalid input combinations must be rejected. Every provider is mocked, so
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
  name_prefix     = "valtest"
  network_config  = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"] }
  identity_config = { instance_arn = "arn:aws:sso:::instance/ssoins-0123456789abcdef" }
}

run "no_profiles_enabled" {
  command = plan

  variables {
    profiles_config = { all_capabilities = false, sql_analytics = false }
  }

  expect_failures = [var.profiles_config]
}

run "generative_ai_profile_without_genai" {
  command = plan

  variables {
    profiles_config = { generative_ai = true }
  }

  expect_failures = [var.profiles_config]
}

run "model_governance_off_with_genai_on" {
  command = plan

  variables {
    genai_config           = { enabled = true, foundation_model_ids = ["anthropic.claude-3-haiku-20240307-v1:0"] }
    domain_projects_config = { model_governance_enabled = false }
  }

  expect_failures = [var.domain_projects_config]
}
