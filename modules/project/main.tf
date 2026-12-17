# ----
# Project (FR-019)
# ----

resource "awscc_datazone_project" "this" {
  count = var.enabled ? 1 : 0

  domain_identifier  = local.ctx.domain_id
  domain_unit_id     = local.ctx.root_domain_unit_id
  name               = var.project_name
  description        = var.description != "" ? var.description : null
  project_profile_id = local.ctx.project_profile_ids[var.profile]
  resource_tags      = local.awscc_tags
}
