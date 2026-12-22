# ----
# Project membership (FR-020)
# ----

resource "awscc_datazone_project_membership" "this" {
  for_each = var.enabled ? local.memberships : {}

  domain_identifier  = local.ctx.domain_id
  project_identifier = local.project_id
  designation        = each.value.designation

  member = each.value.group != null ? {
    group_identifier = each.value.group
    } : {
    user_identifier = each.value.user
  }
}
