# ----
# Domain-level projects: admin (domain management portal) and model governance (FR-006, FR-007)
# ----

locals {
  admin_project_enabled    = var.enabled && var.domain_projects_config.admin_project_enabled
  model_governance_enabled = var.enabled && var.domain_projects_config.model_governance_enabled
}

# Admin project: enables the domain management portal (FR-006). Created by the deploying principal,
# which owns the root domain unit, after Tooling is enabled in this region.
resource "awscc_datazone_project" "admin" {
  count = local.admin_project_enabled ? 1 : 0

  domain_identifier = local.domain_id
  domain_unit_id    = local.root_domain_unit_id
  name              = "${local.name_prefix}-admin"
  description       = "Domain management portal"
  project_category  = "ADMIN"

  lifecycle {
    precondition {
      condition     = contains(local.enabled_blueprints, "Tooling")
      error_message = "The admin project requires the Tooling blueprint to be enabled for this domain and region."
    }
  }

  depends_on = [
    aws_datazone_environment_blueprint_configuration.this,
    awscc_datazone_policy_grant.blueprint,
    awscc_datazone_policy_grant.create_project,
  ]
}

# Hidden profile and project used to govern access to generative AI models (FR-007)
resource "awscc_datazone_project_profile" "model_governance" {
  count = local.model_governance_enabled ? 1 : 0

  name                   = "Generative AI model governance"
  description            = "Govern generative AI models powered by Amazon Bedrock"
  status                 = "ENABLED"
  domain_identifier      = local.domain_id
  domain_unit_identifier = local.root_domain_unit_id
}

resource "awscc_datazone_project" "model_governance" {
  count = local.model_governance_enabled ? 1 : 0

  domain_identifier  = local.domain_id
  domain_unit_id     = local.root_domain_unit_id
  name               = "${local.name_prefix}-model-governance"
  description        = "Governs access to generative AI models"
  project_profile_id = awscc_datazone_project_profile.model_governance[0].project_profile_id
}
