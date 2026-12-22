# Tests

Only runs `terraform plan` to keep tests fast. Recommend running `terraform apply` after to ensure resources are created.

Plan-time input validation lives in `../tests/*.tftest.hcl` and runs with `terraform test` (or
`make test-unit`) from the repository root. Every provider is mocked, so those tests need no AWS
credentials.

The plan tests here need real AWS resource IDs, passed as `TF_VAR_` environment variables. In CI they
come from the `development` environment's variables: `TEST_VPC_ID`,
`TEST_IDENTITY_CENTER_INSTANCE_ARN`, `TEST_IDENTITY_CENTER_GROUP_IDS`,
`TEST_TENANT_ATHENA_WORKGROUP_NAME`, `TEST_TENANT_DATA_ACCESS_ROLE_ARN` and
`TEST_REDSHIFT_SUBNET_IDS`. CI sets `REQUIRE_LIVE_INPUTS=true`, so a missing variable fails the test
instead of skipping it.
