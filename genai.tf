# ----
# Generative AI: inference profiles and Amazon Q settings (FR-012)
# ----

locals {
  # Foundation model IDs (anthropic.claude-...) or system inference profile IDs (us.anthropic....)
  genai_models = local.genai_enabled ? {
    for id in var.genai_config.foundation_model_ids : id => {
      is_system_profile = can(regex("^(us|eu|apac|global|us-gov)\\.", id))
      # Inference profile names allow letters, digits, hyphens, underscores, spaces; max 64
      profile_name = substr("${local.name_prefix}-${replace(replace(id, ".", "-"), ":", "-")}", 0, 64)
    }
  } : {}

  q_pro_enabled = local.genai_enabled && var.genai_config.q_subscription_arn != ""
}

data "aws_bedrock_foundation_model" "this" {
  for_each = { for id, m in local.genai_models : id => m if !m.is_system_profile }

  model_id = each.key
}

data "aws_bedrock_inference_profile" "system" {
  for_each = { for id, m in local.genai_models : id => m if m.is_system_profile }

  inference_profile_id = each.key
}

# Application inference profiles attribute model usage and cost to this domain (FR-012)
resource "aws_bedrock_inference_profile" "this" {
  for_each = local.genai_models

  name        = each.value.profile_name
  description = "SageMaker Unified Studio ${local.domain_name}: ${each.key}"

  model_source {
    copy_from = each.value.is_system_profile ? data.aws_bedrock_inference_profile.system[each.key].inference_profile_arn : data.aws_bedrock_foundation_model.this[each.key].model_arn
  }

  tags = merge(local.common_tags, {
    Name = each.value.profile_name
  })
}

# ----
# Amazon Q in SageMaker Unified Studio (parameter names as read by the service)
# ----

resource "aws_ssm_parameter" "q_enabled" {
  #checkov:skip=CKV2_AWS_34:SageMaker Unified Studio reads these Amazon Q settings as plain String parameters; they hold no secrets
  count = local.genai_enabled ? 1 : 0

  name  = "/amazon/datazone/q/${local.domain_id}/q-enabled"
  type  = "String"
  value = "true"
  tags  = local.common_tags
}

# Free tier uses IAM; a Q Developer Pro subscription uses Identity Center
resource "aws_ssm_parameter" "q_auth_mode" {
  #checkov:skip=CKV2_AWS_34:SageMaker Unified Studio reads these Amazon Q settings as plain String parameters; they hold no secrets
  count = local.genai_enabled ? 1 : 0

  name  = "/amazon/datazone/q/${local.domain_id}/auth-mode"
  type  = "String"
  value = local.q_pro_enabled ? "IDC" : "IAM"
  tags  = local.common_tags
}

resource "aws_ssm_parameter" "q_subscription" {
  #checkov:skip=CKV2_AWS_34:SageMaker Unified Studio reads these Amazon Q settings as plain String parameters; they hold no secrets
  count = local.q_pro_enabled ? 1 : 0

  name  = "/amazon/datazone/q/${local.domain_id}"
  type  = "String"
  value = var.genai_config.q_subscription_arn
  tags  = local.common_tags
}
