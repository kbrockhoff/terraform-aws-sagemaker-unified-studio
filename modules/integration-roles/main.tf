# ----
# SageMaker Unified Studio domain and blueprint roles
# ----

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

# The domain execution role also tags sessions and sets context, limited to DataZone session tags.
data "aws_iam_policy_document" "trust_domain_execution" {
  statement {
    sid     = "DataZoneAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession", "sts:SetContext"]
    principals {
      type        = "Service"
      identifiers = ["datazone.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
    condition {
      test     = "ForAllValues:StringLike"
      variable = "aws:TagKeys"
      values   = ["datazone*"]
    }
  }
}

# Every other role is assumed only by DataZone in this account (confused-deputy protection).
# Role names do not depend on the domain ID, so aws:SourceArn cannot pin a specific domain.
data "aws_iam_policy_document" "trust_datazone" {
  statement {
    sid     = "DataZoneAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["datazone.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "this" {
  for_each = local.roles

  name = each.value
  path = "/service-role/"
  assume_role_policy = (each.key == "domain_execution" ?
    data.aws_iam_policy_document.trust_domain_execution.json :
    data.aws_iam_policy_document.trust_datazone.json
  )

  tags = merge(var.tags, {
    Name = each.value
  })
}

resource "aws_iam_role_policy_attachment" "managed" {
  for_each = local.policy_attachments

  role       = aws_iam_role.this[each.value.role].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/${each.value.policy}"
}

# Manage-access reads DataZone-tagged secrets (connection credentials) and any listed secrets.
data "aws_iam_policy_document" "manage_access_secrets" {
  statement {
    sid       = "DataZoneTaggedSecrets"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = ["arn:${local.partition}:secretsmanager:*:${local.account_id}:secret:*"]
    condition {
      test     = "Null"
      variable = "secretsmanager:ResourceTag/AmazonDataZoneDomain"
      values   = ["false"]
    }
  }

  dynamic "statement" {
    for_each = length(var.secret_arns) > 0 ? [1] : []
    content {
      sid       = "ListedSecrets"
      effect    = "Allow"
      actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
      resources = var.secret_arns
    }
  }
}

resource "aws_iam_role_policy" "manage_access_secrets" {
  count = contains(keys(local.roles), "manage_access") ? 1 : 0

  name   = "secrets-access"
  role   = aws_iam_role.this["manage_access"].id
  policy = data.aws_iam_policy_document.manage_access_secrets.json
}
