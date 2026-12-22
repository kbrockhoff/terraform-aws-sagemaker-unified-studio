# ----
# Project-owned data lake: a lakehouse tenant (FR-021a), off by default
# ----

locals {
  # Lakehouse tenant names allow no hyphens. A short hash of the project name keeps derived names
  # unique (ab-c and abc would otherwise both become abc and collide on the tenant workgroup).
  tenant_name = var.data_lake_config.tenant_name != "" ? var.data_lake_config.tenant_name : format("%s%s",
    substr(replace(var.project_name, "-", ""), 0, 25),
    substr(md5(var.project_name), 0, 6),
  )
  tenant_workgroup_name     = local.data_lake_enabled ? module.tenant[0].workgroup_name : ""
  tenant_dml_workgroup_name = local.data_lake_enabled ? module.tenant[0].dml_workgroup_name : ""
}

data "aws_partition" "current" {}

# Data-access role used by the project's Athena connection. Only this project's workspace roles,
# which DataZone tags with AmazonDataZoneProject, may assume it.
data "aws_iam_policy_document" "data_access_trust" {
  count = local.data_lake_enabled ? 1 : 0

  statement {
    sid     = "ProjectWorkspaceRoles"
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession", "sts:SetSourceIdentity"]
    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${local.ctx.account_id}:root"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalTag/AmazonDataZoneProject"
      values   = [local.project_id]
    }
  }

  statement {
    sid     = "DataZoneConnections"
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession", "sts:SetContext"]
    principals {
      type        = "Service"
      identifiers = ["datazone.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.ctx.account_id]
    }
  }
}

resource "aws_iam_role" "data_access" {
  count = local.data_lake_enabled ? 1 : 0

  name               = "${local.project_slug}-data"
  assume_role_policy = data.aws_iam_policy_document.data_access_trust[0].json

  tags = merge(local.common_tags, {
    Name = "${local.project_slug}-data"
  })
}

# Governed by the lakehouse: namespaces, workgroup and Lake Formation grants for the role
module "tenant" {
  count = local.data_lake_enabled ? 1 : 0
  # kbrockhoff/lakehouse/aws v0.5.0, pinned by commit
  source = "git::https://github.com/kbrockhoff/terraform-aws-lakehouse.git//modules/tenant?ref=d6d0adeb1890988d2029c121e038e77d8608223b"

  providers = {
    aws         = aws
    aws.pricing = aws.pricing
  }

  platform = local.ctx.lakehouse.platform_contract
  name     = local.tenant_name
  tenant = {
    owner       = var.data_lake_config.owner
    sensitivity = var.data_lake_config.sensitivity
    zones       = var.data_lake_config.zones
    # The project role writes tables, which needs the tenant's non-KMS DML workgroup
    dml_workgroup_enabled = true
    writers = {
      project = {
        principal_arn = aws_iam_role.data_access[0].arn
      }
    }
  }
  tags = local.common_data_tags
}

# The tenant publishes least-privilege persona policies; attach the writer policy to the role
resource "aws_iam_role_policy" "data_access" {
  count = local.data_lake_enabled ? 1 : 0

  name   = "lakehouse-writer"
  role   = aws_iam_role.data_access[0].id
  policy = module.tenant[0].persona_policy_json["writer/project"]
}
