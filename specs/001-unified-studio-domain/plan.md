# Architecture Plan: Unified Data and AI Studio Domain Module

**Branch**: `001-unified-studio-domain` | **Date**: 2026-12-17 (revision 2) | **Spec**: [spec.md](./spec.md)
**Input**: Infrastructure specification from `/specs/001-unified-studio-domain/spec.md`

**Note**: For deep research, module specs, and quickstart guide, run `/iac.enrichplan` after planning.

## Summary

A reusable Terraform module (`kbrockhoff/sagemaker-unified-studio/aws`) that provisions an Amazon
SageMaker Unified Studio (DataZone V2) domain, structured after
`aws-ia/terraform-aws-sagemaker-unified-studio`:

- **Root module**: domain, Identity Center access, IAM roles (via `modules/integration-roles`),
  encrypted S3 tooling bucket, Tooling blueprint, the **admin project** (domain management portal),
  the hidden **model governance** profile and project, three project profiles (All capabilities,
  Generative AI, SQL analytics), project-creation grant, optional generative AI and Git.
- **Data platforms**: connected at the root, never created there. Inputs from `kbrockhoff/lakehouse/aws`
  (`lakehouse_config`) and an optional external Redshift cluster or serverless workgroup
  (`redshift_config`).
- **`modules/project`**: project, memberships, Athena workgroup connection (lakehouse tenant
  workgroup by default), Redshift connection to the root-level warehouse, and two opt-in flags, both
  false by default: `create_data_lake` (a project-owned lakehouse tenant via
  `kbrockhoff/lakehouse/aws//modules/tenant`) and `create_redshift_serverless` (project-owned Redshift
  Serverless namespace and workgroup).

No blueprint that creates data lake or warehouse resources (`DataLake`, `LakehouseCatalog`,
`RedshiftServerless`) is enabled at the domain level.

## Technical Context

**Cloud Provider**: AWS, single account and region per deployment
**IaC Tool**: Terraform >= 1.11 (CI tests latest 1.16.x)
**Provider Versions**: `hashicorp/aws >= 6.75.0`, `hashicorp/awscc >= 1.112.0` (latest releases,
resource coverage verified against the provider schemas); `aws.pricing` alias (us-east-1).
Minimum constraints only; examples commit `.terraform.lock.hcl`.
**Module Versions**: `modules/project` calls `git::https://github.com/kbrockhoff/terraform-aws-lakehouse.git//modules/tenant?ref=v0.5.0`
(exact tag, matching the lakehouse release whose `platform_contract` it consumes). Examples pin
`terraform-external-context` by exact tag.
**Curated Modules**: Native resources otherwise (exact deployer permissions); `terraform-aws-modules`
S3/IAM modules considered and rejected for consistency with sibling Brockhoff modules.
**State Backend**: Consumer-owned (S3 with native lockfile via `terraform-aws-cicdrole`); one state per
stage: integration roles, lakehouse, domain, each project.
**Environment Strategy**: Separate state per environment; behavior from `environment_type`.
**Testing**: Terratest plan-only for `examples/defaults`, `examples/complete`, `examples/lakehouse` and
`enabled = false`; ephemeral apply/destroy via `make test-examples-full` before major releases.
**Security Scanning**: Checkov (in `terraform-ci.yml`), TFLint AWS ruleset.
**Cost Estimation**: `modules/cost-estimation` for the root; `modules/project` reports its own opt-in
resources (Redshift Serverless base RPU-hours, tenant estimate from the lakehouse tenant module).
**Target Environments**: All `environment_type` values.
**Compliance**: N/A.

## Principles Check

| Principle | Gate | Status |
|-----------|------|--------|
| Design for Simplicity | Shared lakehouse and warehouse by default; per-project data stores opt-in; genAI, Git, alarms off by default | PASS |
| Secure Data by Default | CMK for domain, bucket, project Redshift; TLS-only bucket; private subnets; `aws:SourceAccount` trust; Redshift credentials by secret ARN only | PASS |
| Centralize Identity and Isolate Workspaces | Identity Center `MANUAL` assignment, group profiles; project roles scoped per project; lakehouse grants only through lakehouse | PASS |
| Establish Resource Identity and Accountability | Common and data tags on all taggable resources; root and project cost estimates | PASS |
| Compose Focused Modules | Root = domain + domain-level projects + profiles; projects in `modules/project`; roles in `modules/integration-roles`; tenant reuse from lakehouse | PASS |
| Define Clear, Validated Contracts | Grouped config objects with validation; lakehouse/Redshift values passed in, never looked up by name | PASS |
| Validate Before Merge | fmt, validate, TFLint, Checkov, terraform-docs, Terratest | PASS |
| Grant Least Privilege to Pipelines | Deployer scopes: `integration_roles`, `domain`, `project` (incl. lakehouse tenant and Redshift Serverless when opted in) | PASS |
| Constrain Dependencies for Reproducibility | Minimum provider versions; lakehouse tenant module pinned by tag | PASS |
| Environment-Type Driven Defaults | Idle timeout, EBS, isolation, retention, key window, alarms, Redshift base RPU and snapshots | PASS |
| Incremental Delivery from the MVP | Delivery phases below | PASS |

Justified additions in Complexity Tracking.

## Infrastructure Architecture

### Compute Resources

No always-on compute in the root module. Service-provisioned compute is governed by blueprints.

**Domain-level blueprints** (`aws_datazone_environment_blueprint_configuration` +
`aws_datazone_policy_grant` `CREATE_ENVIRONMENT_FROM_BLUEPRINT` on the root unit):

| Blueprint | Enabled when | Parameters |
|-----------|--------------|------------|
| Tooling | always | regional `VpcId`, `Subnets`, `AZs`, `S3Location`; global `sagemakerQueryExecutionRoleArn`, `projectRolePolicyArns` |
| EmrServerless, EmrOnEc2, MLExperiments, Workflows | All capabilities enabled | regional `VpcId`, `Subnets`, `S3Location` |
| AmazonBedrock{Prompt,Guardrail,KnowledgeBase,Flow,Function,ChatAgent,Evaluation}, PartnerApps | `genai_config.enabled` | none |
| DataLake, LakehouseCatalog, RedshiftServerless | **never** (guard list + Terratest assertion) | — |

**Project profiles** (`awscc_datazone_project_profile` on the root unit; environment configurations
ordered Tooling first, then ON_CREATE, then ON_DEMAND, alphabetical within each group — the ordering
the aws-ia module found necessary to avoid awscc positional drift):

| Profile | Default | Environment configurations |
|---------|---------|----------------------------|
| All capabilities | on | Tooling (ON_CREATE); EmrServerless, EmrOnEc2, MLExperiments, Workflows (ON_DEMAND); Bedrock + PartnerApps (ON_DEMAND) when genAI on |
| SQL analytics | on | Tooling (ON_CREATE); SQL runs on connected lakehouse workgroups and Redshift |
| Generative AI | off (requires genAI) | Tooling (ON_CREATE); Bedrock blueprints (ON_DEMAND) |
| Generative AI model governance | on (hidden; only for the model governance project) | none |

Tooling parameter overrides from `effective_config`: `idleTimeoutInMinutes`, `maxEbsVolumeSize`,
`enableNetworkIsolation`, `logGroupRetention`, `gitConnectionArn`.

| Default | Ephemeral/Dev/Testing | UAT | Production/MissionCritical |
|---------|----------------------|-----|---------------------------|
| Idle timeout (min) | 30 | 60 | 60 |
| Max workspace EBS (GB) | 50 | 100 | 100 |
| Network isolation | off | on | on |
| Project Redshift Serverless base RPU | 8 | 16 | 32 |
| Project Redshift recovery points | service-managed, 24 hours (not configurable; see Verification Results) | same | same |

**Generative AI** (`genai_config.enabled`): `aws_bedrock_inference_profile` per model in
`foundation_model_ids`; Amazon Q SSM parameters `/amazon/datazone/q/<domain_id>/q-enabled`,
`/auth-mode` (`IAM`, or `IAM_IDC` with `q_subscription_arn`), `/amazon/datazone/q/<domain_id>`.

**Project-level Redshift Serverless** (`modules/project`, `redshift_config.create_serverless = true`):
`aws_redshiftserverless_namespace` (KMS CMK, admin password managed in Secrets Manager via
`manage_admin_password`, `common_data_tags`) and `aws_redshiftserverless_workgroup` (domain subnets,
project security group, `publicly_accessible = false`, `enhanced_vpc_routing = true`, base capacity
from the table above, max capacity 4 x base), plus `aws_redshiftserverless_usage_limit` on RPU-hours.

### Data Storage

- **Domain metadata**: `kms_key_identifier` = module CMK or supplied key.
- **Tooling bucket** (`aws_s3_bucket.domain`, skipped if `storage_config.s3_bucket_name` is set):
  SSE-KMS with bucket key, versioning, public access block, `BucketOwnerEnforced`, TLS-only and
  KMS-only bucket policy, non-current version expiry (7/30/90 days by environment class),
  `force_destroy` only for Ephemeral/Development, `common_data_tags`.
- **Lakehouse**: not stored here. Root `lakehouse_config` carries `catalog_name` (federated
  `s3tablescatalog`), `data_access_role_arn`, `platform_contract`, `tenants` (namespaces, workgroup
  names) and `identity_center_application_arn`.
- **Project lakehouse access (default)**: `modules/project` input `data_access_config =
  { athena_workgroup_name, role_arn }`, both externally managed (typically a lakehouse tenant workgroup
  and a role the lakehouse tenant already grants reader/writer). Validation: both set or both empty.
  The module only references them: no data source lookups and no resources on either.
- **Project data lake (opt-in)**: `data_lake_config.create = true` (rejected together with
  `data_access_config`) creates `aws_iam_role.data_access` (`<prefix>-<project>-data-access`), then calls
  the lakehouse `modules/tenant` with `platform_contract`, tenant name `<project_name>`, writer = that
  role, producing namespaces in the requested zones and a tenant Athena workgroup. The role's trust
  allows `sts:AssumeRole`/`sts:TagSession` from the account only when
  `aws:PrincipalTag/AmazonDataZoneProject` equals the project ID (project workspace roles carry that tag).
- **External Redshift**: root `redshift_config` (`type = cluster | serverless`, `cluster_name` or
  `workgroup_name`, `host`, `port`, `database_name`, `secret_arn`). The root grants the manage-access
  role `secretsmanager:GetSecretValue` on `secret_arn` only and outputs it within `project_context`.

### Networking

- Consumes an existing VPC: `network_config.subnet_ids` or `data.aws_subnets` by `NetworkTags`
  (default `private`); precondition: at least 2 subnets in distinct AZs in `network_config.vpc_id`.
- Root outputs the network (`vpc_id`, `subnet_ids`) within `project_context` for `modules/project`.
- Project Redshift Serverless security group: ingress 5439 only from the domain subnet CIDRs; no
  internet egress.
- External Redshift reachability is a consumer prerequisite (security group rule from domain subnets).
- Required VPC endpoints (S3, STS, SageMaker API/runtime, Glue, Athena, DataZone, KMS, Logs, Secrets
  Manager, Redshift Data/Serverless) are a documented prerequisite.
- Optional Git: `aws_codeconnections_connection` (+ `aws_codeconnections_host` for self-hosted).

### Security

**IAM roles**: `modules/integration-roles` is applied standalone before the lakehouse, or called by the
root when ARNs are not supplied. Role names derive from `name_prefix`:

| Role | Trust (all: `datazone.amazonaws.com`, `aws:SourceAccount`) | Permissions |
|------|-------|-------------|
| `<prefix>-sus-domain-execution` | `sts:AssumeRole`, `sts:TagSession`, `sts:SetContext`, `aws:TagKeys datazone*` | `SageMakerStudioDomainExecutionRolePolicy`, KMS use on domain key |
| `<prefix>-sus-domain-service` | `sts:AssumeRole` | `SageMakerStudioDomainServiceRolePolicy` |
| `<prefix>-sus-query-execution` | `sts:AssumeRole` | `SageMakerStudioQueryExecutionRolePolicy` |
| `<prefix>-sus-provisioning` | `sts:AssumeRole` | `SageMakerStudioProjectProvisioningRolePolicy` |
| `<prefix>-sus-manage-access` | `sts:AssumeRole` | Glue/Redshift/SageMaker DataZone manage-access managed policies; inline Secrets Manager read on `datazone*` |

Output `lakehouse_integration_principal_arns` (provisioning, manage-access) for the lakehouse's
`studio_config`.

**Identity and access**: `awscc_datazone_domain` (`IAM_IDC`, `MANUAL`, `idc_instance_arn`);
`awscc_datazone_group_profile` per group; `aws_datazone_user_profile` per user;
`awscc_datazone_policy_grant` `CREATE_PROJECT` on the root unit for `project_creator_group_ids` (also
the precondition for the admin project, as in aws-ia) and `CREATE_PROJECT_FROM_PROJECT_PROFILE` per
enabled profile. Lakehouse identity check: `data.aws_ssoadmin_application` → `instance_arn` must equal
`identity_config.instance_arn` (precondition).

**Domain-level projects**:

- Admin project: `awscc_datazone_project` with `project_category = "ADMIN"`, name `<prefix>-admin`, root
  unit; preconditions that Tooling is enabled in the region and the `CREATE_PROJECT` grant exists
  (aws-ia `domain-management-portal` pattern).
- Model governance: the hidden profile above plus `awscc_datazone_project` `<prefix>-model-governance`;
  validation rejects `model_governance_enabled = false` while `genai_config.enabled`.

**Lakehouse boundary**: no `aws_lakeformation_*` or Glue settings resources in the root; the opt-in
project tenant is created only through the lakehouse's own tenant module. Terratest asserts no
`aws_lakeformation_*` resources in root plans.

**Encryption**: template `kms.tf` CMK (or supplied); key policy grants the domain execution role,
DataZone (`aws:SourceAccount`), S3, and Redshift Serverless (via grants) for project namespaces.

**Alarms**: template SNS topic; EventBridge rules on DataZone/IAM CloudTrail events for domain, grant
and role changes; on by default for Production and MissionCritical.

### Environment Configuration

- `environment_type` → `local.effective_config` (template pattern), extended with workspace,
  retention, key window, alarms and project Redshift defaults. These are exported in `project_context`
  so `modules/project` uses the same environment class.
- Root inputs (grouped objects): `network_config`, `identity_config` (`instance_arn`, `group_ids`,
  `user_ids`, `project_creator_group_ids`), `iam_config` (existing role ARNs,
  `project_role_policy_arns`), `storage_config`, `profiles_config` (`all_capabilities` true,
  `sql_analytics` true, `generative_ai` false), `domain_projects_config` (`admin_project_enabled` true,
  `model_governance_enabled` true), `workspace_config`, `genai_config`, `git_config`,
  `lakehouse_config`, `redshift_config`, plus template `encryption_config`, `monitoring_config`,
  `alarms_config`, `cost_estimation_config`.
- `modules/project` inputs: `project_context` (root output: domain and root unit IDs, profile IDs,
  network, KMS key, lakehouse, Redshift connection, environment defaults), `project_name`,
  `description`, `profile` (validated against the enabled profile names), `owners`, `contributors`,
  `data_access_config` (`athena_workgroup_name`, `role_arn`; external, paired), `data_lake_config`
  (`create` false, `zones`, `sensitivity`),
  `redshift_config` (`connect_shared` true, `create_serverless` false, `base_capacity`), `tags`.
- Connections: `awscc_datazone_connection` scoped to the project. Athena uses
  `athena_properties.workgroup_name` (external or opt-in tenant workgroup) and the matching
  data-access role via `iam_properties.role_arn`. Outputs `data_access_role_arn` and
  `athena_workgroup_name` (whichever is in use). Redshift uses `redshift_properties`
  (`storage.cluster_name` or `workgroup_name`, `host`, `port`, `database_name`, `credentials.secret_arn`)
  for the shared or the project warehouse.
- Deployment order: `modules/integration-roles` → lakehouse (`studio_config`, plus tenant reader/writer
  grants for each external project data-access role) → root → `modules/project` per project. The
  opt-in project tenant grants its own created role, so no earlier stage is re-applied.

### Complexity Level

**Baseline** (Ephemeral/Development/Testing): no alarms, short key window, `force_destroy`, short idle
timeout, no network isolation, smallest project Redshift base capacity. **Enhanced**
(UAT/Production/MissionCritical): network isolation, longer retention and snapshots, alarms
(Production and above). The levels differ only in settings, not architecture.

### State Management

Consumer-owned S3 backend with `use_lockfile`, versioning and SSE-KMS; one state per environment and
per stage (integration roles, lakehouse, domain, each project) so platform and data teams change
independently. Stage outputs flow via `terraform_remote_state` or pipeline variables; the root's
`project_context` output is the single object `modules/project` needs.

## Project Structure

### Documentation (this infrastructure)

```text
specs/001-unified-studio-domain/
├── spec.md
├── plan.md
├── tasks.md             # /iac.tasks
└── checklists/requirements.md
```

### Source Code (repository root)

```text
├── versions.tf              # terraform >= 1.11; aws >= 6.75.0 (+ aws.pricing); awscc >= 1.112.0
├── variables.tf             # grouped config objects
├── locals.tf                # environment defaults, tags, blueprint/profile maps, forbidden-blueprint guard
├── dependencies.tf          # caller identity, region, partition, subnets, blueprint IDs, ssoadmin app
├── main.tf                  # awscc_datazone_domain, group/user profiles, CREATE_PROJECT grant, guards
├── iam.tf                   # module "integration_roles" (when ARNs not supplied), Redshift secret access
├── kms.tf                   # template CMK, extended key policy
├── s3.tf                    # tooling bucket
├── blueprints.tf            # blueprint configurations + blueprint grants
├── profiles.tf              # 3 standard profiles + hidden model governance profile + profile grants
├── projects.tf              # admin project, model governance project
├── genai.tf                 # Bedrock inference profiles, Q SSM parameters
├── git.tf                   # codeconnections
├── alarms.tf                # template SNS + EventBridge rules
├── cost-estimation.tf       # template pricing module
├── outputs.tf               # incl. project_context, lakehouse_integration_principal_arns
├── modules/
│   ├── integration-roles/   # 5 IAM roles
│   ├── project/             # project, memberships, connections, opt-in lakehouse tenant, opt-in Redshift Serverless
│   ├── deployer/            # policies for integration_roles, domain and project scopes
│   └── cost-estimation/     # KMS, S3, SNS, EventBridge, Redshift Serverless pricing
├── examples/
│   ├── defaults/            # required inputs only
│   ├── complete/            # genAI, Git, alarms, external Redshift, one project with both opt-ins
│   └── lakehouse/           # integration-roles + root + project wired to lakehouse outputs (variables)
└── test/                    # defaults, complete, lakehouse, project-flag and enabled=false tests
```

**Structure Decision**: Standard Brockhoff module layout at the repository root, split by concern.
aws-ia's separate `blueprint`, `project-profile`, `default-project-profile`, `domain-management-portal`
and `policy-grant-create-project` submodules are folded into root files, because the three profiles
and the domain-level projects are fixed by the spec. Only projects (many per domain, owned by data
teams) and roles (needed before the lakehouse) are separate submodules.

### Delivery Phases

1. `modules/integration-roles`
2. Root domain, access, bucket, Tooling, admin project
3. Profiles, model governance project, profile grants
4. `modules/project` core (membership, Athena and shared Redshift connections)
5. Project opt-ins (lakehouse tenant, Redshift Serverless)
6. Generative AI, Git, alarms, cost estimation, deployer
7. Examples and tests

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| Second provider (`awscc`) | Domain with explicit Identity Center instance, project profiles, projects (incl. `ADMIN`), memberships, group profiles, profile grants and connections exist only in `awscc` | AWS-provider-only needs `local-exec` scripts (the first-generation module's problem) |
| `integration-roles` submodule | Roles must exist before the lakehouse (spec FR-004) | Two-pass lakehouse apply rejected in clarification |
| `modules/project` depends on lakehouse `modules/tenant` | Opt-in project data lake must be a governed lakehouse tenant (spec FR-021) | Native Glue database + workgroup would create an ungoverned second data lake |

## Open Verification Items

- `awscc_datazone_connection` `scope` value for project connections, and how an Athena connection is
  bound to a supplied role (`iam_properties.role_arn` alongside `athena_properties`, or a separate IAM
  connection). The external role must trust the project's workspace roles; document the required
  trust statement (principal tag `AmazonDataZoneProject`) for owners of external roles.
- The DataZone project workspace roles carry the `AmazonDataZoneProject` principal tag (verified; basis
  for the created data-access role's trust).
- Lakehouse `modules/tenant` interface at the pinned tag (principal inputs, zones, workgroup output).
- Exact AWS-managed policy names for the provisioning, manage-access and query execution roles.
- Admin project creation by a non-console (Terraform) principal and its precondition grant.

### Verification Results (implementation, 2026-12-17)

- **T011 managed policies**: taken from aws-ia (tested): `service-role/SageMakerStudioDomainExecutionRolePolicy`,
  `service-role/SageMakerStudioDomainServiceRolePolicy`, `service-role/SageMakerStudioQueryExecutionRolePolicy`,
  `service-role/SageMakerStudioProjectProvisioningRolePolicy`, `AmazonDataZoneSageMakerManageAccessRolePolicy`,
  `service-role/AmazonDataZoneGlueManageAccessRolePolicy`, `service-role/AmazonDataZoneRedshiftManageAccessRolePolicy`.
  Confirmed with IAM `GetPolicy` in account 566376086856 (dev-blue), 2026-12-17.
- **T044 lakehouse tenant interface (v0.5.0)**: inputs `platform` (= `platform_contract`), `name`
  (`^[a-z][a-z0-9]{1,31}$`, so the project module strips hyphens), `tenant` (`owner`, `sensitivity`, `zones`,
  `writers` map of `principal_arn`), `tags`; requires `aws.pricing`. Outputs used: `workgroup_name`,
  `namespaces`, `persona_policy_json["writer/project"]`, `monthly_cost_estimate`.
- **T040 connection binding**: implemented as `aws_location.access_role` + `athena_properties.workgroup_name`
  on one `awscc_datazone_connection`. Pending sandbox confirmation.
- **Deviation — project Redshift snapshots**: Redshift Serverless recovery points are service-managed
  (24 hours) with no Terraform-configurable retention; `redshift_snapshot_retention_days` is exported in
  `project_context.defaults` but not applied. Spec availability bullet for project warehouses needs
  amending, or manual snapshot scheduling added later.
- **Deviation — regional parameters**: `AZs` dropped; aws-ia uses only `VpcId`, `Subnets`, `S3Location`.
- **Deviation — KMS for domain execution role**: granted in the root key policy rather than an inline role
  policy, because the roles can be created before the key.
- **T047 project role tag**: DataZone tags project workspace roles `AmazonDataZoneProject = <project id>`
  (verified on `datazone_usr_role_*` in dev-blue), not `datazone:projectId`. Trust conditions and READMEs
  use `aws:PrincipalTag/AmazonDataZoneProject`.
- **Live plans (dev-blue, us-east-1, 2026-12-17)**: defaults 40, complete 80, lakehouse 45 resources to add;
  enabled=false plans nothing; all Terratest cases pass with no provider warnings.
- **Fix — plan-time role ARNs**: `modules/integration-roles` outputs build role ARNs from account and
  name (with `depends_on` on the roles) so a caller in the same configuration can branch on them at
  plan time; previously `for_each` in the root was unknown.
- **Fix — example tfvars**: account-specific placeholders removed from `terraform.auto.tfvars`, which
  overrode `TF_VAR_` values.
- **T031/T073 ephemeral apply (dev-blue, 2026-12-17)**: root module (Ephemeral) plus one SQL analytics
  project, 44 resources. Terraform creates the ADMIN project. Final apply succeeded, re-plan showed no
  changes, destroy removed all 44 resources. Apply attempts surfaced three bugs, all fixed:
  1. Tooling bucket policy denied uploads without an SSE header (`StringNotEqualsIfExists`), breaking
     DataZone environment deployment; now denies only explicit non-KMS encryption.
  2. Project `resource_tags` propagate to environment stacks, and the managed provisioning policy only
     allows `AmazonDataZone*` stack tag keys; projects now pass no resource tags (exception to FR-026).
  3. SageMaker rejects idle timeouts below 60 minutes; Baseline default raised from 30 to 60 and the
     input validated (deviation from the spec's "shorter idle timeout for Ephemeral and Development").
  Timing: admin project about 4 minutes, a project about 7 minutes, destroy 5.5 minutes; the clean-run
  total fits the 30-minute and 15-minute targets. DataZone leaves one log group per project environment
  after destroy (service-created, documented in README).

