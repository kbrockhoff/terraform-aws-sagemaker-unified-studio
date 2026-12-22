# ----
# Common
# ----

variable "enabled" {
  description = "Set to false to prevent the module from creating any resources"
  type        = bool
  default     = true
}

variable "name_prefix" {
  description = "Organization unique prefix to use for resource names. Recommend including environment and region. e.g. 'prod-usw2'"
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,22}[a-z0-9]$", var.name_prefix))
    error_message = "The name_prefix value must start with a lowercase letter, followed by 0 to 22 alphanumeric or hyphen characters, ending with alphanumeric, for a total length of 2 to 24 characters."
  }
}

variable "tags" {
  description = "Tags/labels to apply to all resources"
  type        = map(string)
  default     = {}
}

variable "data_tags" {
  description = "Tags/labels to apply to all resources with data-at-rest"
  type        = map(string)
  default     = {}
}

variable "environment_type" {
  description = "Environment type for resource configuration defaults. Select 'None' to use individual config values."
  type        = string
  default     = "Development"

  validation {
    condition = contains([
      "None", "Ephemeral", "Development", "Testing", "UAT", "Production", "MissionCritical"
    ], var.environment_type)
    error_message = "Environment type must be one of: None, Ephemeral, Development, Testing, UAT, Production, MissionCritical."
  }
}

variable "cost_estimation_config" {
  description = "Configuration object for monthly cost estimation"
  type = object({
    enabled = bool
  })
  default = {
    enabled = true
  }
}

variable "networktags_name" {
  description = "Name of the network tags key used for subnet classification"
  type        = string
  default     = "NetworkTags"

  validation {
    condition     = var.networktags_name != null && var.networktags_name != ""
    error_message = "Network tags name cannot be null or blank."
  }
}

# ----
# Encryption
# ----

variable "encryption_config" {
  description = "Configuration object for encryption settings and KMS key management"
  type = object({
    create_kms_key               = bool
    kms_key_id                   = string
    kms_key_deletion_window_days = number
  })
  default = {
    create_kms_key               = true
    kms_key_id                   = ""
    kms_key_deletion_window_days = 14
  }

  validation {
    condition = (
      (var.encryption_config.create_kms_key && var.encryption_config.kms_key_id == "") ||
      (!var.encryption_config.create_kms_key && var.encryption_config.kms_key_id != "")
    )
    error_message = "kms_key_id must be empty when create_kms_key is true, or provided when create_kms_key is false."
  }

  validation {
    condition     = var.encryption_config.kms_key_deletion_window_days >= 7 && var.encryption_config.kms_key_deletion_window_days <= 30
    error_message = "KMS key deletion window must be between 7 and 30 days when specified."
  }
}

# ----
# Monitoring
# ----

variable "monitoring_config" {
  description = "Configuration object for CloudWatch monitoring"
  type = object({
    enabled = bool
  })
  default = {
    enabled = false
  }
}

variable "alarms_config" {
  description = "Configuration object for CloudWatch alarms and SNS notifications"
  type = object({
    enabled          = bool
    create_sns_topic = bool
    sns_topic_arn    = string
  })
  default = {
    enabled          = false
    create_sns_topic = true
    sns_topic_arn    = ""
  }

  validation {
    condition = (
      (var.alarms_config.create_sns_topic && var.alarms_config.sns_topic_arn == "") ||
      (!var.alarms_config.create_sns_topic && var.alarms_config.sns_topic_arn != "")
    )
    error_message = "sns_topic_arn must be empty when create_sns_topic is true, or provided when create_sns_topic is false."
  }
}

variable "vpc_id" {
  description = "Existing VPC with private subnets tagged NetworkTags = private."
  type        = string
}

variable "identity_center_instance_arn" {
  description = "IAM Identity Center instance ARN."
  type        = string
}

variable "identity_center_group_ids" {
  description = "Identity Center group IDs granted domain access, project creation and ownership of the example project."
  type        = list(string)
  default     = []
}

variable "foundation_model_ids" {
  description = "Bedrock foundation model or system inference profile IDs for application inference profiles."
  type        = list(string)
  default     = ["us.anthropic.claude-sonnet-4-5-20250929-v1:0"]
}

variable "redshift_config" {
  description = "Existing Redshift warehouse shared by projects (see the root module's redshift_config). Disabled by default."
  type        = any
  default     = {}
}

variable "project_redshift_serverless" {
  description = "Create a project-owned Redshift Serverless workgroup in the example project."
  type        = bool
  default     = true
}

variable "project_redshift_subnet_ids" {
  description = "Private subnets in three Availability Zones for the project Redshift Serverless workgroup. Empty uses the domain subnets."
  type        = list(string)
  default     = []
}
