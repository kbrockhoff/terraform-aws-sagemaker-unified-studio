locals {
  # Short name of the parent module (repository name without the "terraform-aws-" prefix),
  # used to make deployer policy names unique per module, e.g. "vpc" or "s3backend"
  module_short_name = "sus"

  policy_name_prefix = "${var.name_prefix}-${local.module_short_name}-deployer"

  # Static keys so for_each is known at plan time; one entry per policy document.
  # Split permissions into additional documents (e.g. network, iam) when one would
  # exceed the 6,144 character managed policy size limit.
  policy_documents = var.enabled ? {
    main              = data.aws_iam_policy_document.main[0].json
    integration-roles = data.aws_iam_policy_document.integration_roles[0].json
    domain            = data.aws_iam_policy_document.domain[0].json
    domain-features   = data.aws_iam_policy_document.domain_features[0].json
    project           = data.aws_iam_policy_document.project[0].json
  } : {}

  arn_prefix = "arn:${var.partition}"
  # Roles created by modules/integration-roles and modules/project
  sus_role_arns     = "${local.arn_prefix}:iam::${var.account_id}:role/service-role/${var.name_prefix}-sus-*"
  project_role_arns = "${local.arn_prefix}:iam::${var.account_id}:role/${var.name_prefix}-*-data"

  attach_to_role = var.enabled && var.iam_role_name != ""
}
