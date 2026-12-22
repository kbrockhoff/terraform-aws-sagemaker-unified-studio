variable "name_prefix" {
  description = "Organization unique prefix to use for resource names."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,22}[a-z0-9]$", var.name_prefix))
    error_message = "The name_prefix value must be between 2 and 24 characters."
  }
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}

variable "environment_type" {
  description = "Environment type for resource configuration defaults"
  type        = string
  default     = "Development"
}

variable "vpc_id" {
  description = "Existing VPC with private subnets tagged NetworkTags = private."
  type        = string
}

variable "identity_center_instance_arn" {
  description = "IAM Identity Center instance ARN (the same instance the lakehouse integrates with)."
  type        = string
}

variable "identity_center_group_ids" {
  description = "Identity Center group IDs granted domain access and project ownership."
  type        = list(string)
  default     = []
}

# ---- Lakehouse outputs (kbrockhoff/lakehouse/aws) ----

variable "lakehouse_catalog_name" {
  description = "Lakehouse catalog_name output."
  type        = string
  default     = "s3tablescatalog"
}

variable "lakehouse_data_access_role_arn" {
  description = "Lakehouse data_access_role_arn output."
  type        = string
  default     = ""
}

variable "lakehouse_platform_contract" {
  description = "Lakehouse platform_contract output."
  type        = any
  default     = {}
}

variable "lakehouse_identity_center_application_arn" {
  description = "Lakehouse identity_center_application_arn output. Empty skips the same-instance check."
  type        = string
  default     = ""
}

variable "tenant_athena_workgroup_name" {
  description = "Athena workgroup of the lakehouse tenant the project queries (lakehouse tenants output)."
  type        = string
}

variable "tenant_data_access_role_arn" {
  description = "Role the lakehouse tenant grants reader or writer access to. It must trust the project's workspace roles (see README)."
  type        = string
}
