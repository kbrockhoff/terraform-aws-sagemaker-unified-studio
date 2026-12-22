---
description: "Implementation tasks for the SageMaker Unified Studio domain module"
---

# Tasks: Unified Data and AI Studio Domain Module

**Input**: Design documents from `/specs/001-unified-studio-domain/`
**Prerequisites**: plan.md (revision 2), spec.md (revision 2)

**Organization**: Tasks are grouped by tier following the module's dependency hierarchy:
Setup → Foundation (identity, keys, network lookups) → Domain & Data → Domain Projects & Profiles →
Data Platform Connections → Project Submodule → Application (genAI, Git, alarms, cost, deployer) →
Examples & Tests → Polish.

## Format: `[ID] [P?] Description`

- **[ID]**: Sequential task number in execution order
- **[P]**: Can run in parallel with other [P] tasks in the same phase (different files, no data dependency)
- File paths are relative to the repository root (a reusable module, so no `iac/` directory)

## Path Conventions

- Root module: `*.tf` at repository root
- Submodules: `modules/integration-roles/`, `modules/project/`, `modules/deployer/`, `modules/cost-estimation/`
- Examples: `examples/defaults/`, `examples/complete/`, `examples/lakehouse/`
- Tests: `test/*.go` (Terratest, plan-only)
- Spec references: FR-### from spec.md

---

## Phase 1: Setup

**Purpose**: Providers, input contract and file skeleton

- [x] T001 Update `versions.tf`: `required_version = ">= 1.11"`, `hashicorp/aws >= 6.75.0` with `configuration_aliases = [aws.pricing]`, add `hashicorp/awscc >= 1.112.0`; keep `local.module_version`
- [x] T002 Create empty root files with section headers per plan.md structure: `s3.tf`, `blueprints.tf`, `profiles.tf`, `projects.tf`, `genai.tf`, `git.tf`, `iam.tf`
- [x] T003 [P] Create submodule skeletons (`main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`, `locals.tf`, `README.md`) in `modules/integration-roles/` and `modules/project/`; `modules/project/versions.tf` requires aws >= 6.75.0 and awscc >= 1.112.0
- [x] T004 Add root input variables with types, descriptions, defaults and validation in `variables.tf`: `network_config`, `identity_config`, `iam_config`, `storage_config`, `profiles_config`, `domain_projects_config`, `workspace_config`, `genai_config`, `git_config`, `lakehouse_config`, `redshift_config`, plus `domain_name`/`domain_description` (FR-001, FR-002, FR-009, FR-012, FR-015, FR-018, FR-027)
- [x] T005 Add cross-field validations in `variables.tf`: at least one profile enabled; `profiles_config.generative_ai` requires `genai_config.enabled`; `genai_config.foundation_model_ids` non-empty when enabled; `domain_projects_config.model_governance_enabled` cannot be false while genAI is enabled; `identity_config.instance_arn` matches `arn:aws:sso:::instance/ssoins-...`; `redshift_config.secret_arn` is a Secrets Manager ARN and `type` is `cluster` or `serverless` (FR-007, FR-009, FR-012)
- [x] T006 Extend `locals.tf` `environment_defaults` with `idle_timeout_minutes`, `max_ebs_volume_size_gb`, `network_isolation`, `log_retention_days`, `noncurrent_version_days`, `force_destroy`, `redshift_base_rpu`, `redshift_snapshot_retention_days` per the plan's environment table; `None` reads every value from `workspace_config`
- [x] T007 Add blueprint and profile maps in `locals.tf`: allowed blueprints by profile (All capabilities, SQL analytics, Generative AI), genAI blueprint list, forbidden list `["DataLake", "LakehouseCatalog", "RedshiftServerless"]`, the computed set of enabled blueprints, and a `check` block failing if any forbidden blueprint is enabled (FR-010, FR-011)
- [x] T008 Run `terraform fmt -recursive && terraform init -backend=false && terraform validate` in `examples/defaults` - setup checkpoint

---

## Phase 2: Foundation Tier (identity roles, encryption, network lookups)

**Purpose**: Everything the domain references; `modules/integration-roles` must work standalone before the lakehouse

**⚠️ CRITICAL**: Blocks the domain (Phase 3)

- [x] T009 [P] Add `modules/integration-roles/variables.tf`: `enabled`, `name_prefix`, `tags`, `kms_key_arn` (optional), `create_roles` object (`domain_execution`, `domain_service`, `query_execution`, `provisioning`, `manage_access`, all default true), `secret_arns` (list, default empty)
- [x] T010 Implement the 5 IAM roles in `modules/integration-roles/main.tf` with `aws_iam_policy_document` trust on `datazone.amazonaws.com` and `aws:SourceAccount`; domain execution adds `sts:TagSession`, `sts:SetContext` and `aws:TagKeys datazone*`; names `<name_prefix>-sus-{domain-execution,domain-service,query-execution,provisioning,manage-access}`, path `/service-role/` (FR-003, FR-004)
- [x] T011 Attach AWS-managed policies in `modules/integration-roles/main.tf` (`SageMakerStudioDomainExecutionRolePolicy`, `SageMakerStudioDomainServiceRolePolicy`, `SageMakerStudioQueryExecutionRolePolicy`, `SageMakerStudioProjectProvisioningRolePolicy`, Glue/Redshift/SageMaker DataZone manage-access policies); verify exact names and ARNs in the AWS IAM managed policy reference before committing (plan open item)
- [x] T012 Add inline policies in `modules/integration-roles/main.tf`: `secretsmanager:GetSecretValue` on DataZone-tagged secrets and on `secret_arns` for manage-access. (KMS access for the domain execution role is granted in the root key policy, T015, because the roles may be created before the key exists.)
- [x] T013 Add `modules/integration-roles/outputs.tf`: each role ARN and name, plus `lakehouse_integration_principal_arns` = provisioning + manage-access ARNs (FR-004)
- [x] T014 Wire `iam.tf`: call `module "integration_roles"` only for roles without an ARN in `iam_config`; resolve `local.*_role_arn` from `iam_config` first, module output second; pass `redshift_config.secret_arn` to `secret_arns`
- [x] T015 [P] Extend the key policy in `kms.tf`: allow domain execution role, `datazone.amazonaws.com` with `aws:SourceAccount`, S3 via `kms:ViaService`, and Redshift Serverless grant creation (`kms:CreateGrant` with `kms:GrantIsForAWSResource`) (FR-028)
- [x] T016 [P] Add network lookups in `dependencies.tf`: `data.aws_subnets` by `var.networktags_name` tag when `network_config.subnet_ids` is empty, `data.aws_subnet` per subnet for AZs and CIDRs, `data.aws_ssoadmin_application` when `lakehouse_config.identity_center_application_arn` is set; add `terraform_data` preconditions for ≥ 2 subnets in distinct AZs in `network_config.vpc_id` (FR-032)
- [x] T017 Run `terraform validate` for root and `modules/integration-roles` - foundation checkpoint

**Checkpoint**: Roles, key and network resolution ready; integration roles can be applied before the lakehouse

---

## Phase 3: Domain & Data Tier

**Purpose**: Domain, access, shared storage and the Tooling capability

**Dependencies**: Phase 2

- [x] T018 Create `awscc_datazone_domain.main` in `main.tf`: `domain_version = "V2"`, name from `domain_name` or `"${name_prefix}-studio"`, execution and service role ARNs, `kms_key_identifier`, `single_sign_on = { type = "IAM_IDC", user_assignment = "MANUAL", idc_instance_arn = identity_config.instance_arn }`, tags as awscc key/value list from `local.common_tags`; `depends_on` role policy attachments so destroy deletes the domain first (FR-001, FR-002)
- [x] T019 Add lakehouse identity precondition in `main.tf`: when lakehouse integration is enabled, `data.aws_ssoadmin_application` `instance_arn` must equal `identity_config.instance_arn` (FR-017)
- [x] T020 [P] Add `awscc_datazone_group_profile` per `identity_config.group_ids` and `aws_datazone_user_profile` (`SSO_USER`) per `identity_config.user_ids` in `main.tf` (FR-002)
- [x] T021 [P] Implement the tooling bucket in `s3.tf` (count 0 when `storage_config.s3_bucket_name` set): bucket name from prefix + account + region, SSE-KMS with bucket key, versioning, public access block, `BucketOwnerEnforced`, TLS-only and KMS-only bucket policy, lifecycle expiring non-current versions per `effective_config`, `force_destroy` per `effective_config`, `local.common_data_tags` (FR-013)
- [x] T022 Add `awscc_datazone_policy_grant` `CREATE_PROJECT` on `root_domain_unit_id` for each `identity_config.project_creator_group_ids` entry in `main.tf` (FR-005)
- [x] T023 Configure Tooling in `blueprints.tf`: `data.aws_datazone_environment_blueprint` (managed) lookup, `aws_datazone_environment_blueprint_configuration` with provisioning and manage-access roles, `enabled_regions = [region]`, regional parameters `VpcId`, `Subnets`, `AZs`, `S3Location = s3://<bucket>/datazone`, global parameters `sagemakerQueryExecutionRoleArn` and `projectRolePolicyArns` (FR-008)
- [x] T024 Add remaining blueprint configurations in `blueprints.tf` for `local.enabled_blueprints` (EMR, MLExperiments, Workflows with VPC parameters; Bedrock/PartnerApps without), plus `aws_datazone_policy_grant` `CREATE_ENVIRONMENT_FROM_BLUEPRINT` per blueprint on the root unit (FR-011)
- [x] T025 Run `terraform validate` and `terraform plan` on `examples/defaults` - domain checkpoint

**Checkpoint**: Domain with access, storage and Tooling plans successfully

---

## Phase 4: Domain Projects & Profiles

**Purpose**: Admin project, model governance, three standard profiles

**Dependencies**: Phase 3 (Tooling configured, CREATE_PROJECT grant)

- [x] T026 Build environment configuration lists in `profiles.tf` locals: Tooling first (`deployment_order = 0`, overrides `idleTimeoutInMinutes`, `maxEbsVolumeSize`, `enableNetworkIsolation`, `logGroupRetention`, `gitConnectionArn`), then ON_CREATE, then ON_DEMAND, alphabetical within each group; emit `parameter_overrides = null` when empty (awscc positional-drift workaround from aws-ia)
- [x] T027 Create `awscc_datazone_project_profile` for each enabled entry of `profiles_config` (names exactly `All capabilities`, `SQL analytics`, `Generative AI`) on the root unit in `profiles.tf`; All capabilities adds Bedrock and PartnerApps only when genAI is on (FR-009, FR-012)
- [x] T028 Add `awscc_datazone_policy_grant` `CREATE_PROJECT_FROM_PROJECT_PROFILE` per enabled profile and project-creator group in `profiles.tf` (FR-009)
- [x] T029 Create the admin project in `projects.tf`: `awscc_datazone_project` `project_category = "ADMIN"`, name `${name_prefix}-admin`, root unit; preconditions that Tooling's configuration includes the current region and the CREATE_PROJECT grant exists; count from `domain_projects_config.admin_project_enabled` (FR-006)
- [x] T030 Create the model governance profile `Generative AI model governance` (no environment configurations) and `awscc_datazone_project` `${name_prefix}-model-governance` in `projects.tf`; count from `domain_projects_config.model_governance_enabled` (FR-007)
- [x] T031 Verify against a sandbox account that a Terraform (non-console) principal can create the ADMIN-category project; record the result in `specs/001-unified-studio-domain/plan.md` Open Verification Items
- [x] T032 Run `terraform validate` and `terraform plan` on `examples/defaults` - profiles checkpoint

**Checkpoint**: Defaults plan includes admin project, model governance project, All capabilities and SQL analytics

---

## Phase 5: Data Platform Connections (root)

**Purpose**: Register lakehouse and external Redshift once for every project

**Dependencies**: Phase 3

- [x] T033 [P] Define `lakehouse_config` object in `variables.tf` (already declared in T004) with fields `enabled`, `catalog_name`, `data_access_role_arn`, `platform_contract` (any), `tenants` (map of objects with `athena_workgroup_name`), `identity_center_application_arn`; document that values come from `kbrockhoff/lakehouse/aws` outputs and are never looked up (FR-015)
- [x] T034 [P] Grant the manage-access role read on `redshift_config.secret_arn` (via T012/T014 wiring) and add a `check` block that the module creates no `aws_redshift*` resources at the root (FR-018)
- [x] T035 Add root `outputs.tf`: `domain_id`, `domain_arn`, `portal_url`, `root_domain_unit_id`, `project_profile_ids` (map by name), `admin_project_id`, `model_governance_project_id`, role ARNs, `lakehouse_integration_principal_arns`, `s3_bucket_name`, and `project_context` object (domain and root unit IDs, profile IDs, `vpc_id`, `subnet_ids`, subnet CIDRs, `kms_key_arn`, lakehouse settings, Redshift connection settings, environment defaults) (FR-034)
- [x] T036 Run `terraform validate` - connections checkpoint

---

## Phase 6: Project Submodule (core)

**Purpose**: Projects, memberships and connections to shared data platforms

**Dependencies**: Phase 5 (`project_context`)

- [x] T037 Add `modules/project/variables.tf`: `enabled`, `project_context`, `project_name`, `description`, `profile` (validated against `keys(project_context.project_profile_ids)` and the three allowed names), `owners`/`contributors` (objects with `group_ids`, `user_ids`), `data_access_config` (`athena_workgroup_name`, `role_arn`, paired validation), `data_lake_config` (`create` false, `zones`, `sensitivity`), `redshift_config` (`connect_shared` true, `create_serverless` false, `base_capacity` null), `tags`; reject `data_access_config` together with `data_lake_config.create` (FR-019, FR-021, FR-021a)
- [x] T038 Create `awscc_datazone_project` in `modules/project/main.tf` with `project_profile_id` from the profile name, root unit, `resource_tags` from tags (FR-019)
- [x] T039 [P] Create `awscc_datazone_project_membership` for owners (`PROJECT_OWNER`) and contributors (`PROJECT_CONTRIBUTOR`) in `modules/project/membership.tf` (FR-020)
- [x] T040 Create the Athena connection in `modules/project/connections.tf`: `awscc_datazone_connection` scoped to the project with `athena_properties.workgroup_name` and the data-access role (`iam_properties.role_arn` or a paired IAM connection — confirm the binding in a sandbox and record it in plan.md); no resources or data sources on the external workgroup or role (FR-021)
- [x] T041 [P] Create the shared Redshift connection in `modules/project/connections.tf` when `project_context.redshift` is set and `connect_shared`: `redshift_properties` with `storage.cluster_name` or `workgroup_name`, `host`, `port`, `database_name`, `credentials.secret_arn` (FR-022)
- [x] T042 Add `modules/project/outputs.tf`: `project_id`, `data_access_role_arn`, `athena_workgroup_name`, `redshift_workgroup_name`, `monthly_cost_estimate` (FR-025, FR-030)
- [x] T043 Run `terraform validate` in `modules/project` - project core checkpoint

---

## Phase 7: Project Opt-ins (data lake, Redshift Serverless)

**Purpose**: Project-owned resources, off by default

**Dependencies**: Phase 6

- [x] T044 Verify the lakehouse `modules/tenant` interface at `v0.5.0` (inputs for `platform_contract`, tenant name, zones, writers/readers, outputs for workgroup name) by reading `/Users/kbrockhoff/git/kbrockhoff/terraform-aws-lakehouse/modules/tenant/variables.tf` and `outputs.tf`; record the mapping in plan.md
- [x] T045 Create `aws_iam_role.data_access` in `modules/project/data-lake.tf` (count on `data_lake_config.create`): name `${name_prefix}-${project_name}-data-access`, trust `sts:AssumeRole`/`sts:TagSession` from the account root with condition `aws:PrincipalTag/AmazonDataZoneProject` = project ID (FR-021a, FR-025)
- [x] T046 Call `module "tenant"` in `modules/project/data-lake.tf` from `git::https://github.com/kbrockhoff/terraform-aws-lakehouse.git//modules/tenant?ref=v0.5.0` with `project_context.lakehouse.platform_contract`, tenant name = project name, zones, sensitivity, writer = `aws_iam_role.data_access`; Athena connection uses its workgroup (FR-021a)
- [x] T047 Verify in a sandbox that DataZone project workspace roles carry the `AmazonDataZoneProject` (originally assumed `datazone:projectId`) principal tag; adjust the T045 trust condition if not and record in plan.md
- [x] T048 [P] Create Redshift Serverless in `modules/project/redshift.tf` (count on `redshift_config.create_serverless`): `aws_redshiftserverless_namespace` (KMS key, `manage_admin_password = true`, data tags), `aws_security_group` (ingress 5439 from domain subnet CIDRs only), `aws_redshiftserverless_workgroup` (domain subnets, `publicly_accessible = false`, `enhanced_vpc_routing = true`, base capacity from input or environment default, max 4 x base), `aws_redshiftserverless_usage_limit`, and snapshot retention per environment (FR-023, FR-028)
- [x] T049 Point the project Redshift connection at the project workgroup when created, otherwise the shared one, in `modules/project/connections.tf` (FR-022, FR-023)
- [x] T050 Add project cost estimate in `modules/project/cost.tf`: Redshift Serverless base RPU-hour price from the pricing provider (zero when not created) plus tenant estimate output from the lakehouse tenant module (FR-030)
- [x] T051 Run `terraform validate` in `modules/project` - opt-ins checkpoint

**Checkpoint**: Project with default flags plans no owned data resources; each flag adds only its own

---

## Phase 8: Application Tier (genAI, Git, alarms, cost, deployer)

**Dependencies**: Phases 3–7

- [x] T052 [P] Implement generative AI in `genai.tf` (count on `genai_config.enabled`): `aws_bedrock_inference_profile` per `foundation_model_ids` (copy from foundation model ARN, tagged), SSM parameters `/amazon/datazone/q/<domain_id>/q-enabled`, `/auth-mode` (`IAM` or `IAM_IDC` with subscription) and `/amazon/datazone/q/<domain_id>` when `q_subscription_arn` set (FR-012)
- [x] T053 [P] Implement Git in `git.tf`: `aws_codeconnections_host` when `git_config.host_url` set, `aws_codeconnections_connection` tagged `for-use-with-all-datazone-projects = true`; feed ARN to Tooling `gitConnectionArn` (FR-014)
- [x] T054 [P] Extend `alarms.tf`: EventBridge rules on CloudTrail DataZone and IAM events (domain, policy grant, project membership, integration role changes) targeting the SNS topic, with topic policy for `events.amazonaws.com`; count on `effective_config.alarms_enabled` (FR-029)
- [x] T055 [P] Extend `modules/cost-estimation` and `cost-estimation.tf`: S3 storage baseline, EventBridge rules, SNS, KMS key count; Bedrock inference profiles and DataZone domain priced at zero with notes (FR-030)
- [x] T056 Update `modules/deployer/main.tf` with three policy scopes keyed `integration_roles`, `domain`, `project`: IAM on `${name_prefix}-sus-*` and project data-access roles, DataZone/awscc actions, S3 on the tooling bucket, KMS on the module key, SSM on `/amazon/datazone/q/*`, Bedrock inference profiles, CodeConnections, EventBridge/SNS, Redshift Serverless and EC2 security groups (project scope), Secrets Manager describe on supplied secret ARNs; no wildcard actions on unrelated services; README notes lakehouse tenant permissions come from the lakehouse deployer (FR-031)
- [x] T057 Run `terraform validate` on root and all submodules - application checkpoint

---

## Phase 9: Examples & Tests

**Dependencies**: Phase 8

- [x] T058 [P] Update `examples/defaults/` (`main.tf`, `variables.tf`, `outputs.tf`, `terraform.auto.tfvars`, `README.md`): required inputs only (`name_prefix`, `network_config.vpc_id`, `identity_config.instance_arn`, one group)
- [x] T059 [P] Update `examples/complete/`: Production, genAI with one model, Git, alarms, external Redshift (`redshift_config`), and one `modules/project` call with both opt-ins on
- [x] T060 [P] Create `examples/lakehouse/`: `modules/integration-roles`, root module with `iam_config` from it and `lakehouse_config` from variables (mock lakehouse outputs in `terraform.auto.tfvars`), and one `modules/project` with an external `data_access_config`; README documents the four-stage pipeline and the external role trust statement
- [x] T061 Update `test/defaults_test.go`: plan contains domain, admin project, model governance project, `All capabilities` and `SQL analytics` profiles; contains no `aws_bedrock_inference_profile`, no `aws_lakeformation_*`, and no blueprint configuration for DataLake, LakehouseCatalog or RedshiftServerless
- [x] T062 [P] Update `test/complete_test.go`: genAI resources, Generative AI profile, Git connection, alarm rules, project Redshift Serverless and project tenant present
- [x] T063 [P] Create `test/lakehouse_test.go`: plan succeeds; project plans an Athena connection and no resources on the external workgroup or role
- [x] T064 [P] Create `test/validation_test.go`: plan fails for no profiles enabled, Generative AI profile without genAI, model governance off with genAI on, project profile outside the three, only one of the external data-access pair, external pair plus `data_lake_config.create`
- [x] T065 Add enabled=false assertion (zero resources) to `test/main_test.go` or the existing `test-enabled-false` target (FR-033)
- [x] T066 Run `make test` - plan-only test checkpoint

---

## Phase 10: Polish & Cross-Cutting Concerns

- [x] T067 [P] Apply `common_tags`/`common_data_tags` audit: every taggable resource in root and submodules (awscc tag lists included) has tags (FR-026)
- [x] T068 [P] Update `README.md`: features, usage (root + project), deployment order, prerequisites (VPC endpoints, Identity Center, external role trust), environment table, lakehouse and Redshift integration
- [x] T069 [P] Update `AGENTS.md` Components section with root module, integration-roles, project, deployer and cost-estimation responsibilities
- [x] T070 [P] Write submodule READMEs in `modules/integration-roles/README.md` and `modules/project/README.md`
- [x] T071 Run `make docs` (terraform-docs) for root and submodules
- [x] T072 Run `make pre-commit` (fmt, validate, TFLint) and Checkov; fix or justify (inline `#checkov:skip` with reason) every HIGH/CRITICAL finding
- [x] T073 Run `make test-examples-full` in a sandbox account with `environment_type = "Ephemeral"`: verify apply within 30 minutes, re-apply shows 0 changes, destroy leaves nothing behind; record results in plan.md
- [x] T074 Update `specs/001-unified-studio-domain/plan.md` Open Verification Items with all outcomes from T011, T031, T040, T044, T047

---

## Dependencies & Execution Order

### Phase Dependencies

1. **Setup (1)** → no dependencies
2. **Foundation (2)** → Setup; blocks everything that references roles, key or subnets
3. **Domain & Data (3)** → Foundation
4. **Domain Projects & Profiles (4)** → Domain (Tooling + CREATE_PROJECT grant)
5. **Data Platform Connections (5)** → Domain; can run alongside Phase 4
6. **Project core (6)** → Phase 5 (`project_context`) and Phase 4 (profile IDs)
7. **Project opt-ins (7)** → Phase 6
8. **Application (8)** → Phases 3–7 (deployer needs the final resource list)
9. **Examples & Tests (9)** → Phase 8
10. **Polish (10)** → Phase 9

### Runtime Provisioning Order (consumers)

`modules/integration-roles` → `kbrockhoff/lakehouse/aws` (`studio_config`, tenant grants for external
project roles) → root module → `modules/project` per project.

### Parallel Opportunities

- Phase 1: T003 alongside T002
- Phase 2: T009, T015, T016 (different files)
- Phase 3: T020 and T021
- Phase 5: T033 and T034; Phase 5 overall alongside Phase 4
- Phase 6: T039 and T041
- Phase 7: T048 alongside T045–T047
- Phase 8: T052–T055
- Phase 9: T058–T060, then T062–T064
- Phase 10: T067–T070

### Validation Checkpoints

T008, T017, T025, T032, T036, T043, T051, T057, T066, T072, T073

### Environment Order

Examples and tests are plan-only across environment types; the one live run (T073) uses `Ephemeral`.
Consumers promote Development → Testing → UAT → Production by changing `environment_type` per state.
