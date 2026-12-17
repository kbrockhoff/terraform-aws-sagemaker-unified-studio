# Infrastructure Specification: Unified Data and AI Studio Domain Module

**Spec ID**: `001-unified-studio-domain`
**Created**: 2026-12-16
**Revised**: 2026-12-17 (revision 2: vendor-module structure with administrative and model governance
projects; data lake and data warehouse connected at root, created per project only on request)
**Status**: Draft
**Input**: User description: "terraform module with standard Brockhoff Cloud terraform module qualities which
provisions the similar resources to these two terraform modules:
/Users/kbrockhoff/git/kbrockhoff/terraform-aws-sagemaker-universal-studio-v1
/Users/kbrockhoff/git/aws-ia/terraform-aws-sagemaker-unified-studio"
Follow-ups: "another requirement is integration with /Users/kbrockhoff/git/kbrockhoff/terraform-aws-lakehouse
where the lakehouse module is provisioned first"; "require a project profile from [All capabilities,
Generative AI, SQL analytics]"; "Adopt the approach of /Users/kbrockhoff/git/aws-ia/terraform-aws-sagemaker-unified-studio
with its administrative and model governance projects. For datalake support inputs from
kbrockhoff/lakehouse/aws at the root level. in a project submodule, support athena workgroup input and a
flag set to false by default to optionally create project-level data lake resources. For redshift, take
same approach, where external redshift cluster can be supplied at root level and project module
optionally allows create of project level redshift serverless"

## Executive Summary *(mandatory)*

This specification defines a reusable infrastructure module that provisions a unified data, analytics
and AI studio domain: the governed workspace where data teams discover data, run SQL analytics, build
machine learning models and develop generative AI applications.

The design follows the vendor-published reference module. The root module owns everything a domain
needs exactly once:

- the domain and the service identities it runs under
- encrypted shared storage and the base tooling capability
- the domain's **administrative project**, which turns on the domain management portal
- the hidden **model governance project**, which governs access to generative AI models
- three project profiles (All capabilities, Generative AI, SQL analytics)
- single sign-on access for existing identity groups

Data platforms are **connected, not created**, at the domain level. The root module accepts the
outputs of the Brockhoff lakehouse module and, optionally, an existing data warehouse, and makes them
available to every project. A project submodule creates projects, assigns members, and connects each
project to a lakehouse query workgroup and the shared data warehouse. Project-owned data lake
resources and a project-owned serverless data warehouse are created only when a project explicitly
turns them on; both are off by default.

The module meets the Brockhoff Cloud module standards: standard naming and tagging context,
environment-type driven defaults, customer-managed encryption, optional alarms, monthly cost
estimation, least-privilege deployment permissions and plan-only automated tests.

## Problem Statement *(mandatory)*

### Current State

- The first-generation internal module creates the domain, blueprint configurations and project
  profiles by calling external command-line scripts. Those resources are invisible to infrastructure
  state, so drift goes undetected, updates are unreliable, and destroy leaves resources behind.
- The vendor-published module manages everything declaratively and includes the administrative and
  model governance projects, but it does not follow Brockhoff Cloud conventions (naming/tagging
  context, environment types, cost estimation, deployer permissions), uses provider-managed storage
  encryption by default, and lets every project create its own data lake databases, catalogs and
  data warehouse.
- The governed lakehouse platform already holds the organization's tables and access policies, but
  data teams have no governed workspace on top of it, and neither reference module knows about it.

### Desired State

- A single root module call creates a fully usable studio domain, including its administrative and
  model governance projects, fully managed through declarative infrastructure state.
- The lakehouse and any existing data warehouse are registered once at the root and reused by every
  project, so data stays in governed, shared platforms by default.
- Projects get their own data lake or serverless data warehouse resources only by explicit opt-in.
- Secure, environment-type driven defaults from short-lived development domains to production.

### Business Impact

- **Benefits**: New domains in under an hour; identical, reviewable configuration across
  environments; one governed copy of data instead of per-project silos; clear cost attribution;
  safe self-service project creation.
- **Risks if not implemented**: Configuration drift from the script-based module; ungoverned
  per-project data stores and warehouses accumulating cost; inconsistent security posture.

## Infrastructure Requirements *(mandatory)*

### Functional Requirements

**Domain, identities and access (root module)**

- **FR-001**: Module MUST create one current-generation studio domain with a configurable name and
  description, defaulting the name from the standard name prefix.
- **FR-002**: Module MUST enable single sign-on through a specified central identity source instance
  and grant domain access to a configurable list of identity groups and, optionally, individual users.
  Access MUST be explicitly assigned (no automatic access for every identity).
- **FR-003**: Module MUST provide the domain execution, domain service, query execution, blueprint
  provisioning and blueprint access-management identities, each scoped to its function and trusted
  only by the studio service within the deploying account. Each MAY instead be supplied by the
  consumer, in which case it is not created.
- **FR-004**: An integration-identities submodule MUST be able to create these identities on its own,
  named from the standard name prefix rather than the domain identifier, so they exist before the
  lakehouse is deployed. The root module MUST use them when supplied, or call the submodule itself
  when not.
- **FR-005**: Module MUST grant the right to create projects on the domain's root unit to the
  configured project-creator identity groups.

**Domain-level projects (root module)**

- **FR-006**: Module MUST create the domain's administrative project, which enables the domain
  management portal. It is on by default and can be turned off.
- **FR-007**: Module MUST create the model governance project profile and the hidden model
  governance project used to govern access to generative AI models. It is on by default and can be
  turned off; turning it off is rejected while generative AI capabilities are enabled.

**Workspace capabilities and project profiles (root module)**

- **FR-008**: Module MUST enable the base tooling capability for the domain, configured with the
  consumer's private network, subnets, shared storage location and query execution identity, and
  optionally with extra permission policies attached to every project's identity.
- **FR-009**: Module MUST create project profiles chosen only from **All capabilities**,
  **Generative AI** and **SQL analytics**. All capabilities and SQL analytics are on by default;
  Generative AI is off by default and requires the generative AI flag (FR-012). At least one MUST be
  enabled (validated at plan time).
- **FR-010**: No project profile MAY include capabilities that create data lake databases, table
  catalogs or a serverless data warehouse. Those are created only through the project submodule's
  opt-in flags (FR-021a, FR-023).
- **FR-011**: Module MUST enable only the workspace capabilities the enabled profiles use, and apply
  workspace limits (idle shutdown timeout, maximum storage per user workspace) with defaults set by
  environment type.
- **FR-012**: Module MUST manage generative AI capabilities behind one flag, off by default: the
  generative AI workspace capabilities, application inference profiles for a configurable list of
  foundation models, and the built-in AI coding assistant settings (free tier by default; a paid
  subscription when supplied). With the flag on, All capabilities also includes the generative AI
  capabilities.
- **FR-013**: Module MUST provision encrypted shared object storage for tooling and project artifacts,
  or accept an existing storage location.
- **FR-014**: Module MUST optionally create a source code repository connection to a
  consumer-specified external Git provider.

**Data platform connections (root module)**

- **FR-015**: Module MUST accept, as inputs, the outputs of the Brockhoff lakehouse module (shared
  table catalog name, data-access identity, platform contract, identity application and tenant query
  workgroups) rather than looking resources up by naming convention. Lakehouse integration is
  optional; without it, projects have no lakehouse data access.
- **FR-016**: Module MUST NOT create, change or remove the lakehouse's account-wide catalog settings,
  data-lake administrators or data permissions. The lakehouse remains the single authority for data
  access.
- **FR-017**: Module MUST verify at plan time that the domain and the lakehouse use the same central
  identity source instance.
- **FR-018**: Module MUST optionally accept an existing, externally managed data warehouse
  (provisioned cluster or serverless workgroup, with its endpoint, database and credential secret
  reference) and expose it for projects to connect to. The module MUST NOT create or modify the
  external warehouse.

**Project submodule**

- **FR-019**: A project submodule MUST create a project in an existing domain from one of the enabled
  profiles (All capabilities, Generative AI, SQL analytics); any other profile fails at plan time.
- **FR-020**: The project submodule MUST assign owner and contributor membership to identity groups
  and, optionally, individual users or roles.
- **FR-021**: The project submodule MUST accept an external query workgroup that it does not manage
  (normally a lakehouse tenant query workgroup) together with an external data-access identity that
  is already granted access to it and to the lakehouse tables. The two are supplied as a pair; one
  without the other fails at plan time. The project is connected to the workgroup and the lakehouse
  catalog using that identity. The module MUST NOT create, change or delete the external workgroup or
  identity.
- **FR-021a**: A flag, **false by default**, MUST optionally create project-level data lake resources
  instead: a project-owned lakehouse tenant (table namespaces and its query workgroup, provisioned
  through the Brockhoff lakehouse module's tenant capability) plus a project data-access identity
  that the tenant grants access to. Supplying the external pair and turning on the flag together
  fails at plan time. A project with neither has no lakehouse data access.
- **FR-022**: The project submodule MUST connect the project to the root-level external data warehouse
  when one is configured (FR-018), unless the project opts out.
- **FR-023**: A flag, **false by default**, MUST optionally create a project-level serverless data
  warehouse in the domain's private network, encrypted with the customer-managed key, and connect
  the project to it.
- **FR-024**: Projects MUST be isolated from each other: each runs under its own scoped permissions and
  sees no other project's data unless granted through the lakehouse or the domain's governed sharing.
- **FR-025**: The project submodule MUST output the data-access identity and query workgroup the
  project uses (external or created), so they can be referenced in other lakehouse grants. Only the
  identity created under FR-021a is managed by the module; it is trusted only by the project's own
  workspace identities.

**Brockhoff Cloud module standards**

- **FR-026**: Module MUST accept the standard naming prefix and tags from the shared context module and
  apply them, plus module name, version and environment type, to every taggable resource; data
  storage resources additionally receive data tags. Projects
  are the exception: project resource tags propagate to the provider's environment stacks, whose
  provisioning permissions allow only provider-defined tag keys, so projects carry the provider's
  own tags instead.
- **FR-027**: Module MUST derive defaults from the environment type (None, Ephemeral, Development,
  Testing, UAT, Production, MissionCritical) and allow explicit overrides through grouped
  configuration objects.
- **FR-028**: Module MUST encrypt the domain metadata, shared storage and any project-level data
  warehouse with a customer-managed key, either created or supplied.
- **FR-029**: Module MUST optionally create alarms for security- and availability-relevant domain
  events, delivered to a created or supplied notification topic; off by default below Production.
- **FR-030**: Module MUST publish an estimated monthly fixed cost for the resources it creates, and the
  project submodule MUST do the same for opt-in project resources.
- **FR-031**: A deployer submodule MUST produce least-privilege permission policies for CI/CD to plan,
  apply and destroy the root module, the integration-identities submodule and the project submodule.
- **FR-032**: Module MUST place workspace resources into subnets selected by network classification
  tags when explicit subnet identifiers are not supplied.
- **FR-033**: Turning the module's disable switch on MUST result in zero resources created.
- **FR-034**: Module MUST expose outputs needed for composition: domain identifier and portal URL,
  root domain unit, project profile identifiers, administrative and model governance project
  identifiers, identity ARNs, storage location, key identifier, data platform connection settings
  and cost estimate.

### Non-Functional Requirements

#### Performance

- A first-time apply of the root module with defaults completes within 30 minutes.
- A project created through the project submodule (no opt-in resources) is ready within 15 minutes;
  with a project-level serverless data warehouse, within 25 minutes.
- Plan of an unchanged deployment completes within 2 minutes.

#### Availability

- The domain relies on the provider's managed regional service; the module adds no single points of
  failure of its own.
- Recovery is by redeployment from code: a destroyed domain can be recreated with identical
  configuration within 1 hour (RTO). Shared storage follows the environment-type RPO (Development 24h,
  UAT 12h, Production 1h, MissionCritical 5m) through versioning and retention.
- Project-level serverless data warehouses keep the provider's service-managed recovery points
  (24 hours); longer retention is out of scope for this release.

#### Security

- All data at rest (domain metadata, shared storage, project warehouses) is encrypted with a
  customer-managed key.
- All service communication uses TLS 1.2 or higher; shared storage rejects unencrypted transport.
- Shared storage blocks all public access; project warehouses are not publicly accessible.
- Workspace compute and project warehouses run in private subnets.
- Every service identity has only the permissions its function needs and trusts only the studio
  service in the deploying account.
- External data warehouse credentials are referenced by secret, never passed as plain values.
- User access comes only from the central identity source; the module creates no long-lived user
  credentials.

#### Scalability

- One domain supports at least 50 projects and 500 users without module changes.
- Adding a project, profile, identity group or data platform connection is an additive change that
  does not replace the domain.

## Service Level Objectives (SLOs) *(mandatory)*

- **Deployment success**: 100% of plan-only automated test runs succeed on every pull request.
- **Idempotence**: Re-applying an unchanged configuration produces 0 planned changes.
- **Clean teardown**: Destroying a deployment removes 100% of module-created resources (verified on an
  ephemeral deployment before each major release).
- **Provisioning time**: Domain ready within 30 minutes; project ready within 15 minutes (25 with a
  project warehouse).
- **Recovery**: Domain recreated from code within 1 hour of loss.

## Cost Constraints *(mandatory)*

### Budget

- Root module fixed cost (keys, idle storage, alarms, notification topic) MUST stay under $10/month
  per domain with no workloads.
- Opt-in project resources are reported separately by the project submodule's cost estimate; a
  project-level serverless data warehouse at its minimum capacity is billed only while running.
- Workload costs (queries, notebooks, inference, training) are usage-based and excluded.

### Cost Optimization

- Shared data platforms by default; per-project data stores and warehouses only on request.
- Workspace compute shuts down after idle timeout (60 minutes, the provider's minimum).
- Project warehouses use the minimum base capacity for the environment type.
- Monitoring, alarms and optional connections are off by default in development environment types.

## Success Criteria *(mandatory)*

### Code Validation

- [ ] Formatting, validation and lint checks pass with zero errors on the module and all submodules.
- [ ] Generated reference documentation is current for the module and every submodule.
- [ ] Plan-only tests pass for the default, complete and lakehouse examples.
- [ ] Every taggable resource carries the standard tags plus module name, version and environment type.
- [ ] Turning the module's disable switch on plans zero resources.
- [ ] With defaults, plans include the administrative project, the model governance project, the All
      capabilities and SQL analytics profiles, and no generative AI resources.
- [ ] No profile includes data lake database, table catalog or serverless data warehouse capabilities.
- [ ] A project with default flags plans no project-owned data lake or warehouse resources; each flag
      adds only its own resources.
- [ ] A project given an external query workgroup and data-access identity plans no changes to either;
      supplying only one of the pair, or the pair plus the data lake flag, fails at plan time.
- [ ] Disabling all three profiles, requesting a project from another profile, or disabling model
      governance while generative AI is on, fails at plan time.

### Security Validation

- [ ] Static security scanning reports no HIGH or CRITICAL findings.
- [ ] Every data store is encrypted with the customer-managed key.
- [ ] Shared storage blocks public access and denies unencrypted transport.
- [ ] Every service identity trust policy restricts the caller to the studio service and the deploying
      account.
- [ ] The module plans no changes to lakehouse account-wide settings, administrators or permissions,
      and no changes to the external data warehouse.

### Performance Validation

- [ ] An ephemeral deployment of the complete example reaches a usable domain within 30 minutes and a
      usable project within a further 15 minutes.
- [ ] Re-applying the ephemeral deployment shows 0 changes.

### Operational Validation

- [ ] Destroying the ephemeral deployment leaves no module-created resources behind.
- [ ] A domain administrator can open the domain management portal through the administrative
      project.
- [ ] An identity group listed in the inputs can sign in and create a project from an enabled profile.
- [ ] A project member can query a lakehouse table their tenant grant allows through the connected
      query workgroup, and is denied one it does not.
- [ ] A project connected to the external data warehouse can run a query against it.
- [ ] A first-time deployment in order (integration identities, lakehouse, domain, project) succeeds
      with one apply per step.
- [ ] The cost estimate outputs list each billable resource type.

## Assumptions *(include if making assumptions)*

- Target cloud is AWS, single account and region; all data platforms are in the same account and
  region as the domain.
- A central identity source instance exists and contains the groups to be granted access.
- A private network with at least two private subnets in different availability zones exists.
- The lakehouse is deployed by the Brockhoff lakehouse module with its identity integration pointed at
  the same identity source, and its tenant capability is available to project pipelines.
- An external data warehouse, when supplied, is reachable from the domain's private subnets and has a
  credential secret the studio can be granted read access to.
- Default workspace limits follow the first-generation module: 60-minute idle timeout, 100 GB maximum
  workspace storage.

## Out of Scope *(include if explicitly excluding items)*

- Creating the private network, subnets, network endpoints or identity source groups.
- Creating or modifying the shared lakehouse platform or the external data warehouse.
- Project profiles other than All capabilities, Generative AI and SQL analytics; custom profiles.
- Multi-account domain association; domain unit hierarchy beyond the root unit.
- Data source publishing to the studio catalog beyond the connections above.
- Migration of domains created by the first-generation module.

## Dependencies *(include if external dependencies exist)*

- Brockhoff lakehouse module (`kbrockhoff/lakehouse/aws`), deployed after the integration identities
  and before the domain; its tenant capability for opt-in project data lake resources.
- Optional existing data warehouse and its credential secret.
- Central identity source with existing groups.
- Existing private network and subnets tagged with network classification tags.
- Shared naming and tagging context module (`terraform-external-context`).
- CI/CD role module (`terraform-aws-cicdrole`) to which deployer policies attach.
- Cloud provider pricing API for cost estimates.

## Notes

- Reference implementations: `/Users/kbrockhoff/git/aws-ia/terraform-aws-sagemaker-unified-studio`
  (structural model: domain, administrative project, model governance project, project and
  membership submodules), `/Users/kbrockhoff/git/kbrockhoff/terraform-aws-sagemaker-universal-studio-v1`
  (profiles, workspace limits, Git connection, AI assistant settings) and
  `/Users/kbrockhoff/git/kbrockhoff/terraform-aws-lakehouse` (outputs `catalog_name`,
  `data_access_role_arn`, `platform_contract`, `tenants`, `identity_center_application_arn`; input
  `studio_config.integration_principal_arns`; standalone `modules/tenant`).
- User terms mapped to spec terms: "Athena workgroup" = query workgroup; "Redshift cluster" =
  provisioned data warehouse; "Redshift Serverless" = serverless data warehouse.
- Deployment order: integration identities → lakehouse (including tenant grants to the external
  data-access identities) → root module → project(s). No step re-applies an earlier one.
