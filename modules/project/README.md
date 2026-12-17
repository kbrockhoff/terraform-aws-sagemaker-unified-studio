# Project Terraform Module

Creates a SageMaker Unified Studio project in a domain built by the root module, with memberships
and data platform connections.

- **Profile**: one of All capabilities, SQL analytics, Generative AI, enabled in the domain
- **Lakehouse access** (choose one, or neither):
  - `data_access_config`: an Athena workgroup and data-access role this module does not manage,
    supplied together (normally a lakehouse tenant workgroup and a role the tenant grants)
  - `data_lake_config.create = true` (default false): a project-owned lakehouse tenant created with
    `kbrockhoff/lakehouse/aws//modules/tenant`, plus a data-access role the tenant grants writer access
- **Redshift**: connects to the root module's shared warehouse (`redshift_config.connect_shared`), or
  `redshift_config.create_serverless = true` (default false) creates a project-owned Redshift
  Serverless namespace and workgroup and connects to it instead

Pass the root module's `project_context` output as `project_context`. The module needs the `aws`,
`aws.pricing` (us-east-1) and `awscc` providers.

## External data-access role

The project's workspace roles assume the external role, so its trust policy must allow the account
root with `aws:PrincipalTag/AmazonDataZoneProject` equal to the project ID, and `datazone.amazonaws.com`
with `aws:SourceAccount`. See [`examples/lakehouse/README.md`](../../examples/lakehouse/README.md).

## Notes

- Redshift Serverless recovery points are service-managed (24 hours); retention is not configurable.
- Redshift Serverless needs subnets in at least three Availability Zones (`redshift_config.subnet_ids`).
- The project-owned tenant also gets its DML workgroup (`athena_dml_workgroup_name`) and a second
  connection, because table writes cannot run in the tenant's SSE-KMS query workgroup.
- Production and MissionCritical projects accept group membership only.
- After apply, add `project_id` to the external data-access role's trust policy.
- The usage limit deactivates the workgroup after base RPU x 730 RPU-hours in a month.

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
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.75.0 |
| <a name="provider_awscc"></a> [awscc](#provider\_awscc) | 1.112.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_tenant"></a> [tenant](#module\_tenant) | git::https://github.com/kbrockhoff/terraform-aws-lakehouse.git//modules/tenant | d6d0adeb1890988d2029c121e038e77d8608223b |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_iam_role.data_access](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.data_access](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_redshiftserverless_namespace.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/redshiftserverless_namespace) | resource |
| [aws_redshiftserverless_usage_limit.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/redshiftserverless_usage_limit) | resource |
| [aws_redshiftserverless_workgroup.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/redshiftserverless_workgroup) | resource |
| [aws_security_group.redshift](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_vpc_security_group_egress_rule.redshift_s3](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_egress_rule.redshift_vpc_endpoints](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.redshift](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [awscc_datazone_connection.athena](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_connection) | resource |
| [awscc_datazone_connection.athena_dml](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_connection) | resource |
| [awscc_datazone_connection.redshift](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_connection) | resource |
| [awscc_datazone_project.this](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_project) | resource |
| [awscc_datazone_project_membership.this](https://registry.terraform.io/providers/hashicorp/awscc/latest/docs/resources/datazone_project_membership) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_project_context"></a> [project\_context](#input\_project\_context) | The root module's project\_context output (domain, profiles, network, key, lakehouse, Redshift, environment defaults). May be null only when enabled = false. | <pre>object({<br/>    name_prefix         = string<br/>    environment_type    = string<br/>    account_id          = string<br/>    region              = string<br/>    domain_id           = string<br/>    root_domain_unit_id = string<br/>    project_profile_ids = map(string)<br/>    vpc_id              = string<br/>    subnet_ids          = list(string)<br/>    subnet_cidrs        = list(string)<br/>    kms_key_arn         = string<br/>    lakehouse = object({<br/>      catalog_name         = string<br/>      data_access_role_arn = string<br/>      platform_contract    = any<br/>    })<br/>    redshift = object({<br/>      type           = string<br/>      cluster_name   = string<br/>      workgroup_name = string<br/>      host           = string<br/>      port           = number<br/>      database_name  = string<br/>      secret_arn     = string<br/>    })<br/>    defaults = object({<br/>      redshift_base_rpu                = number<br/>      redshift_snapshot_retention_days = number<br/>      force_destroy                    = bool<br/>    })<br/>  })</pre> | n/a | yes |
| <a name="input_project_name"></a> [project\_name](#input\_project\_name) | Project name, unique in the domain. Also used in names of project-owned resources. | `string` | n/a | yes |
| <a name="input_contributors"></a> [contributors](#input\_contributors) | Identity Center groups and users added as project contributors (FR-020). Production and MissionCritical allow groups only. | <pre>object({<br/>    group_ids = optional(list(string), [])<br/>    user_ids  = optional(list(string), [])<br/>  })</pre> | `{}` | no |
| <a name="input_data_access_config"></a> [data\_access\_config](#input\_data\_access\_config) | External lakehouse access the module does not manage (FR-021): a query workgroup, normally a<br/>lakehouse tenant Athena workgroup, and a data-access role already granted to it and to the tenant's<br/>tables. Supply both or neither. The role must trust this project's workspace roles. | <pre>object({<br/>    athena_workgroup_name = optional(string, "")<br/>    role_arn              = optional(string, "")<br/>  })</pre> | `{}` | no |
| <a name="input_data_lake_config"></a> [data\_lake\_config](#input\_data\_lake\_config) | Project-owned data lake, off by default (FR-021a): a lakehouse tenant for this project, created with<br/>kbrockhoff/lakehouse/aws modules/tenant, plus a data-access role it grants. Requires the root<br/>module's lakehouse integration. | <pre>object({<br/>    create      = optional(bool, false)<br/>    tenant_name = optional(string, "")<br/>    owner       = optional(string, "")<br/>    zones       = optional(list(string), ["raw", "curated"])<br/>    sensitivity = optional(string, "internal")<br/>  })</pre> | `{}` | no |
| <a name="input_data_tags"></a> [data\_tags](#input\_data\_tags) | Additional tags for data storage resources. | `map(string)` | `{}` | no |
| <a name="input_description"></a> [description](#input\_description) | Project description. | `string` | `""` | no |
| <a name="input_enabled"></a> [enabled](#input\_enabled) | Set to false to prevent the module from creating any resources | `bool` | `true` | no |
| <a name="input_owners"></a> [owners](#input\_owners) | Identity Center groups and users added as project owners (FR-020). | <pre>object({<br/>    group_ids = optional(list(string), [])<br/>    user_ids  = optional(list(string), [])<br/>  })</pre> | `{}` | no |
| <a name="input_profile"></a> [profile](#input\_profile) | Project profile: All capabilities, SQL analytics or Generative AI. Must be enabled in the domain (FR-019). | `string` | `"SQL analytics"` | no |
| <a name="input_redshift_config"></a> [redshift\_config](#input\_redshift\_config) | Redshift for the project (FR-022, FR-023).<br/>- connect\_shared: connect to the root module's external warehouse when one is configured.<br/>- create\_serverless: create a project-owned Redshift Serverless workgroup (off by default); the<br/>  project connects to it instead of the shared warehouse.<br/>- base\_capacity: RPUs; null uses the environment-type default.<br/>- subnet\_ids: private subnets for the workgroup, spanning at least three Availability Zones<br/>  (a Redshift Serverless requirement). Empty uses the domain subnets. | <pre>object({<br/>    connect_shared    = optional(bool, true)<br/>    create_serverless = optional(bool, false)<br/>    base_capacity     = optional(number)<br/>    database_name     = optional(string, "dev")<br/>    subnet_ids        = optional(list(string), [])<br/>  })</pre> | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to all resources (usually generated by terraform-external-context). | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_athena_dml_workgroup_name"></a> [athena\_dml\_workgroup\_name](#output\_athena\_dml\_workgroup\_name) | Athena DML workgroup for table writes on the project-owned tenant. Empty unless data\_lake\_config.create. |
| <a name="output_athena_workgroup_name"></a> [athena\_workgroup\_name](#output\_athena\_workgroup\_name) | Athena workgroup the project queries lakehouse tables through. Empty when the project has no lakehouse access. |
| <a name="output_data_access_role_arn"></a> [data\_access\_role\_arn](#output\_data\_access\_role\_arn) | Data-access role the project uses for lakehouse queries: the external role, or the role created with data\_lake\_config.create. Empty when the project has no lakehouse access. |
| <a name="output_monthly_cost_estimate"></a> [monthly\_cost\_estimate](#output\_monthly\_cost\_estimate) | Estimated idle monthly cost in USD of project-owned resources (lakehouse tenant; Redshift Serverless bills only while running). |
| <a name="output_project_id"></a> [project\_id](#output\_project\_id) | ID of the project |
| <a name="output_redshift_admin_secret_arn"></a> [redshift\_admin\_secret\_arn](#output\_redshift\_admin\_secret\_arn) | Secrets Manager ARN of the project Redshift Serverless admin credentials. Empty unless created. |
| <a name="output_redshift_workgroup_name"></a> [redshift\_workgroup\_name](#output\_redshift\_workgroup\_name) | Project-owned Redshift Serverless workgroup. Empty unless redshift\_config.create\_serverless. |
| <a name="output_tenant_namespaces"></a> [tenant\_namespaces](#output\_tenant\_namespaces) | Namespaces of the project-owned lakehouse tenant per zone. Empty unless data\_lake\_config.create. |
<!-- END_TF_DOCS -->
