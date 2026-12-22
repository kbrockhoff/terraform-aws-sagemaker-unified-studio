<!--
Sync Impact Report
==================
Version change: (unversioned template) → 1.0.0
Bump rationale: MAJOR initial ratification — all placeholder tokens replaced with project principles.

Modified principles (template slot → new title):
- ARCHITECTURE_PRINCIPLE_1 → Design for Simplicity
- ARCHITECTURE_PRINCIPLE_2 → Secure Data by Default
- ARCHITECTURE_PRINCIPLE_3 → Centralize Identity and Isolate Workspaces
- CODE_PRINCIPLE_1 → Compose Focused Modules
- CODE_PRINCIPLE_2 → Define Clear, Validated Contracts
- CODE_PRINCIPLE_3 → Validate Before Merge
- APPROACH_1 → Environment-Type Driven Defaults
- APPROACH_2 → Incremental Delivery from the MVP

Added sections:
- Architecture: Establish Resource Identity and Accountability
- Code: Grant Least Privilege to Pipelines
- Code: Constrain Dependencies for Reproducibility

Removed sections: none

Templates requiring updates:
- ✅ .specify/templates/plan-template.md — Principles Check reads this file generically; no change needed
- ✅ .specify/templates/spec-template.md — no mandatory sections added or removed; no change needed
- ✅ .specify/templates/tasks-template.md — task categories (security, testing, docs) already cover
     principle-driven work; no change needed
- ✅ .claude/commands/iac.plan.md, iac.specify.md, iac.tasks.md, iac.implement.md, iac.analyze.md,
     iac.checklist.md, iac.clarify.md, iac.enrichplan.md — reference principles generically; no change needed
- ✅ .claude/commands/iac.converge.md — now reads `.specify/memory/principles.md` (was `constitution.md`);
     same fix should be made in the upstream template
- ✅ AGENTS.md — named below as the operational guidance file; already consistent

Deferred TODOs: none
-->
# SageMaker Unified Studio Terraform Module Principles

## Cloud Architecture Principles

### Design for Simplicity

This module gives teams a working SageMaker Unified Studio domain with the least infrastructure needed
to start analytics and ML work. Every extra resource, toggle or integration is something consumers must
understand, pay for and keep secure, so the module MUST provide only what a domain and its projects
need to function, and MUST NOT bundle networking, identity stores or data platforms it can consume
instead.

- **Baseline**: Domain, its required roles, enabled blueprints and default project profiles, deployed
  into existing networks and an existing identity source. Optional capabilities are off by default.
- **Enhanced**: Additional capabilities (monitoring, extra blueprints, customer-managed keys per
  project) are enabled by explicit feature flags or by higher environment types, never by default
  in development.

### Secure Data by Default

The domain brokers access to an organization's data and compute, so a misconfiguration exposes more
than the domain itself. Secure settings MUST be the default path; weakening a control MUST require an
explicit, visible input.

- **Baseline**: Data at rest is encrypted with keys the consumer controls, traffic stays on private
  networks where the service allows, and every role holds only the permissions its function needs.
- **Enhanced**: Production-class environment types add stricter key handling (longer deletion
  windows, separated keys per data domain), alarms on security-relevant events, and audit trails
  retained for investigation.

### Centralize Identity and Isolate Workspaces

People reach the domain through the organization's single sign-on identity source, not through
identities created by this module. Projects are the unit of isolation: what one project can see or
change MUST NOT leak into another unless access is explicitly granted.

- **Baseline**: Users and groups come from the existing central identity source; the module maps them
  to domain and project roles by reference. Each project runs under its own scoped permissions.
- **Enhanced**: Group-based membership only (no individual user grants), owner and contributor
  roles separated, and cross-project data sharing granted through the domain's governed
  publish/subscribe flow rather than direct permissions.

### Establish Resource Identity and Accountability

Data platforms accumulate cost and ownership questions quickly. Every resource MUST be traceable to
its owning team, environment and module version so that spend, incidents and cleanup have a clear
owner.

- **Baseline**: Consistent names and common tags (from `terraform-external-context`) on every
  taggable resource, including module name, version and environment type; a monthly cost estimate
  is published as an output.
- **Enhanced**: Data-bearing resources carry additional data classification tags, and cost
  estimates are reviewed before environment-type promotions.

## IaC Code Principles

### Compose Focused Modules

Domain-level infrastructure changes rarely and is owned by a platform team; projects change often and
are owned by data teams. The root module MUST own the domain and its baseline only, and projects MUST
be created through a separate submodule (`modules/project`) that takes domain identifiers as inputs.
Supporting concerns stay in their own submodules: `modules/deployer` for pipeline permissions and
`modules/cost-estimation` for pricing. Prefer resources from the official `hashicorp/aws` provider and
established registry modules over bespoke API calls or local-exec scripts.

### Define Clear, Validated Contracts

Consumers MUST be able to use the module from its inputs and outputs alone. Inputs MUST have types,
descriptions and validation that fails at plan time; related settings are grouped into config objects
with environment-type driven defaults. External references (identity source, VPC, subnets, KMS keys)
are accepted as IDs or resolved through documented lookups such as `NetworkTags`, never through naming
assumptions. Outputs expose only what composition needs: domain ID, portal URL, project IDs and role
ARNs.

### Validate Before Merge

Every change MUST pass automated checks before it reaches `main`: `terraform fmt`, `terraform validate`,
`tflint`, regenerated `terraform-docs`, and plan-only Terratest runs against `examples/defaults` and
`examples/complete`. Tests assert the module contract (resources planned, feature flags honored,
invalid inputs rejected), not service behavior. Changes land through pull requests so these gates run
in CI.

### Grant Least Privilege to Pipelines

The permissions needed to deploy this module are part of its contract. Whenever a resource is added
or changed, `modules/deployer` MUST be updated in the same change so CI/CD roles can plan, apply and
destroy with no broader access. IAM policies are written with `aws_iam_policy_document`, scoped to
resources by name prefix or ARN wherever the service supports it.

### Constrain Dependencies for Reproducibility

This is a reusable module, so it MUST declare minimum Terraform and provider versions in
`versions.tf` and avoid upper bounds that block consumers without cause. Examples and consumers pin
exact module versions and commit `.terraform.lock.hcl`. Releases follow semantic versioning through
release-please; breaking input or output changes require a major version.

## Implementation Approaches

### Environment-Type Driven Defaults

The `environment_type` input is the single decision point for how much control and cost a deployment
carries; consumers SHOULD NOT have to tune individual settings to get an appropriate posture.

- **Ephemeral / Development / Testing**: Baseline only. Short key deletion windows, monitoring off,
  minimal blueprints. Optimize for fast create and destroy.
- **UAT**: Production-like security and tagging, with cost optimizations kept where they do not
  change behavior under test.
- **Production / MissionCritical**: Enhanced controls on. Monitoring and alarms enabled, longer key
  deletion windows, group-only membership.
- **None**: No defaults applied; every config object MUST be supplied explicitly.

### Incremental Delivery from the MVP

Deliver a usable domain first, then add capability in small, releasable steps. The MVP is the root
module (domain plus baseline) and the project submodule, proven by plan-only tests and an example that
creates one project. Later capabilities (additional blueprints, data source connections, monitoring)
arrive behind feature flags that default off, each with its own example or test case, so existing
consumers are never forced into new resources by an upgrade.

## Governance

**Authority and Precedence**: These principles govern all specifications, plans and code in this
repository. When guidance conflicts, these principles win over individual preference and tactical
convenience.

**Compliance and Accountability**: Every `/iac.plan` MUST include a Principles Check showing how the
design meets each principle. Pull request reviews and CI gates verify ongoing compliance.

**Justification for Complexity**: Anything beyond the Baseline pattern for the target environment type
requires a documented reason in the plan's complexity tracking section.

**Deviation and Exception Process**: Deviations require explicit acknowledgment in the plan or pull
request, a rationale, and maintainer approval. Recurring exceptions trigger a review of whether a
principle needs amendment.

**Amendment and Evolution**: Amendments are made with `/iac.principles` and follow semantic
versioning: MAJOR for removing or redefining a principle, MINOR for adding a principle or materially
expanding guidance, PATCH for clarifications. Each amendment updates the Sync Impact Report and the
Last Amended date.

**Relationship to Operational Guidance**: These principles set WHAT and WHY. Day-to-day HOW (module
layout, style, testing patterns, deployer conventions) lives in `AGENTS.md` and may change more often.

**Version**: 1.0.0 | **Ratified**: 2026-12-16 | **Last Amended**: 2026-12-16
