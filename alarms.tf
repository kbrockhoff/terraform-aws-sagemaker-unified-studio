# SNS Topic for alarm notifications (only created if no external topic provided)
resource "aws_sns_topic" "alarms" {
  count = local.create_sns_topic ? 1 : 0

  name              = "${local.name_prefix}-alarms"
  kms_master_key_id = local.kms_key_id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-alarms"
  })
}


# ----
# Security-relevant change notifications (FR-029)
# ----

locals {
  alarms_enabled = var.enabled && local.effective_config.alarms_enabled

  # CloudTrail management events worth a human look on a studio domain
  alarm_event_patterns = {
    domain-changes = {
      description = "Domain, domain unit and policy grant changes"
      source      = "aws.datazone"
      event_names = [
        "UpdateDomain", "DeleteDomain", "AddPolicyGrant", "RemovePolicyGrant",
        "CreateDomainUnit", "DeleteDomainUnit", "PutEnvironmentBlueprintConfiguration",
        "DeleteEnvironmentBlueprintConfiguration",
      ]
    }
    membership-changes = {
      description = "Project membership and group or user profile changes"
      source      = "aws.datazone"
      event_names = [
        "CreateProjectMembership", "DeleteProjectMembership", "CreateGroupProfile",
        "UpdateGroupProfile", "CreateUserProfile", "UpdateUserProfile",
      ]
    }
    role-changes = {
      description = "Changes to the domain and blueprint IAM roles"
      source      = "aws.iam"
      event_names = [
        "UpdateAssumeRolePolicy", "AttachRolePolicy", "DetachRolePolicy", "PutRolePolicy",
        "DeleteRolePolicy", "DeleteRole",
      ]
    }
  }
}

resource "aws_cloudwatch_event_rule" "alarms" {
  for_each = local.alarms_enabled ? local.alarm_event_patterns : {}

  name        = "${local.name_prefix}-sus-${each.key}"
  description = each.value.description

  event_pattern = jsonencode(merge(
    {
      source      = [each.value.source]
      detail-type = ["AWS API Call via CloudTrail"]
      detail = merge(
        { eventName = each.value.event_names },
        # Role events only for this domain's roles
        each.value.source == "aws.iam" ? {
          requestParameters = {
            roleName = [for arn in [
              local.domain_execution_role_arn, local.domain_service_role_arn, local.query_execution_role_arn,
              local.provisioning_role_arn, local.manage_access_role_arn,
            ] : element(split("/", arn), length(split("/", arn)) - 1)]
          }
        } : {},
      )
    },
  ))

  tags = local.common_tags
}

resource "aws_cloudwatch_event_target" "alarms" {
  for_each = aws_cloudwatch_event_rule.alarms

  rule      = each.value.name
  target_id = "sns"
  arn       = local.alarm_sns_topic_arn
}

data "aws_iam_policy_document" "alarm_topic" {
  count = local.create_sns_topic ? 1 : 0

  statement {
    sid     = "AllowEventBridgePublish"
    effect  = "Allow"
    actions = ["sns:Publish"]
    principals {
      type        = "Service"
      identifiers = ["events.${local.dns_suffix}"]
    }
    resources = [aws_sns_topic.alarms[0].arn]
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:${local.partition}:events:${local.region}:${local.account_id}:rule/${local.name_prefix}-sus-*"]
    }
  }
}

resource "aws_sns_topic_policy" "alarms" {
  count = local.create_sns_topic ? 1 : 0

  arn    = aws_sns_topic.alarms[0].arn
  policy = data.aws_iam_policy_document.alarm_topic[0].json
}
