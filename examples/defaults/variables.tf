variable "name_prefix" {
  description = "Organization unique prefix to use for resource names. Recommend including environment and region. e.g. 'prod-usw2'."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,22}[a-z0-9]$", var.name_prefix))
    error_message = "The name_prefix value must be between 2 and 24 characters."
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
  description = "Identity Center group IDs granted domain access."
  type        = list(string)
  default     = []
}
