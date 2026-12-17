output "domain_id" {
  description = "ID of the SageMaker Unified Studio domain"
  value       = module.main.domain_id
}

output "portal_url" {
  description = "SageMaker Unified Studio portal URL"
  value       = module.main.portal_url
}

output "project_profile_ids" {
  description = "Project profile IDs keyed by name"
  value       = module.main.project_profile_ids
}

output "admin_project_id" {
  description = "Admin project ID"
  value       = module.main.admin_project_id
}

output "model_governance_project_id" {
  description = "Model governance project ID"
  value       = module.main.model_governance_project_id
}

output "project_id" {
  description = "Example project ID"
  value       = module.project.project_id
}

output "project_redshift_workgroup_name" {
  description = "Example project's Redshift Serverless workgroup"
  value       = module.project.redshift_workgroup_name
}

output "monthly_cost_estimate" {
  description = "Estimated monthly fixed cost in USD"
  value       = module.main.monthly_cost_estimate
}
