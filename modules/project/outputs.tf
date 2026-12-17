output "project_id" {
  description = "ID of the project"
  value       = local.project_id
}

output "data_access_role_arn" {
  description = "Data-access role the project uses for lakehouse queries: the external role, or the role created with data_lake_config.create. Empty when the project has no lakehouse access."
  value       = local.data_access_role_arn
}

output "athena_workgroup_name" {
  description = "Athena workgroup the project queries lakehouse tables through. Empty when the project has no lakehouse access."
  value       = local.athena_workgroup_name
}

output "athena_dml_workgroup_name" {
  description = "Athena DML workgroup for table writes on the project-owned tenant. Empty unless data_lake_config.create."
  value       = local.tenant_dml_workgroup_name
}

output "tenant_namespaces" {
  description = "Namespaces of the project-owned lakehouse tenant per zone. Empty unless data_lake_config.create."
  value       = local.data_lake_enabled ? module.tenant[0].namespaces : {}
}

output "redshift_workgroup_name" {
  description = "Project-owned Redshift Serverless workgroup. Empty unless redshift_config.create_serverless."
  value       = local.redshift_serverless_enabled ? aws_redshiftserverless_workgroup.this[0].workgroup_name : ""
}

output "redshift_admin_secret_arn" {
  description = "Secrets Manager ARN of the project Redshift Serverless admin credentials. Empty unless created."
  value       = local.redshift_serverless_enabled ? aws_redshiftserverless_namespace.this[0].admin_password_secret_arn : ""
}

output "monthly_cost_estimate" {
  description = "Estimated idle monthly cost in USD of project-owned resources (lakehouse tenant; Redshift Serverless bills only while running)."
  value       = local.data_lake_enabled ? module.tenant[0].monthly_cost_estimate : 0
}
