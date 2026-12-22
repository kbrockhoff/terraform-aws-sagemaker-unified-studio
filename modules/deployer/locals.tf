locals {
  # Short name of the parent module (repository name without the "terraform-aws-" prefix),
  # used to make deployer policy names unique per module, e.g. "vpc" or "s3backend"
  module_short_name = "sus"

  policy_name_prefix = "${var.name_prefix}-${local.module_short_name}-deployer"

  policy_dir = "${path.module}/deployer-policy"

  # Account ID placeholder used when the documents were generated (generate_policy requires a
  # 12-digit account); replaced with var.account_id when rendering. The region and name prefix
  # template variables have long names on purpose: each placeholder is at least as long as the
  # longest value it stands for, so a generated document under 6,144 characters stays under the
  # limit once rendered.
  account_placeholder = "999988887777"

  # One managed policy per JSON template; keys come from file names so for_each is known at plan
  # time: deployer-1.json -> "1", deployer-3.json -> "3", awscc-datazone.json -> "awscc-datazone".
  policy_documents = var.enabled ? {
    for f in fileset(local.policy_dir, "*.json") :
    trimprefix(trimsuffix(f, ".json"), "deployer-") => replace(
      templatefile("${local.policy_dir}/${f}", {
        partition            = var.partition
        deploy_region        = var.region
        resource_name_prefix = var.name_prefix
      }),
      local.account_placeholder,
      var.account_id,
    )
  } : {}

  attach_to_role = var.enabled && var.iam_role_name != ""
}
