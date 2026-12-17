# ----
# KMS Key for encryption
# ----

# KMS Key for encrypting SNS topics and other resources
resource "aws_kms_key" "main" {
  count = var.enabled && var.encryption_config.create_kms_key ? 1 : 0

  description             = "Customer-managed key for ${local.name_prefix} module encryption"
  deletion_window_in_days = local.effective_config.kms_key_deletion_window_days
  enable_key_rotation     = true

  policy = data.aws_iam_policy_document.kms_key_policy[0].json

  tags = merge(local.common_data_tags, {
    Name = "${local.name_prefix}-cmk"
  })
}

# KMS Key Alias for easier reference
resource "aws_kms_alias" "main" {
  count = var.enabled && var.encryption_config.create_kms_key ? 1 : 0

  name          = "alias/${local.name_prefix}-cmk"
  target_key_id = aws_kms_key.main[0].key_id
}

# KMS Key Policy - allows account root and SNS service access
data "aws_iam_policy_document" "kms_key_policy" {
  #checkov:skip=CKV_AWS_109:In a key policy "*" means this key only; account root access is scoped by aws:PrincipalAccount
  #checkov:skip=CKV_AWS_111:In a key policy "*" means this key only
  #checkov:skip=CKV_AWS_356:In a key policy "*" means this key only
  count = var.enabled && var.encryption_config.create_kms_key ? 1 : 0

  # Allow account root full access to the key
  statement {
    sid    = "EnableRootAccess"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
    actions   = ["kms:*"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalAccount"
      values   = [local.account_id]
    }
  }

  # Allow DataZone to encrypt domain metadata for this account only (FR-028)
  statement {
    sid    = "AllowDataZoneDomainEncryption"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["datazone.amazonaws.com"]
    }
    actions = [
      "kms:Decrypt",
      "kms:DescribeKey",
      "kms:Encrypt",
      "kms:GenerateDataKey*",
      "kms:ReEncrypt*",
      "kms:CreateGrant",
    ]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }

  # The domain execution role uses the key on behalf of studio users
  statement {
    sid    = "AllowDomainExecutionRole"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = [local.domain_execution_role_arn]
    }
    actions = [
      "kms:Decrypt",
      "kms:DescribeKey",
      "kms:Encrypt",
      "kms:GenerateDataKey*",
      "kms:ReEncrypt*",
      "kms:CreateGrant",
    ]
    resources = ["*"]
  }

  # Redshift Serverless namespaces in projects create grants for themselves (FR-023)
  statement {
    sid    = "AllowRedshiftServerlessGrants"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
    actions   = ["kms:CreateGrant", "kms:DescribeKey"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["redshift-serverless.${local.region}.${local.dns_suffix}"]
    }
    condition {
      test     = "Bool"
      variable = "kms:GrantIsForAWSResource"
      values   = [true]
    }
  }

  # EventBridge publishes alarm events to the encrypted SNS topic (FR-029)
  statement {
    sid    = "AllowEventBridgeToEncryptedTopic"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["events.${local.dns_suffix}"]
    }
    actions   = ["kms:Decrypt", "kms:GenerateDataKey*"]
    resources = ["*"]
    # No aws:SourceAccount condition: EventBridge does not send it for SNS encryption, so the grant
    # would never match. The SNS topic policy restricts publishers to this module's rules.
  }

  # Allow SNS service to use the key
  statement {
    sid    = "AllowSNSAccess"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["sns.${local.dns_suffix}"]
    }
    actions = [
      "kms:Decrypt",
      "kms:DescribeKey",
      "kms:Encrypt",
      "kms:GenerateDataKey*",
      "kms:ReEncrypt*"
    ]
    resources = ["*"]
    condition {
      test     = "Bool"
      variable = "kms:GrantIsForAWSResource"
      values   = [true]
    }
  }
}
