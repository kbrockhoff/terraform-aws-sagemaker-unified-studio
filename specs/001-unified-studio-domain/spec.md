# Infrastructure Specification: Unified Data and AI Studio Domain Module

**Spec ID**: `001-unified-studio-domain`
**Created**: 2026-12-16
**Status**: Draft
**Input**: User description: "terraform module with standard Brockhoff Cloud terraform module qualities which
provisions the similar resources to these two terraform modules:
/Users/kbrockhoff/git/kbrockhoff/terraform-aws-sagemaker-universal-studio-v1
/Users/kbrockhoff/git/aws-ia/terraform-aws-sagemaker-unified-studio"
Follow-up: "another requirement is integration with /Users/kbrockhoff/git/kbrockhoff/terraform-aws-lakehouse
where the lakehouse module is provisioned first"

## Executive Summary *(mandatory)*

This specification defines a reusable infrastructure module that provisions a unified data, analytics
and AI studio domain: the governed workspace where data teams discover data, run SQL analytics, build
machine learning models and develop generative AI applications. The module delivers in one deployment
what the cloud console "quick setup" delivers by hand: the domain, the service identities it runs
under, the enabled workspace blueprints, a curated set of project profiles, encrypted shared storage,
and single sign-on access for existing user groups. A companion project submodule lets data teams
create isolated projects in the domain from those profiles.

The domain is built on top of the governed lakehouse platform (provisioned first by the Brockhoff
lakehouse module): studio users query lakehouse tables through the lakehouse's shared table catalog,
and all data access stays governed by the lakehouse's tag-based permissions.

It combines the capabilities of two existing reference modules: a first-generation internal module
that relied on external scripts and a vendor-published module with many loosely coupled submodules.
The new module meets the Brockhoff Cloud module standards: standard naming and tagging context,
environment-type driven defaults, customer-managed encryption, optional alarms, monthly cost
estimation, least-privilege deployment permissions and plan-only automated tests.

## Problem Statement *(mandatory)*

### Current State

- The first-generation internal module creates the domain, blueprint configurations and project
  profiles by calling external command-line scripts. Those resources are invisible to infrastructure
  state, so drift goes undetected, updates are unreliable, and destroy leaves resources behind.
- The vendor-published module manages everything as declarative resources, but spreads one
  deployment across eight submodules and two large examples. It does not follow Brockhoff Cloud
  conventions (naming/tagging context, environment types, cost estimation, deployer permissions)
  and leaves storage encryption on provider-managed keys.
- The governed lakehouse platform already holds the organization's tables and access policies, but
  data teams have no governed workspace on top of it; neither reference module knows about it.
- Teams that want a working studio domain today either click through the console (unrepeatable,
  unreviewed) or assemble many modules themselves.

### Desired State

- A single module call creates a fully usable studio domain, fully managed through declarative
  infrastructure state with no external scripts, that plans, applies, updates and destroys cleanly.
- Secure defaults: customer-managed encryption, private network placement, least-privilege service
  identities and group-based single sign-on access.
- Defaults that scale with the Brockhoff Cloud environment type, from short-lived development
  domains to production domains with monitoring enabled.
- The domain plugs into the existing lakehouse platform: it reads lakehouse tables through the
  lakehouse catalog, leaves the lakehouse as the single authority for data permissions, and hands the
  lakehouse the identities it must trust.
- A separate project submodule creates projects and memberships against an existing domain, so
  platform teams own the domain and data teams own their projects.

### Business Impact

- **Benefits**: New domains in under an hour instead of a manual multi-day setup; identical,
  reviewable configuration across development, test and production; clear cost and ownership
  attribution through standard tags; safe self-service project creation for data teams.
- **Risks if not implemented**: Continued configuration drift and orphaned resources from the
  script-based module; inconsistent security posture between hand-built domains; no cost visibility
  for analytics and AI workspaces.

## Infrastructure Requirements *(mandatory)*

### Functional Requirements

**Domain and identity**

- **FR-001**: Module MUST create one current-generation studio domain with a configurable name and
  description, defaulting the name from the standard name prefix.
- **FR-002**: Module MUST enable single sign-on through the organization's existing central identity
  source and grant domain access to a configurable list of identity groups and, optionally,
  individual users. Access MUST be explicitly assigned (no automatic access for every identity).
- **FR-003**: Module MUST create the domain's execution and service identities, each scoped to its
  function and trusted only by the studio service within the deploying account. Consumers MAY supply
  existing identities instead, in which case none are created.
- **FR-004**: Module MUST create the blueprint provisioning and access-management identities needed to
  enable blueprints, or accept existing ones from the consumer.

**Workspace capabilities**

- **FR-005**: Module MUST enable the workspace blueprints required by the selected project profiles,
  configured with the consumer's private network, subnets, regions and shared storage location.
- **FR-006**: Module MUST create project profiles that bundle enabled blueprints into ready-to-use
  project templates. The module supports the four quick-setup profiles: SQL analytics, AI/ML model
  development, generative AI app development, and governance/risk/compliance. SQL analytics, AI/ML
  and governance/risk/compliance are enabled by default; generative AI app development is disabled
  by default. Each profile MUST be individually enableable.
- **FR-007**: Module MUST grant the right to create projects from each enabled profile to the
  configured identity groups.
- **FR-008**: Module MUST provision encrypted shared object storage for project and tooling artifacts,
  or accept an existing storage location from the consumer.
- **FR-009**: Module MUST apply workspace compute limits — idle shutdown timeout and maximum attached
  storage size per user workspace — with defaults set by environment type.
- **FR-010**: Module MUST manage generative AI capabilities behind a single feature flag that is off
  by default: access to a configurable list of foundation models, inference profiles for those models
  scoped to the domain, and the built-in AI coding assistant settings (free tier by default; a paid
  subscription when the consumer supplies one). Enabling the generative AI app development profile
  (FR-006) requires this flag.
- **FR-011**: Module MUST optionally create a source code repository connection for projects to a
  consumer-specified external Git provider; when not requested, no connection is created.

**Project submodule**

- **FR-012**: A project submodule MUST create a project in an existing domain from a named project
  profile, taking domain and profile identifiers as inputs.
- **FR-013**: The project submodule MUST assign owner and contributor membership to identity groups
  and, optionally, individual users or roles.
- **FR-014**: Projects MUST be isolated from each other: each runs under its own scoped permissions and
  sees no other project's data unless access is granted through the domain's governed sharing flow.

**Brockhoff Cloud module standards**

- **FR-015**: Module MUST accept the standard naming prefix and tags from the shared context module and
  apply them, plus module name, version and environment type, to every taggable resource. Data storage
  resources MUST additionally receive data tags.
- **FR-016**: Module MUST derive default settings from the environment type (None, Ephemeral,
  Development, Testing, UAT, Production, MissionCritical) and allow explicit overrides through grouped
  configuration objects.
- **FR-017**: Module MUST encrypt the domain metadata and shared storage with a customer-managed key,
  either created by the module or supplied by the consumer.
- **FR-018**: Module MUST optionally create alarms for security- and availability-relevant domain
  events, delivered to a created or supplied notification topic; alarms are off by default below UAT.
- **FR-019**: Module MUST publish an estimated monthly cost for the resources it creates.
- **FR-020**: A deployer submodule MUST produce least-privilege permission policies sufficient for a
  CI/CD pipeline to plan, apply and destroy this module and the project submodule.
- **FR-021**: Module MUST place workspace resources into subnets selected by network classification
  tags when explicit subnet identifiers are not supplied.
- **FR-022**: Turning the module's disable switch on MUST result in zero resources created.
- **FR-023**: Module MUST expose outputs needed for composition: domain identifier and portal URL,
  project profile identifiers, identity ARNs, storage location, key identifier and cost estimate.

**Lakehouse platform integration**

- **FR-024**: Module MUST integrate with a governed lakehouse platform that is deployed before it,
  taking the lakehouse's published outputs (shared table catalog name, data-access identity, platform
  contract and tag vocabulary) as inputs rather than looking resources up by naming convention.
- **FR-025**: Studio projects MUST be able to discover and query lakehouse tables through the
  lakehouse's shared table catalog, limited to what lakehouse permissions grant each project.
- **FR-026**: Module MUST NOT create, change or remove account-wide catalog settings, data-lake
  administrators or data permissions owned by the lakehouse. The lakehouse remains the single
  authority for data access; the studio's data-lake blueprint is configured to use the existing
  catalog permission model, not to take it over.
- **FR-027**: The integration-identities submodule (FR-030) MUST output the identities the lakehouse
  must trust as data-lake administrators (blueprint provisioning, domain access-management and, where required, domain
  execution identities) in the exact form the lakehouse's studio support input accepts.
- **FR-028**: The project submodule MUST output each project's data-access identity so the lakehouse
  can grant it tenant reader or writer access; projects receive no lakehouse data access any other way.
- **FR-029**: Module MUST use the same central identity source instance as the lakehouse's identity
  integration, so that permissions granted to identity groups in the lakehouse apply to the same
  people in the studio. A mismatch MUST fail at plan time.
- **FR-030**: An integration-identities submodule MUST create the studio's lakehouse integration
  identities (blueprint provisioning, domain access-management and, where required, domain execution)
  before the lakehouse is applied, with names derived from the standard name prefix rather than the
  domain identifier. The deployment order is: integration identities, then lakehouse (trusting those
  identities), then domain. The domain MUST use these identities when supplied, and no step requires
  re-applying an earlier one.
- **FR-031**: Lakehouse integration MUST be optional (enabled by supplying the lakehouse outputs), so
  the module still deploys a standalone domain when no lakehouse exists.

### Non-Functional Requirements

#### Performance

- A first-time apply of the domain with default profiles completes within 30 minutes.
- A project created through the project submodule is ready for use within 15 minutes.
- Plan of an unchanged deployment completes within 2 minutes.

#### Availability

- The domain relies on the provider's managed regional service; the module adds no single points of
  failure of its own.
- Recovery is by redeployment from code: a destroyed domain can be recreated with identical
  configuration within 1 hour (RTO). Project data in shared storage follows the environment-type RPO
  (Development 24h, UAT 12h, Production 1h, MissionCritical 5m) through the storage's versioning and
  retention settings.

#### Security

- All data at rest (domain metadata, shared storage) is encrypted with a customer-managed key.
- All service communication uses TLS 1.2 or higher; shared storage rejects unencrypted transport.
- Shared storage blocks all public access.
- Workspace compute runs in private subnets with no direct inbound internet access.
- Every service identity has only the permissions its function needs and trusts only the studio
  service in the deploying account (confused-deputy protection).
- User access comes only from the central identity source; the module creates no long-lived user
  credentials.

#### Scalability

- One domain supports at least 50 projects and 500 users without module changes.
- Adding a project, profile or identity group is an additive change that does not replace the domain.

## Service Level Objectives (SLOs) *(mandatory)*

- **Deployment success**: 100% of plan-only automated test runs succeed on the default and complete
  examples on every pull request.
- **Idempotence**: Re-applying an unchanged configuration produces 0 planned changes.
- **Clean teardown**: Destroying a deployment removes 100% of module-created resources, with no
  orphans left for manual cleanup (verified on an ephemeral deployment before each major release).
- **Provisioning time**: Domain ready within 30 minutes of apply start; project ready within
  15 minutes.
- **Recovery**: Domain recreated from code within 1 hour of loss.

## Cost Constraints *(mandatory)*

### Budget

- The module's own fixed cost (keys, idle storage, alarms, notification topic) MUST stay under
  $10/month per domain when no workloads run.
- Workload costs (query engines, notebooks, model inference, training) are usage-based, driven by
  projects, and excluded from the module's budget; the cost estimate output reports fixed costs only.

### Cost Optimization

- Workspace compute shuts down after idle timeout (default 60 minutes; shorter for Ephemeral and
  Development).
- Shared storage moves aged non-current versions to lower-cost tiers and expires them per environment
  type.
- Monitoring, alarms and optional connections are off by default in development environment types.
- Short key deletion windows in Ephemeral/Development so test domains can be torn down promptly.

## Success Criteria *(mandatory)*

### Code Validation

- [ ] Formatting, validation and lint checks pass with zero errors on the module and all submodules.
- [ ] Generated reference documentation is current for the module and every submodule.
- [ ] Plan-only tests pass for the default example (required inputs only) and the complete example
      (all features, including one project).
- [ ] Every taggable resource carries the standard tags plus module name, version and environment type.
- [ ] Turning the module's disable switch on plans zero resources.
- [ ] With defaults, plans include the SQL analytics, AI/ML and governance profiles and no generative AI
      resources; with the generative AI flag on, plans add the generative AI profile, model access and
      assistant settings.
- [ ] Invalid inputs (bad environment type, malformed identifiers, conflicting options) fail at plan
      time with a clear message.

### Security Validation

- [ ] Static security scanning reports no HIGH or CRITICAL findings.
- [ ] Every data store is encrypted with the customer-managed key.
- [ ] Shared storage blocks public access and denies unencrypted transport.
- [ ] The module plans no changes to account-wide catalog settings, data-lake administrators or data
      permissions when the lakehouse is integrated.
- [ ] Every service identity trust policy restricts the caller to the studio service and the deploying
      account.
- [ ] The deployer submodule's policies grant no wildcard actions on unrelated services.

### Performance Validation

- [ ] An ephemeral deployment of the complete example reaches a usable domain within 30 minutes and a
      usable project within a further 15 minutes.
- [ ] Re-applying the ephemeral deployment shows 0 changes.

### Operational Validation

- [ ] Destroying the ephemeral deployment leaves no module-created resources behind.
- [ ] An identity group listed in the inputs can sign in to the domain portal and create a project
      from an enabled profile.
- [ ] With the lakehouse integrated, a project member can query a lakehouse table their tenant grant
      allows and is denied a table it does not, with denials coming from lakehouse permissions.
- [ ] A first-time deployment in order (integration identities, lakehouse, domain) succeeds with one
      apply per step and no re-apply of an earlier step.
- [ ] Re-applying the lakehouse after the studio is integrated plans 0 changes to the studio, and
      re-applying the studio plans 0 changes to lakehouse-owned settings.
- [ ] With alarms enabled, a test alarm notification reaches the configured topic.
- [ ] The cost estimate output is produced and lists each billable resource type.

## Assumptions *(include if making assumptions)*

- Target cloud is AWS, any region where the studio service is available; deployment is single-region.
- An organization- or account-level central identity source already exists and contains the groups
  to be granted access.
- A private network with at least two private subnets in different availability zones already exists
  and is supplied by ID or found through network classification tags.
- The module is reusable across all Brockhoff Cloud environment types; consumers pick the type.
- The domain and its projects live in a single account; associating other accounts with the domain is
  out of scope for this release.
- The lakehouse platform is deployed in the same account and region as the domain, by the deployment
  that owns its account-wide settings, with its identity integration pointed at the same central
  identity source.
- Lakehouse tenants, zones and tag-based grants are managed only in the lakehouse; studio projects map
  to lakehouse tenant readers/writers by their data-access identities.
- Group-based access is the norm; individual user grants are supported but discouraged in production.
- Foundation model availability varies by region; consumers choose models available in their region,
  and the module rejects an empty model list when generative AI is enabled.
- Default workspace limits follow the first-generation module: 60-minute idle timeout, 100 GB maximum
  workspace storage.

## Out of Scope *(include if explicitly excluding items)*

- Creating the private network, subnets or network endpoints (consumed, not created).
- Creating or configuring the central identity source, its users or its groups.
- Multi-account domain association and cross-account blueprint enablement.
- Creating or changing lakehouse tables, tenants, tags or permissions (owned by the lakehouse module).
- Data source connections other than the lakehouse (data warehouses, external databases) and data
  asset publishing to the studio catalog.
- A domain management portal admin project and domain unit hierarchy beyond the root unit.
- Model governance projects (vendor module optional feature).
- Migration of domains created by the first-generation module.

## Dependencies *(include if external dependencies exist)*

- Central identity source (single sign-on) with existing groups.
- Existing private network and subnets tagged with network classification tags.
- Governed lakehouse platform (`terraform-aws-lakehouse`), deployed first; its outputs feed this
  module, and its studio support input receives this module's integration identities.
- Shared naming and tagging context module (`terraform-external-context`).
- CI/CD role module (`terraform-aws-cicdrole`) to which deployer policies attach.
- Cloud provider pricing API for the cost estimate.

## Notes

- Reference implementations:
  `/Users/kbrockhoff/git/kbrockhoff/terraform-aws-sagemaker-universal-studio-v1` (profiles, workspace
  limits, Git connection, AI assistant settings; script-based) and
  `/Users/kbrockhoff/git/aws-ia/terraform-aws-sagemaker-unified-studio` (declarative resources,
  bring-your-own identities, blueprint/profile/project/membership submodules).
- Lakehouse reference: `/Users/kbrockhoff/git/kbrockhoff/terraform-aws-lakehouse` (outputs
  `catalog_name`, `data_access_role_arn`, `platform_contract`, `lf_tag_vocabulary`,
  `identity_center_application_arn`; input `studio_config.integration_principal_arns`, whose
  data-lake admin list is authoritative).
- Submodules: `modules/project` (projects), `modules/integration-roles` (lakehouse integration
  identities, applied before the lakehouse), `modules/deployer`, `modules/cost-estimation`.
- Per the project principles, the root module owns the domain and baseline; projects are created
  only through the project submodule.
- Planning input: all resources should be managed declaratively in infrastructure state; external
  command-line scripts from the first-generation module are not to be carried forward.
