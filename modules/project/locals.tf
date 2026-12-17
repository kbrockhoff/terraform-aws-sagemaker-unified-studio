locals {
  # project_context is null when the root module is disabled; a placeholder keeps expressions valid
  ctx = var.project_context != null ? var.project_context : {
    name_prefix         = "disabled"
    environment_type    = "None"
    account_id          = ""
    region              = ""
    domain_id           = ""
    root_domain_unit_id = ""
    project_profile_ids = {}
    vpc_id              = ""
    subnet_ids          = []
    subnet_cidrs        = []
    kms_key_arn         = ""
    lakehouse           = null
    redshift            = null
    defaults = {
      redshift_base_rpu                = 8
      redshift_snapshot_retention_days = 0
      force_destroy                    = true
    }
  }

  name_prefix  = local.ctx.name_prefix
  project_slug = "${local.name_prefix}-${var.project_name}"

  common_tags = merge(var.tags, {
    ModuleName    = "kbrockhoff/sagemaker-unified-studio/aws//modules/project"
    ModuleEnvType = local.ctx.environment_type
    Project       = var.project_name
  })
  common_data_tags = merge(local.common_tags, var.data_tags)

  project_id = try(awscc_datazone_project.this[0].project_id, "")

  # Lakehouse access: external pair, or the project-owned tenant (FR-021, FR-021a)
  data_lake_enabled     = var.enabled && var.data_lake_config.create
  external_data_access  = var.enabled && var.data_access_config.role_arn != ""
  data_access_role_arn  = local.data_lake_enabled ? aws_iam_role.data_access[0].arn : (local.external_data_access ? var.data_access_config.role_arn : "")
  athena_workgroup_name = local.data_lake_enabled ? local.tenant_workgroup_name : (local.external_data_access ? var.data_access_config.athena_workgroup_name : "")

  # Redshift: project-owned serverless first, then the shared external warehouse (FR-022, FR-023)
  redshift_serverless_enabled = var.enabled && var.redshift_config.create_serverless
  shared_redshift             = var.enabled && var.redshift_config.connect_shared && !local.redshift_serverless_enabled ? local.ctx.redshift : null
  redshift_base_capacity      = coalesce(var.redshift_config.base_capacity, local.ctx.defaults.redshift_base_rpu)
  redshift_subnet_ids         = length(var.redshift_config.subnet_ids) > 0 ? var.redshift_config.subnet_ids : local.ctx.subnet_ids

  memberships = merge(
    { for g in var.owners.group_ids : "owner-group-${g}" => { designation = "PROJECT_OWNER", group = g, user = null } },
    { for u in var.owners.user_ids : "owner-user-${u}" => { designation = "PROJECT_OWNER", group = null, user = u } },
    { for g in var.contributors.group_ids : "contributor-group-${g}" => { designation = "PROJECT_CONTRIBUTOR", group = g, user = null } },
    { for u in var.contributors.user_ids : "contributor-user-${u}" => { designation = "PROJECT_CONTRIBUTOR", group = null, user = u } },
  )
}
