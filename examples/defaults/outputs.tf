output "domain_id" {
  description = "ID of the SageMaker Unified Studio domain"
  value       = module.main.domain_id
}

output "portal_url" {
  description = "SageMaker Unified Studio portal URL"
  value       = module.main.portal_url
}

output "project_context" {
  description = "Input for modules/project"
  value       = module.main.project_context
}
