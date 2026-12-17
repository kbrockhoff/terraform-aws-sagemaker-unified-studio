output "role_arns" {
  description = "ARN of each created role, keyed by purpose (domain_execution, domain_service, query_execution, provisioning, manage_access). Known at plan time."
  value       = local.role_arns
  depends_on  = [aws_iam_role.this, aws_iam_role_policy_attachment.managed, aws_iam_role_policy.manage_access_secrets]
}

output "role_names" {
  description = "Name of each created role, keyed by purpose."
  value       = local.roles
  depends_on  = [aws_iam_role.this]
}

output "iam_config" {
  description = "Role ARNs in the shape of the root module's iam_config input. Empty strings for roles not created. Known at plan time."
  value = {
    domain_execution_role_arn = lookup(local.role_arns, "domain_execution", "")
    domain_service_role_arn   = lookup(local.role_arns, "domain_service", "")
    query_execution_role_arn  = lookup(local.role_arns, "query_execution", "")
    provisioning_role_arn     = lookup(local.role_arns, "provisioning", "")
    manage_access_role_arn    = lookup(local.role_arns, "manage_access", "")
  }
  depends_on = [aws_iam_role.this, aws_iam_role_policy_attachment.managed, aws_iam_role_policy.manage_access_secrets]
}

output "lakehouse_integration_principal_arns" {
  description = "Roles the lakehouse must make data-lake admins: pass to kbrockhoff/lakehouse/aws studio_config.integration_principal_arns."
  value       = compact([lookup(local.role_arns, "provisioning", ""), lookup(local.role_arns, "manage_access", "")])
  depends_on  = [aws_iam_role.this, aws_iam_role_policy_attachment.managed, aws_iam_role_policy.manage_access_secrets]
}
