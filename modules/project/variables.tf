variable "enabled" {
  description = "Set to false to prevent the module from creating any resources"
  type        = bool
  default     = true

  validation {
    condition     = !var.enabled || var.project_context != null
    error_message = "project_context is null (the root module is disabled); set enabled = false."
  }
}

variable "project_context" {
  description = "The root module's project_context output (domain, profiles, network, key, lakehouse, Redshift, environment defaults). May be null only when enabled = false."
  type = object({
    name_prefix         = string
    environment_type    = string
    account_id          = string
    region              = string
    domain_id           = string
    root_domain_unit_id = string
    project_profile_ids = map(string)
    vpc_id              = string
    subnet_ids          = list(string)
    subnet_cidrs        = list(string)
    kms_key_arn         = string
    lakehouse = object({
      catalog_name         = string
      data_access_role_arn = string
      platform_contract    = any
    })
    redshift = object({
      type           = string
      cluster_name   = string
      workgroup_name = string
      host           = string
      port           = number
      database_name  = string
      secret_arn     = string
    })
    defaults = object({
      redshift_base_rpu                = number
      redshift_snapshot_retention_days = number
      force_destroy                    = bool
    })
  })
}

variable "project_name" {
  description = "Project name, unique in the domain. Also used in names of project-owned resources."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 3 to 32 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "description" {
  description = "Project description."
  type        = string
  default     = ""

  validation {
    condition     = length(var.description) <= 2048
    error_message = "description must be 2048 characters or less."
  }
}

variable "profile" {
  description = "Project profile: All capabilities, SQL analytics or Generative AI. Must be enabled in the domain (FR-019)."
  type        = string
  default     = "SQL analytics"

  validation {
    condition     = contains(["All capabilities", "SQL analytics", "Generative AI"], var.profile)
    error_message = "profile must be one of: All capabilities, SQL analytics, Generative AI."
  }

  validation {
    condition     = var.project_context == null || try(contains(keys(var.project_context.project_profile_ids), var.profile), false)
    error_message = "The profile is not enabled in this domain. Enable it in the root module's profiles_config."
  }
}

variable "owners" {
  description = "Identity Center groups and users added as project owners (FR-020)."
  type = object({
    group_ids = optional(list(string), [])
    user_ids  = optional(list(string), [])
  })
  default = {}
}

variable "contributors" {
  description = "Identity Center groups and users added as project contributors (FR-020). Production and MissionCritical allow groups only."
  type = object({
    group_ids = optional(list(string), [])
    user_ids  = optional(list(string), [])
  })
  default = {}

  # Principle "Centralize Identity and Isolate Workspaces": Enhanced environments use group-based
  # membership only
  validation {
    condition = !contains(["Production", "MissionCritical"], try(var.project_context.environment_type, "")) || (
      length(var.contributors.user_ids) == 0 && length(var.owners.user_ids) == 0
    )
    error_message = "Production and MissionCritical projects allow group membership only: owners.user_ids and contributors.user_ids must be empty."
  }
}

variable "data_access_config" {
  description = <<-EOT
    External lakehouse access the module does not manage (FR-021): a query workgroup, normally a
    lakehouse tenant Athena workgroup, and a data-access role already granted to it and to the tenant's
    tables. Supply both or neither. The role must trust this project's workspace roles.
  EOT
  type = object({
    athena_workgroup_name = optional(string, "")
    role_arn              = optional(string, "")
  })
  default = {}

  validation {
    condition     = (var.data_access_config.athena_workgroup_name == "") == (var.data_access_config.role_arn == "")
    error_message = "data_access_config.athena_workgroup_name and role_arn must be supplied together."
  }

  validation {
    condition     = var.data_access_config.role_arn == "" || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.data_access_config.role_arn))
    error_message = "data_access_config.role_arn must be an IAM role ARN."
  }

  validation {
    condition     = !(var.data_access_config.role_arn != "" && var.data_lake_config.create)
    error_message = "Use either data_access_config (external) or data_lake_config.create (project-owned), not both."
  }
}

variable "data_lake_config" {
  description = <<-EOT
    Project-owned data lake, off by default (FR-021a): a lakehouse tenant for this project, created with
    kbrockhoff/lakehouse/aws modules/tenant, plus a data-access role it grants. Requires the root
    module's lakehouse integration.
  EOT
  type = object({
    create      = optional(bool, false)
    tenant_name = optional(string, "")
    owner       = optional(string, "")
    zones       = optional(list(string), ["raw", "curated"])
    sensitivity = optional(string, "internal")
  })
  default = {}

  validation {
    condition     = !var.data_lake_config.create || var.data_lake_config.owner != ""
    error_message = "data_lake_config.owner (the tenant owner, for example a team email) is required when data_lake_config.create is true."
  }

  validation {
    condition     = !var.data_lake_config.create || try(var.project_context.lakehouse != null, false)
    error_message = "data_lake_config.create requires the root module's lakehouse integration (lakehouse_config.enabled)."
  }

  validation {
    condition     = var.data_lake_config.tenant_name == "" || can(regex("^[a-z][a-z0-9]{1,31}$", var.data_lake_config.tenant_name))
    error_message = "data_lake_config.tenant_name must match ^[a-z][a-z0-9]{1,31}$ (lakehouse tenant naming)."
  }
}

variable "redshift_config" {
  description = <<-EOT
    Redshift for the project (FR-022, FR-023).
    - connect_shared: connect to the root module's external warehouse when one is configured.
    - create_serverless: create a project-owned Redshift Serverless workgroup (off by default); the
      project connects to it instead of the shared warehouse.
    - base_capacity: RPUs; null uses the environment-type default.
    - subnet_ids: private subnets for the workgroup, spanning at least three Availability Zones
      (a Redshift Serverless requirement). Empty uses the domain subnets.
  EOT
  type = object({
    connect_shared    = optional(bool, true)
    create_serverless = optional(bool, false)
    base_capacity     = optional(number)
    database_name     = optional(string, "dev")
    subnet_ids        = optional(list(string), [])
  })
  default = {}

  validation {
    condition     = var.redshift_config.base_capacity == null || try(contains([8, 16, 24, 32, 48, 64, 128, 256, 512], var.redshift_config.base_capacity), false)
    error_message = "redshift_config.base_capacity must be one of 8, 16, 24, 32, 48, 64, 128, 256, 512."
  }
}

variable "tags" {
  description = "Tags to apply to all resources (usually generated by terraform-external-context)."
  type        = map(string)
  default     = {}
}

variable "data_tags" {
  description = "Additional tags for data storage resources."
  type        = map(string)
  default     = {}
}
