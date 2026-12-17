# ----
# Domain (FR-034)
# ----

output "domain_id" {
  description = "ID of the SageMaker Unified Studio domain"
  value       = local.domain_id
}

output "domain_arn" {
  description = "ARN of the SageMaker Unified Studio domain"
  value       = try(awscc_datazone_domain.main[0].arn, "")
}

output "portal_url" {
  description = "SageMaker Unified Studio portal URL"
  value       = try(awscc_datazone_domain.main[0].portal_url, "")
}

output "root_domain_unit_id" {
  description = "ID of the domain's root domain unit"
  value       = local.root_domain_unit_id
}

output "project_profile_ids" {
  description = "Project profile IDs keyed by profile name (All capabilities, SQL analytics, Generative AI)"
  value       = local.project_profile_ids
}

output "admin_project_id" {
  description = "ID of the admin project that enables the domain management portal. Empty when disabled."
  value       = try(awscc_datazone_project.admin[0].project_id, "")
}

output "model_governance_project_id" {
  description = "ID of the hidden generative AI model governance project. Empty when disabled."
  value       = try(awscc_datazone_project.model_governance[0].project_id, "")
}

# ----
# IAM
# ----

output "role_arns" {
  description = "Domain and blueprint role ARNs in use (supplied or created), keyed by purpose"
  value = var.enabled ? {
    domain_execution = local.domain_execution_role_arn
    domain_service   = local.domain_service_role_arn
    query_execution  = local.query_execution_role_arn
    provisioning     = local.provisioning_role_arn
    manage_access    = local.manage_access_role_arn
  } : {}
}

output "lakehouse_integration_principal_arns" {
  description = "Roles the lakehouse must make data-lake admins (kbrockhoff/lakehouse/aws studio_config.integration_principal_arns). Prefer the standalone modules/integration-roles output so the lakehouse can be applied before the domain."
  value       = var.enabled ? [local.provisioning_role_arn, local.manage_access_role_arn] : []
}

# ----
# Storage
# ----

output "s3_bucket_name" {
  description = "Tooling and project artifact bucket (created or supplied)"
  value       = var.enabled ? local.s3_bucket_name : ""
}

# ----
# Projects
# ----

output "project_context" {
  description = "Everything modules/project needs from this domain. Pass the whole object as modules/project's project_context input. Null when enabled = false."
  value = var.enabled ? {
    name_prefix         = local.name_prefix
    environment_type    = var.environment_type
    account_id          = local.account_id
    region              = local.region
    domain_id           = local.domain_id
    root_domain_unit_id = local.root_domain_unit_id
    project_profile_ids = local.project_profile_ids
    vpc_id              = var.network_config.vpc_id
    subnet_ids          = local.subnet_ids
    subnet_cidrs        = local.subnet_cidrs
    kms_key_arn         = local.kms_key_id
    lakehouse = var.lakehouse_config.enabled ? {
      catalog_name         = var.lakehouse_config.catalog_name
      data_access_role_arn = var.lakehouse_config.data_access_role_arn
      platform_contract    = var.lakehouse_config.platform_contract
    } : null
    redshift = var.redshift_config.enabled ? {
      type           = var.redshift_config.type
      cluster_name   = var.redshift_config.cluster_name
      workgroup_name = var.redshift_config.workgroup_name
      host           = var.redshift_config.host
      port           = var.redshift_config.port
      database_name  = var.redshift_config.database_name
      secret_arn     = var.redshift_config.secret_arn
    } : null
    defaults = {
      redshift_base_rpu                = local.effective_config.redshift_base_rpu
      redshift_snapshot_retention_days = local.effective_config.redshift_snapshot_retention_days
      force_destroy                    = local.effective_config.force_destroy
    }
  } : null
}

# ----
# Encryption
# ----

output "kms_key_id" {
  description = "ID of the KMS key used for encryption"
  value       = var.enabled && var.encryption_config.create_kms_key ? aws_kms_key.main[0].key_id : ""
}

output "kms_key_arn" {
  description = "ARN of the KMS key used for encryption"
  value       = local.kms_key_id
}

output "kms_alias_name" {
  description = "Name of the KMS key alias"
  value       = var.enabled && var.encryption_config.create_kms_key ? aws_kms_alias.main[0].name : ""
}

# ----
# Monitoring
# ----

output "alarm_sns_topic_arn" {
  description = "ARN of the SNS topic used for alarm notifications"
  value       = local.alarm_sns_topic_arn
}

output "alarm_sns_topic_name" {
  description = "Name of the SNS topic used for alarm notifications"
  value       = var.enabled && local.effective_config.alarms_enabled && var.alarms_config.create_sns_topic ? aws_sns_topic.alarms[0].name : ""
}

# ----
# Pricing
# ----

output "monthly_cost_estimate" {
  description = "Estimated monthly cost in USD for module resources"
  value       = module.pricing.monthly_cost_estimate
}

output "cost_breakdown" {
  description = "Detailed breakdown of monthly costs by service"
  value       = module.pricing.cost_breakdown
}
