locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  role_names = {
    domain_execution = "${var.name_prefix}-sus-domain-execution"
    domain_service   = "${var.name_prefix}-sus-domain-service"
    query_execution  = "${var.name_prefix}-sus-query-execution"
    provisioning     = "${var.name_prefix}-sus-provisioning"
    manage_access    = "${var.name_prefix}-sus-manage-access"
  }

  # AWS-managed policies per role (ARNs as used by aws-ia/terraform-aws-sagemaker-unified-studio)
  managed_policies = {
    domain_execution = ["service-role/SageMakerStudioDomainExecutionRolePolicy"]
    domain_service   = ["service-role/SageMakerStudioDomainServiceRolePolicy"]
    query_execution  = ["service-role/SageMakerStudioQueryExecutionRolePolicy"]
    provisioning     = ["service-role/SageMakerStudioProjectProvisioningRolePolicy"]
    manage_access = [
      "AmazonDataZoneSageMakerManageAccessRolePolicy",
      "service-role/AmazonDataZoneGlueManageAccessRolePolicy",
      "service-role/AmazonDataZoneRedshiftManageAccessRolePolicy",
    ]
  }

  roles = var.enabled ? { for k, v in var.create_roles : k => local.role_names[k] if v } : {}

  # ARNs are deterministic, so outputs are known at plan time and callers can branch on them.
  # Outputs still depend on the roles and attachments, so callers wait until they exist.
  role_arns = { for k, name in local.roles : k => "arn:${local.partition}:iam::${local.account_id}:role/service-role/${name}" }

  policy_attachments = {
    for pair in flatten([
      for role, _ in local.roles : [
        for p in local.managed_policies[role] : { key = "${role}/${p}", role = role, policy = p }
      ]
    ]) : pair.key => pair
  }
}
