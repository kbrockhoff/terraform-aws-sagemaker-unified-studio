locals {
  # Environment type configuration maps
  # Baseline (Ephemeral/Development/Testing) favors fast, cheap teardown; Enhanced (UAT and above)
  # adds isolation, retention and alarms.
  environment_defaults = {
    None = {
      rpo_hours                        = null
      rto_hours                        = null
      monitoring_enabled               = var.monitoring_config.enabled
      alarms_enabled                   = var.alarms_config.enabled
      kms_key_deletion_window_days     = var.encryption_config.kms_key_deletion_window_days
      idle_timeout_minutes             = var.workspace_config.idle_timeout_minutes
      max_ebs_volume_size_gb           = var.workspace_config.max_ebs_volume_size_gb
      network_isolation                = var.workspace_config.network_isolation
      log_retention_days               = var.workspace_config.log_retention_days
      noncurrent_version_days          = var.workspace_config.noncurrent_version_days
      force_destroy                    = var.workspace_config.force_destroy
      redshift_base_rpu                = var.workspace_config.redshift_base_rpu
      redshift_snapshot_retention_days = var.workspace_config.redshift_snapshot_retention_days
    }
    Ephemeral = {
      rpo_hours                        = null
      rto_hours                        = 48
      monitoring_enabled               = false
      alarms_enabled                   = false
      kms_key_deletion_window_days     = 7  # Minimal window for ephemeral environments
      idle_timeout_minutes             = 60 # SageMaker minimum
      max_ebs_volume_size_gb           = 50
      network_isolation                = false
      log_retention_days               = 7
      noncurrent_version_days          = 7
      force_destroy                    = true
      redshift_base_rpu                = 8
      redshift_snapshot_retention_days = 0 # No recovery points for ephemeral data
    }
    Development = {
      rpo_hours                        = 24
      rto_hours                        = 48
      monitoring_enabled               = false
      alarms_enabled                   = false
      kms_key_deletion_window_days     = 7  # Short window for development
      idle_timeout_minutes             = 60 # SageMaker minimum
      max_ebs_volume_size_gb           = 50
      network_isolation                = false
      log_retention_days               = 14
      noncurrent_version_days          = 7
      force_destroy                    = true
      redshift_base_rpu                = 8
      redshift_snapshot_retention_days = 1
    }
    Testing = {
      rpo_hours                        = 24
      rto_hours                        = 48
      monitoring_enabled               = false
      alarms_enabled                   = false
      kms_key_deletion_window_days     = 14 # Medium window for testing
      idle_timeout_minutes             = 60 # SageMaker minimum
      max_ebs_volume_size_gb           = 50
      network_isolation                = false
      log_retention_days               = 14
      noncurrent_version_days          = 7
      force_destroy                    = false
      redshift_base_rpu                = 8
      redshift_snapshot_retention_days = 1
    }
    UAT = {
      rpo_hours                        = 12
      rto_hours                        = 24
      monitoring_enabled               = false
      alarms_enabled                   = false
      kms_key_deletion_window_days     = 14 # Medium window for UAT
      idle_timeout_minutes             = 60
      max_ebs_volume_size_gb           = 100
      network_isolation                = true
      log_retention_days               = 30
      noncurrent_version_days          = 30
      force_destroy                    = false
      redshift_base_rpu                = 16
      redshift_snapshot_retention_days = 7
    }
    Production = {
      rpo_hours                        = 1
      rto_hours                        = 4
      monitoring_enabled               = true
      alarms_enabled                   = true
      kms_key_deletion_window_days     = 30 # Maximum window for production
      idle_timeout_minutes             = 60
      max_ebs_volume_size_gb           = 100
      network_isolation                = true
      log_retention_days               = 90
      noncurrent_version_days          = 90
      force_destroy                    = false
      redshift_base_rpu                = 32
      redshift_snapshot_retention_days = 30
    }
    MissionCritical = {
      rpo_hours                        = 0.083 # 5 minutes
      rto_hours                        = 1
      monitoring_enabled               = true
      alarms_enabled                   = true
      kms_key_deletion_window_days     = 30 # Maximum window for mission critical
      idle_timeout_minutes             = 60
      max_ebs_volume_size_gb           = 100
      network_isolation                = true
      log_retention_days               = 365
      noncurrent_version_days          = 90
      force_destroy                    = false
      redshift_base_rpu                = 32
      redshift_snapshot_retention_days = 30
    }
  }

  # Environment defaults, with any non-null workspace_config value taking precedence
  effective_config = merge(
    local.environment_defaults[var.environment_type],
    { for k, v in var.workspace_config : k => v if v != null },
  )

  # AWS account, partition, and region info
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  dns_suffix = data.aws_partition.current.dns_suffix

  # Common tags for all resources including module metadata
  common_tags = merge(var.tags, {
    ModuleName    = "kbrockhoff/sagemaker-unified-studio/aws"
    ModuleVersion = local.module_version
    ModuleEnvType = var.environment_type
  })
  # Data tags take precedence over common tags
  common_data_tags = merge(local.common_tags, var.data_tags)

  name_prefix = var.name_prefix

  # Network: explicit subnets, or those found by network classification tag
  subnet_ids = length(var.network_config.subnet_ids) > 0 ? var.network_config.subnet_ids : (
    var.enabled ? sort(data.aws_subnets.selected[0].ids) : []
  )
  subnet_azs   = distinct([for s in data.aws_subnet.selected : s.availability_zone])
  subnet_cidrs = [for s in data.aws_subnet.selected : s.cidr_block]

  # KMS key logic - use provided key ID or create new one
  kms_key_id = var.enabled ? (
    var.encryption_config.create_kms_key ? aws_kms_key.main[0].arn : var.encryption_config.kms_key_id
  ) : ""

  # SNS topic logic - use provided topic ARN or create new one
  create_sns_topic = var.enabled && local.effective_config.alarms_enabled && var.alarms_config.create_sns_topic
  alarm_sns_topic_arn = var.enabled && local.effective_config.alarms_enabled ? (
    var.alarms_config.create_sns_topic ? aws_sns_topic.alarms[0].arn : var.alarms_config.sns_topic_arn
  ) : ""

  # ----
  # Blueprints and project profiles (FR-009 to FR-012)
  # ----

  # Blueprints that create project-owned data lake or warehouse resources are never enabled at the
  # domain level; projects get those only through modules/project opt-in flags (FR-010).
  forbidden_blueprints = ["DataLake", "LakehouseCatalog", "RedshiftServerless"]

  genai_blueprints = [
    "AmazonBedrockChatAgent", "AmazonBedrockEvaluation", "AmazonBedrockFlow", "AmazonBedrockFunction",
    "AmazonBedrockGuardrail", "AmazonBedrockKnowledgeBase", "AmazonBedrockPrompt",
  ]

  # deployment_mode and whether the blueprint takes VPC/subnet/S3 regional parameters
  blueprint_specs = merge(
    {
      Tooling       = { deployment_mode = "ON_CREATE", vpc = true }
      EmrServerless = { deployment_mode = "ON_DEMAND", vpc = true }
      EmrOnEc2      = { deployment_mode = "ON_DEMAND", vpc = true }
      MLExperiments = { deployment_mode = "ON_DEMAND", vpc = true }
      Workflows     = { deployment_mode = "ON_DEMAND", vpc = true }
      PartnerApps   = { deployment_mode = "ON_DEMAND", vpc = false }
    },
    { for b in local.genai_blueprints : b => { deployment_mode = "ON_DEMAND", vpc = false } },
  )

  genai_enabled = var.enabled && var.genai_config.enabled

  # Profile name => blueprints, for every profile the module can create
  profile_blueprints = {
    "All capabilities" = concat(
      ["Tooling", "EmrServerless", "EmrOnEc2", "MLExperiments", "Workflows"],
      local.genai_enabled ? concat(local.genai_blueprints, ["PartnerApps"]) : [],
    )
    "SQL analytics" = ["Tooling"]
    "Generative AI" = concat(["Tooling"], local.genai_blueprints)
  }

  profile_enabled = {
    "All capabilities" = var.profiles_config.all_capabilities
    "SQL analytics"    = var.profiles_config.sql_analytics
    "Generative AI"    = var.profiles_config.generative_ai
  }

  enabled_profiles = var.enabled ? {
    for name, blueprints in local.profile_blueprints : name => blueprints if local.profile_enabled[name]
  } : {}

  # Tooling is always enabled; others only when an enabled profile uses them
  enabled_blueprints = var.enabled ? toset(concat(["Tooling"], flatten(values(local.enabled_profiles)))) : toset([])
}

check "no_project_owned_data_blueprints" {
  assert {
    condition     = length(setintersection(local.enabled_blueprints, toset(local.forbidden_blueprints))) == 0
    error_message = "DataLake, LakehouseCatalog and RedshiftServerless must never be enabled at the domain level (FR-010)."
  }
}
