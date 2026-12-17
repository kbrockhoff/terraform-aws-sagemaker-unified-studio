output "lakehouse_integration_principal_arns" {
  description = "Pass to the lakehouse studio_config.integration_principal_arns (stage 2)"
  value       = module.integration_roles.lakehouse_integration_principal_arns
}

output "domain_id" {
  description = "ID of the SageMaker Unified Studio domain"
  value       = module.main.domain_id
}

output "project_id" {
  description = "ID of the example project"
  value       = module.project.project_id
}

output "project_athena_workgroup_name" {
  description = "Workgroup the project queries lakehouse tables through"
  value       = module.project.athena_workgroup_name
}
