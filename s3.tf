# ----
# Shared tooling and project artifact storage (FR-013)
# ----

locals {
  create_bucket  = var.enabled && var.storage_config.s3_bucket_name == ""
  s3_bucket_name = local.create_bucket ? aws_s3_bucket.domain[0].id : var.storage_config.s3_bucket_name
  s3_location    = "s3://${local.s3_bucket_name}/datazone"
}

resource "aws_s3_bucket" "domain" {
  #checkov:skip=CKV_AWS_18:Access logging into the same bucket is recursive; account-level CloudTrail data events cover audit
  #checkov:skip=CKV_AWS_144:Cross-region replication is out of scope (single-region module); recovery is by redeployment
  #checkov:skip=CKV2_AWS_62:Event notifications are not needed for tooling storage
  count = local.create_bucket ? 1 : 0

  bucket        = "${local.name_prefix}-sus-${local.account_id}-${local.region}"
  force_destroy = local.effective_config.force_destroy

  tags = merge(local.common_data_tags, {
    Name = "${local.name_prefix}-sus-tooling"
  })
}

resource "aws_s3_bucket_ownership_controls" "domain" {
  count = local.create_bucket ? 1 : 0

  bucket = aws_s3_bucket.domain[0].id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "domain" {
  count = local.create_bucket ? 1 : 0

  bucket                  = aws_s3_bucket.domain[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "domain" {
  count = local.create_bucket ? 1 : 0

  bucket = aws_s3_bucket.domain[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = local.kms_key_id
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "domain" {
  count = local.create_bucket ? 1 : 0

  bucket = aws_s3_bucket.domain[0].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "domain" {
  count = local.create_bucket ? 1 : 0

  bucket = aws_s3_bucket.domain[0].id

  rule {
    id     = "expire-noncurrent-versions"
    status = "Enabled"
    filter {}

    noncurrent_version_expiration {
      noncurrent_days = local.effective_config.noncurrent_version_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.domain]
}

data "aws_iam_policy_document" "domain_bucket" {
  count = local.create_bucket ? 1 : 0

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    resources = [aws_s3_bucket.domain[0].arn, "${aws_s3_bucket.domain[0].arn}/*"]
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  # Uploads without an encryption header get the default KMS encryption; deny only requests that
  # explicitly ask for something else. (Denying a missing header breaks DataZone environment
  # deployment, which relies on default bucket encryption.)
  statement {
    sid     = "DenyNonKmsUploads"
    effect  = "Deny"
    actions = ["s3:PutObject"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    resources = ["${aws_s3_bucket.domain[0].arn}/*"]
    condition {
      test     = "Null"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["false"]
    }
    condition {
      test     = "StringNotEquals"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["aws:kms", "aws:kms:dsse"]
    }
  }

  # An explicit KMS request without a key ID would use the AWS-managed aws/s3 key
  statement {
    sid     = "DenyKmsWithoutKeyId"
    effect  = "Deny"
    actions = ["s3:PutObject"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    resources = ["${aws_s3_bucket.domain[0].arn}/*"]
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["aws:kms", "aws:kms:dsse"]
    }
    condition {
      test     = "Null"
      variable = "s3:x-amz-server-side-encryption-aws-kms-key-id"
      values   = ["true"]
    }
  }

  # A key ID, when given, must be the module's customer-managed key
  statement {
    sid     = "DenyOtherKmsKeys"
    effect  = "Deny"
    actions = ["s3:PutObject"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    resources = ["${aws_s3_bucket.domain[0].arn}/*"]
    condition {
      test     = "Null"
      variable = "s3:x-amz-server-side-encryption-aws-kms-key-id"
      values   = ["false"]
    }
    condition {
      test     = "StringNotEquals"
      variable = "s3:x-amz-server-side-encryption-aws-kms-key-id"
      values   = [local.kms_key_id]
    }
  }
}

resource "aws_s3_bucket_policy" "domain" {
  count = local.create_bucket ? 1 : 0

  bucket = aws_s3_bucket.domain[0].id
  policy = data.aws_iam_policy_document.domain_bucket[0].json

  depends_on = [aws_s3_bucket_public_access_block.domain]
}
