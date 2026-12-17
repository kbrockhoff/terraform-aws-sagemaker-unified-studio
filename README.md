# AWS SageMaker Unified Studio Terraform Module

Terraform module that provisions an Amazon SageMaker Unified Studio domain and integrates it with a
lakehouse built by [`kbrockhoff/lakehouse/aws`](https://github.com/kbrockhoff/terraform-aws-lakehouse).
It follows Brockhoff Cloud standards and integrates with the `terraform-external-context` module for
consistent naming and tagging. The structure follows
[aws-ia/terraform-aws-sagemaker-unified-studio](https://github.com/aws-ia/terraform-aws-sagemaker-unified-studio),
managed entirely as declarative resources.

Design principles are in [`.specify/memory/principles.md`](.specify/memory/principles.md); the
specification and plan are in [`specs/001-unified-studio-domain/`](specs/001-unified-studio-domain/).

## Features

- **Studio domain**: a SageMaker Unified Studio (DataZone V2) domain with IAM Identity Center sign-in,
  manual user assignment, and group-based access
- **Domain-level projects**: the admin project (domain management portal) and the hidden generative
  AI model governance project
- **Three project profiles**: All capabilities and SQL analytics (on by default), Generative AI (opt-in)
- **Connected, not created, data platforms**: lakehouse and an existing Redshift warehouse are wired
  in at the root; no profile can create project-owned data lake databases, catalogs or warehouses
- **Project submodule**: projects, memberships, Athena and Redshift connections, plus opt-in
  project-owned lakehouse tenant and Redshift Serverless (both off by default)
- **Generative AI** (opt-in): Bedrock blueprints, application inference profiles, Amazon Q settings
- **Integration roles submodule**: domain and blueprint roles that exist before the lakehouse
- **Environment-aware**: workspace limits, retention, network isolation and alarms from `environment_type`
- **Encryption by default**: customer-managed KMS key for domain metadata, storage and project warehouses
- **Least-privilege deployment**: `modules/deployer` policies for every stage

## Usage

The module is not yet published to the Terraform Registry. Reference it by Git source pinned to a
release tag. It needs the `awscc` provider and an `aws.pricing` provider alias in `us-east-1`.

### Basic Example

```hcl
provider "aws" {}

provider "aws" {
  alias  = "pricing"
  region = "us-east-1"
}

module "studio" {
  source = "git::https://github.com/kbrockhoff/terraform-aws-sagemaker-unified-studio.git?ref=vX.Y.Z"

  providers = {
    aws         = aws
    aws.pricing = aws.pricing
  }

  name_prefix      = "dev-usw2"
  environment_type = "Development"

  network_config = {
    vpc_id = "vpc-0123456789abcdef0" # private subnets tagged NetworkTags = private
  }

  identity_config = {
    instance_arn              = "arn:aws:sso:::instance/ssoins-0123456789abcdef"
    group_ids                 = ["<identity-center-group-id>"]
    project_creator_group_ids = ["<identity-center-group-id>"]
  }
}

module "project" {
  source = "git::https://github.com/kbrockhoff/terraform-aws-sagemaker-unified-studio.git//modules/project?ref=vX.Y.Z"

  providers = {
    aws         = aws
    aws.pricing = aws.pricing
  }

  project_context = module.studio.project_context
  project_name    = "sales-analytics"
  profile         = "SQL analytics"
  owners          = { group_ids = ["<identity-center-group-id>"] }

  # Lakehouse tenant workgroup and data-access role this module does not manage
  data_access_config = {
    athena_workgroup_name = "<lakehouse tenant workgroup>"
    role_arn              = "<role granted by the lakehouse tenant>"
  }
}
```

### Examples

- [`examples/defaults`](examples/defaults): required inputs only
- [`examples/complete`](examples/complete): Production, generative AI, Git, alarms, shared Redshift, a
  project with its own Redshift Serverless
- [`examples/lakehouse`](examples/lakehouse): integration roles, domain and project wired to lakehouse
  outputs, with the four-stage deployment order and the external role trust statement

## Deployment Order with the Lakehouse

1. `modules/integration-roles`: domain and blueprint roles named from `name_prefix`. With an external
   Redshift warehouse, pass its credential secret ARN as `secret_arns` here (the root module only
   grants it to roles it creates itself).
2. `kbrockhoff/lakehouse/aws`: `studio_config.integration_principal_arns` =
   `lakehouse_integration_principal_arns` from step 1, plus tenant grants for external project roles
3. Root module: `iam_config` = step 1's `iam_config` output, `lakehouse_config` = lakehouse outputs
4. `modules/project` per project
5. For each project with `data_access_config`: the external role's owner adds the project's
   `project_id` output to the role's trust policy (`aws:PrincipalTag/AmazonDataZoneProject`), see
   [`examples/lakehouse/README.md`](examples/lakehouse/README.md). The ID exists only after step 4.

No step re-applies an earlier module. The module never creates, changes or removes lakehouse settings,
data-lake administrators or permissions.

## Prerequisites

- An existing VPC with private subnets in at least two Availability Zones, tagged
  `NetworkTags = private` or passed as `network_config.subnet_ids`
- VPC endpoints for S3, STS, SageMaker API and runtime, Glue, Athena, DataZone, KMS, CloudWatch Logs,
  Secrets Manager, and Redshift Data and Serverless (workspaces run without internet access)
- An IAM Identity Center instance with the groups to grant access; the same instance the lakehouse uses
- For an external Redshift warehouse: a security group rule allowing the domain subnets, and a
  credential secret in Secrets Manager
- Git connections need a one-time handshake in the console after apply
- Alarms (`effective_config.alarms_enabled`, on for Production and MissionCritical) are EventBridge
  rules on "AWS API Call via CloudTrail" events, which are delivered only when a CloudTrail trail with
  logging enabled records management events in the region (an organization trail counts). The module
  does not create a trail.
- Role-change alarms receive IAM events only when the domain is in us-east-1 (IAM is a global service)
- Project Redshift Serverless (`modules/project` `redshift_config.create_serverless`) needs private
  subnets in at least three Availability Zones; set `redshift_config.subnet_ids` when the domain
  subnets span fewer

## Known Behaviors

- Production and MissionCritical projects accept group membership only (no individual users).
- Project Redshift Serverless recovery points are service-managed (24 hours) and not configurable.

- DataZone creates a CloudWatch log group per project environment (`datazone-<project-id>-<stage>`).
  `terraform destroy` does not remove them; they expire under the Tooling log retention (the admin
  project uses the service default of 731 days).
- Workspace idle timeout cannot be below 60 minutes (SageMaker limit).
- Projects carry no custom resource tags: they propagate to the environment CloudFormation stacks,
  and the AWS-managed provisioning policy only allows `AmazonDataZone*` stack tag keys.

## Environment Type Configuration

The `environment_type` variable sets resource defaults. Ephemeral, Development and Testing are
**Baseline**; UAT, Production and MissionCritical are **Enhanced**. Any `workspace_config` value
overrides the default; `None` requires every value.

| Setting | Ephemeral | Development | Testing | UAT | Production | MissionCritical |
|---------|-----------|-------------|---------|-----|------------|-----------------|
| Workspace idle timeout (min) | 60 | 60 | 60 | 60 | 60 | 60 |
| Max workspace storage (GB) | 50 | 50 | 50 | 100 | 100 | 100 |
| Network isolation | off | off | off | on | on | on |
| Tooling log retention (days) | 7 | 14 | 14 | 30 | 90 | 365 |
| Bucket non-current versions (days) | 7 | 7 | 7 | 30 | 90 | 90 |
| Bucket force destroy | yes | yes | no | no | no | no |
| KMS deletion window (days) | 7 | 7 | 14 | 14 | 30 | 30 |
| Alarms | off | off | off | off | on | on |
| Project Redshift base RPU | 8 | 8 | 8 | 16 | 32 | 32 |

## Network Tags Configuration

Resources deployed to subnets use lookup by `NetworkTags` values to determine which subnets to deploy to.
This eliminates the need to manage different subnet IDs variable values for each environment.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.75.0 |
| <a name="requirement_awscc"></a> [awscc](#requirement\_awscc) | >= 1.112.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.75.0 |
| <a name="provider_awscc"></a> [awscc](#provider\_awscc) | >= 1.112.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_integration_roles"></a> [integration\_roles](#module\_integration\_roles) | ./modules/integration-roles | n/a |
| <a name="module_pricing"></a> [pricing](#module\_pricing) | ./modules/cost-estimation | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_bedrock_inference_profile.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrock_inference_profile) | resource |
| [aws_cloudwatch_event_rule.alarms](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_event_rule) | resource |
| [aws_cloudwatch_event_target.alarms](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_event_target) | resource |
| [aws_codeconnections_connection.git](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/codeconnections_connection) | resource |
| [aws_codeconnections_host.git](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/codeconnections_host) | resource |
| [aws_datazone_environment_blueprint_configuration.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/datazone_environment_blueprint_configuration) | resource |
| [aws_datazone_user_profile.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/datazone_user_profile) | resource |
| [aws_kms_alias.main](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_alias) | resource |
| [aws_kms_key.main](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |
| [aws_s3_bucket.domain](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.domain](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_ownership_controls.domain](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_policy.domain](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_public_access_block.domain](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.domain](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_versioning.domain](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_sns_topic.alarms](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/sns_topic) | resource |
| [aws_sns_topic_policy.alarms](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/sns_topic_policy) | resource |
| [aws_ssm_parameter.q_auth_mode](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_parameter) | resource |
| [aws_ssm_parameter.q_enabled](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_parameter) | resource |
| [aws_ssm_parameter.q_subscription](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_parameter) | resource |
| [awscc_datazone_domain.main](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_domain) | resource |
| [awscc_datazone_group_profile.this](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_group_profile) | resource |
| [awscc_datazone_policy_grant.blueprint](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_policy_grant) | resource |
| [awscc_datazone_policy_grant.create_from_profile](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_policy_grant) | resource |
| [awscc_datazone_policy_grant.create_project](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_policy_grant) | resource |
| [awscc_datazone_project.admin](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_project) | resource |
| [awscc_datazone_project.model_governance](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_project) | resource |
| [awscc_datazone_project_profile.model_governance](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_project_profile) | resource |
| [awscc_datazone_project_profile.this](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_project_profile) | resource |
| [terraform_data.identity_guard](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [terraform_data.network_guard](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_identity_config"></a> [identity\_config](#input\_identity\_config) | IAM Identity Center access to the domain (FR-002, FR-005, FR-017). User assignment is manual: only<br/>the listed groups and users get access.<br/>- instance\_arn: Identity Center instance. Must be the same instance the lakehouse integrates with.<br/>- group\_ids / user\_ids: Identity Center group and user IDs granted domain access.<br/>- project\_creator\_group\_ids: groups allowed to create projects from the enabled profiles. | <pre>object({<br/>    instance_arn              = string<br/>    group_ids                 = optional(list(string), [])<br/>    user_ids                  = optional(list(string), [])<br/>    project_creator_group_ids = optional(list(string), [])<br/>  })</pre> | n/a | yes |
| <a name="input_name_prefix"></a> [name\_prefix](#input\_name\_prefix) | Organization unique prefix to use for resource names. Designed to be generated by terraform-external-context module. | `string` | n/a | yes |
| <a name="input_network_config"></a> [network\_config](#input\_network\_config) | Existing network the domain's workspaces run in (FR-032). The module creates no network resources.<br/>- vpc\_id: VPC for Tooling and other blueprints.<br/>- subnet\_ids: private subnets in at least two Availability Zones. Empty selects subnets in vpc\_id<br/>  whose networktags\_name tag equals networktags\_value. | <pre>object({<br/>    vpc_id            = string<br/>    subnet_ids        = optional(list(string), [])<br/>    networktags_value = optional(string, "private")<br/>  })</pre> | n/a | yes |
| <a name="input_alarms_config"></a> [alarms\_config](#input\_alarms\_config) | Configuration object for metric alarms and notifications | <pre>object({<br/>    enabled          = bool<br/>    create_sns_topic = bool<br/>    sns_topic_arn    = string<br/>  })</pre> | <pre>{<br/>  "create_sns_topic": true,<br/>  "enabled": false,<br/>  "sns_topic_arn": ""<br/>}</pre> | no |
| <a name="input_cost_estimation_config"></a> [cost\_estimation\_config](#input\_cost\_estimation\_config) | Configuration object for monthly cost estimation | <pre>object({<br/>    enabled = bool<br/>  })</pre> | <pre>{<br/>  "enabled": true<br/>}</pre> | no |
| <a name="input_data_tags"></a> [data\_tags](#input\_data\_tags) | Additional tags to apply specifically to data storage resources beyond the common tags (usually generated by terraform-external-context). | `map(string)` | `{}` | no |
| <a name="input_domain_description"></a> [domain\_description](#input\_domain\_description) | Description of the SageMaker Unified Studio domain. | `string` | `""` | no |
| <a name="input_domain_name"></a> [domain\_name](#input\_domain\_name) | Name of the SageMaker Unified Studio domain. Empty uses "<name\_prefix>-studio". | `string` | `""` | no |
| <a name="input_domain_projects_config"></a> [domain\_projects\_config](#input\_domain\_projects\_config) | Domain-level projects (FR-006, FR-007).<br/>- admin\_project\_enabled: admin project that enables the domain management portal.<br/>- model\_governance\_enabled: hidden project that governs generative AI model access. Required while<br/>  genai\_config.enabled is true. | <pre>object({<br/>    admin_project_enabled    = optional(bool, true)<br/>    model_governance_enabled = optional(bool, true)<br/>  })</pre> | `{}` | no |
| <a name="input_enabled"></a> [enabled](#input\_enabled) | Set to false to prevent the module from creating any resources | `bool` | `true` | no |
| <a name="input_encryption_config"></a> [encryption\_config](#input\_encryption\_config) | Configuration object for encryption settings and KMS key management | <pre>object({<br/>    create_kms_key               = bool<br/>    kms_key_id                   = string<br/>    kms_key_deletion_window_days = number<br/>  })</pre> | <pre>{<br/>  "create_kms_key": true,<br/>  "kms_key_deletion_window_days": 14,<br/>  "kms_key_id": ""<br/>}</pre> | no |
| <a name="input_environment_type"></a> [environment\_type](#input\_environment\_type) | Environment type for resource configuration defaults. Select 'None' to use individual config values. | `string` | `"Development"` | no |
| <a name="input_genai_config"></a> [genai\_config](#input\_genai\_config) | Generative AI capabilities, off by default (FR-012): Bedrock blueprints, one application inference<br/>profile per foundation model, and Amazon Q settings (free tier, or Pro with q\_subscription\_arn). | <pre>object({<br/>    enabled              = optional(bool, false)<br/>    foundation_model_ids = optional(list(string), [])<br/>    q_subscription_arn   = optional(string, "")<br/>  })</pre> | `{}` | no |
| <a name="input_git_config"></a> [git\_config](#input\_git\_config) | Optional Git connection for projects (FR-014). provider\_type: GitHub, GitLab, Bitbucket,<br/>GitHubEnterpriseServer or GitLabSelfManaged. host\_url is required for self-managed providers. | <pre>object({<br/>    enabled       = optional(bool, false)<br/>    provider_type = optional(string, "GitHub")<br/>    host_url      = optional(string, "")<br/>  })</pre> | `{}` | no |
| <a name="input_iam_config"></a> [iam\_config](#input\_iam\_config) | Existing IAM roles to use instead of creating them (FR-003, FR-004). Empty ARNs are created by<br/>modules/integration-roles. Apply that module before the lakehouse and pass its outputs here.<br/>project\_role\_policy\_arns are attached to every project's role through the Tooling blueprint. | <pre>object({<br/>    domain_execution_role_arn = optional(string, "")<br/>    domain_service_role_arn   = optional(string, "")<br/>    query_execution_role_arn  = optional(string, "")<br/>    provisioning_role_arn     = optional(string, "")<br/>    manage_access_role_arn    = optional(string, "")<br/>    project_role_policy_arns  = optional(list(string), [])<br/>  })</pre> | `{}` | no |
| <a name="input_lakehouse_config"></a> [lakehouse\_config](#input\_lakehouse\_config) | Outputs of kbrockhoff/lakehouse/aws (FR-015, FR-017). Passed in, never looked up. The module never<br/>changes lakehouse settings, administrators or permissions (FR-016).<br/>- catalog\_name, data\_access\_role\_arn, platform\_contract, identity\_center\_application\_arn: the<br/>  lakehouse outputs of the same names.<br/>- tenants: the lakehouse `tenants` output (only athena\_workgroup\_name is read). | <pre>object({<br/>    enabled                         = optional(bool, false)<br/>    catalog_name                    = optional(string, "")<br/>    data_access_role_arn            = optional(string, "")<br/>    platform_contract               = optional(any)<br/>    identity_center_application_arn = optional(string, "")<br/>    tenants = optional(map(object({<br/>      athena_workgroup_name = optional(string, "")<br/>    })), {})<br/>  })</pre> | `{}` | no |
| <a name="input_monitoring_config"></a> [monitoring\_config](#input\_monitoring\_config) | Configuration object for optional monitoring | <pre>object({<br/>    enabled = bool<br/>  })</pre> | <pre>{<br/>  "enabled": false<br/>}</pre> | no |
| <a name="input_networktags_name"></a> [networktags\_name](#input\_networktags\_name) | Name of the network tags key used for subnet classification | `string` | `"NetworkTags"` | no |
| <a name="input_profiles_config"></a> [profiles\_config](#input\_profiles\_config) | Project profiles to create (FR-009). At least one must be enabled. generative\_ai requires<br/>genai\_config.enabled. No profile includes DataLake, LakehouseCatalog or RedshiftServerless. | <pre>object({<br/>    all_capabilities = optional(bool, true)<br/>    sql_analytics    = optional(bool, true)<br/>    generative_ai    = optional(bool, false)<br/>  })</pre> | `{}` | no |
| <a name="input_redshift_config"></a> [redshift\_config](#input\_redshift\_config) | Optional existing Redshift warehouse shared by projects (FR-018). The module never creates or<br/>modifies it; it passes the connection to projects. When this module creates the manage-access<br/>role it grants that role read on secret\_arn. With roles from a standalone modules/integration-roles<br/>(the staged lakehouse workflow), pass secret\_arn to that module's secret\_arns instead.<br/>- type: cluster (provisioned, cluster\_name) or serverless (workgroup\_name). | <pre>object({<br/>    enabled        = optional(bool, false)<br/>    type           = optional(string, "serverless")<br/>    cluster_name   = optional(string, "")<br/>    workgroup_name = optional(string, "")<br/>    host           = optional(string, "")<br/>    port           = optional(number, 5439)<br/>    database_name  = optional(string, "dev")<br/>    secret_arn     = optional(string, "")<br/>  })</pre> | `{}` | no |
| <a name="input_storage_config"></a> [storage\_config](#input\_storage\_config) | Shared tooling and project artifact storage (FR-013). Empty s3\_bucket\_name creates an encrypted bucket. | <pre>object({<br/>    s3_bucket_name = optional(string, "")<br/>  })</pre> | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags/labels to apply to all resources (usually generated by terraform-external-context). | `map(string)` | `{}` | no |
| <a name="input_workspace_config"></a> [workspace\_config](#input\_workspace\_config) | Overrides for environment-type defaults (FR-011, FR-027). Null keeps the default. With<br/>environment\_type = "None" every value is required.<br/>- idle\_timeout\_minutes: workspace idle shutdown (60 minimum, a SageMaker limit).<br/>- max\_ebs\_volume\_size\_gb: maximum storage per user workspace.<br/>- network\_isolation: Tooling network isolation.<br/>- log\_retention\_days: Tooling log group retention.<br/>- noncurrent\_version\_days: tooling bucket non-current version expiry.<br/>- force\_destroy: allow destroying a non-empty tooling bucket.<br/>- redshift\_base\_rpu / redshift\_snapshot\_retention\_days: defaults for project Redshift Serverless. | <pre>object({<br/>    idle_timeout_minutes             = optional(number)<br/>    max_ebs_volume_size_gb           = optional(number)<br/>    network_isolation                = optional(bool)<br/>    log_retention_days               = optional(number)<br/>    noncurrent_version_days          = optional(number)<br/>    force_destroy                    = optional(bool)<br/>    redshift_base_rpu                = optional(number)<br/>    redshift_snapshot_retention_days = optional(number)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_admin_project_id"></a> [admin\_project\_id](#output\_admin\_project\_id) | ID of the admin project that enables the domain management portal. Empty when disabled. |
| <a name="output_alarm_sns_topic_arn"></a> [alarm\_sns\_topic\_arn](#output\_alarm\_sns\_topic\_arn) | ARN of the SNS topic used for alarm notifications |
| <a name="output_alarm_sns_topic_name"></a> [alarm\_sns\_topic\_name](#output\_alarm\_sns\_topic\_name) | Name of the SNS topic used for alarm notifications |
| <a name="output_cost_breakdown"></a> [cost\_breakdown](#output\_cost\_breakdown) | Detailed breakdown of monthly costs by service |
| <a name="output_domain_arn"></a> [domain\_arn](#output\_domain\_arn) | ARN of the SageMaker Unified Studio domain |
| <a name="output_domain_id"></a> [domain\_id](#output\_domain\_id) | ID of the SageMaker Unified Studio domain |
| <a name="output_kms_alias_name"></a> [kms\_alias\_name](#output\_kms\_alias\_name) | Name of the KMS key alias |
| <a name="output_kms_key_arn"></a> [kms\_key\_arn](#output\_kms\_key\_arn) | ARN of the KMS key used for encryption |
| <a name="output_kms_key_id"></a> [kms\_key\_id](#output\_kms\_key\_id) | ID of the KMS key used for encryption |
| <a name="output_lakehouse_integration_principal_arns"></a> [lakehouse\_integration\_principal\_arns](#output\_lakehouse\_integration\_principal\_arns) | Roles the lakehouse must make data-lake admins (kbrockhoff/lakehouse/aws studio\_config.integration\_principal\_arns). Prefer the standalone modules/integration-roles output so the lakehouse can be applied before the domain. |
| <a name="output_model_governance_project_id"></a> [model\_governance\_project\_id](#output\_model\_governance\_project\_id) | ID of the hidden generative AI model governance project. Empty when disabled. |
| <a name="output_monthly_cost_estimate"></a> [monthly\_cost\_estimate](#output\_monthly\_cost\_estimate) | Estimated monthly cost in USD for module resources |
| <a name="output_portal_url"></a> [portal\_url](#output\_portal\_url) | SageMaker Unified Studio portal URL |
| <a name="output_project_context"></a> [project\_context](#output\_project\_context) | Everything modules/project needs from this domain. Pass the whole object as modules/project's project\_context input. Null when enabled = false. |
| <a name="output_project_profile_ids"></a> [project\_profile\_ids](#output\_project\_profile\_ids) | Project profile IDs keyed by profile name (All capabilities, SQL analytics, Generative AI) |
| <a name="output_role_arns"></a> [role\_arns](#output\_role\_arns) | Domain and blueprint role ARNs in use (supplied or created), keyed by purpose |
| <a name="output_root_domain_unit_id"></a> [root\_domain\_unit\_id](#output\_root\_domain\_unit\_id) | ID of the domain's root domain unit |
| <a name="output_s3_bucket_name"></a> [s3\_bucket\_name](#output\_s3\_bucket\_name) | Tooling and project artifact bucket (created or supplied) |
<!-- END_TF_DOCS -->

## License

This project is licensed under the Apache License, Version 2.0 - see the [LICENSE](LICENSE) file for details.
