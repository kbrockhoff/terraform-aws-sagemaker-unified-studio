# ----
# Project profiles: All capabilities, SQL analytics, Generative AI (FR-009)
# ----

locals {
  profile_descriptions = {
    "All capabilities" = "Analytics, machine learning and, when enabled, generative AI tools. Data comes from the connected lakehouse and Redshift."
    "SQL analytics"    = "SQL analytics on the connected lakehouse query workgroups and Redshift warehouse."
    "Generative AI"    = "Generative AI application development with Amazon Bedrock."
  }

  # Tooling settings driven by environment type (FR-011); empty values are omitted
  tooling_parameter_overrides = [
    for o in [
      { name = "idleTimeoutInMinutes", value = tostring(local.effective_config.idle_timeout_minutes) },
      { name = "maxEbsVolumeSize", value = tostring(local.effective_config.max_ebs_volume_size_gb) },
      { name = "enableNetworkIsolation", value = tostring(local.effective_config.network_isolation) },
      { name = "logGroupRetention", value = tostring(local.effective_config.log_retention_days) },
      { name = "gitConnectionArn", value = local.git_connection_arn },
    ] : { name = o.name, value = o.value, is_editable = false } if o.value != ""
  ]

  # Environment configurations per profile. Order matters: the awscc provider correlates computed
  # values by position, and DataZone returns Tooling first, then ON_CREATE, then ON_DEMAND
  # (alphabetical within each group). Sending another order causes perpetual drift (aws-ia finding).
  profile_environment_configurations = {
    for profile, blueprints in local.enabled_profiles : profile => [
      for bp in concat(
        ["Tooling"],
        sort([for b in blueprints : b if b != "Tooling" && local.blueprint_specs[b].deployment_mode == "ON_CREATE"]),
        sort([for b in blueprints : b if b != "Tooling" && local.blueprint_specs[b].deployment_mode == "ON_DEMAND"]),
        ) : {
        name                     = bp
        description              = "${bp} capability"
        environment_blueprint_id = data.aws_datazone_environment_blueprint.this[bp].id
        deployment_mode          = local.blueprint_specs[bp].deployment_mode
        deployment_order         = bp == "Tooling" ? 0 : (local.blueprint_specs[bp].deployment_mode == "ON_CREATE" ? 1 : null)
        aws_account = {
          aws_account_id = local.account_id
        }
        aws_region = {
          region_name = local.region
        }
        # DataZone normalizes an empty override list to null; sending [] would drift on every apply
        configuration_parameters = {
          parameter_overrides = bp == "Tooling" && length(local.tooling_parameter_overrides) > 0 ? local.tooling_parameter_overrides : null
        }
      }
    ]
  }

  project_profile_ids = { for name, p in awscc_datazone_project_profile.this : name => p.project_profile_id }
}

resource "awscc_datazone_project_profile" "this" {
  for_each = local.enabled_profiles

  name                   = each.key
  description            = local.profile_descriptions[each.key]
  status                 = "ENABLED"
  domain_identifier      = local.domain_id
  domain_unit_identifier = local.root_domain_unit_id

  environment_configurations = local.profile_environment_configurations[each.key]

  depends_on = [
    aws_datazone_environment_blueprint_configuration.this,
    awscc_datazone_policy_grant.blueprint,
  ]
}

# Project creators may create projects from every enabled profile
resource "awscc_datazone_policy_grant" "create_from_profile" {
  for_each = var.enabled && length(local.enabled_profiles) > 0 ? toset(var.identity_config.project_creator_group_ids) : toset([])

  domain_identifier = local.domain_id
  entity_type       = "DOMAIN_UNIT"
  entity_identifier = local.root_domain_unit_id
  policy_type       = "CREATE_PROJECT_FROM_PROJECT_PROFILE"

  detail = {
    create_project_from_project_profile = {
      include_child_domain_units = true
      project_profiles           = values(local.project_profile_ids)
    }
  }

  principal = {
    group = {
      group_identifier = each.value
    }
  }

  depends_on = [awscc_datazone_group_profile.this]
}
