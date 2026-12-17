# ----
# Scope policies (FR-031). Each document stays under the 6,144 character managed policy limit.
# Lakehouse tenant permissions for modules/project data_lake_config.create come from the
# kbrockhoff/lakehouse/aws deployer (tenant scope), not from here.
# ----

# modules/integration-roles: the five domain and blueprint roles
data "aws_iam_policy_document" "integration_roles" {
  count = var.enabled ? 1 : 0

  statement {
    sid    = "ManageStudioRoles"
    effect = "Allow"
    actions = [
      "iam:AttachRolePolicy", "iam:CreateRole", "iam:DeleteRole", "iam:DeleteRolePolicy",
      "iam:DetachRolePolicy", "iam:GetRole", "iam:GetRolePolicy", "iam:ListAttachedRolePolicies",
      "iam:ListInstanceProfilesForRole", "iam:ListRolePolicies", "iam:PutRolePolicy", "iam:TagRole",
      "iam:UntagRole", "iam:UpdateAssumeRolePolicy",
    ]
    resources = [local.sus_role_arns]
  }

  statement {
    sid       = "ReadManagedPolicies"
    effect    = "Allow"
    actions   = ["iam:GetPolicy", "iam:GetPolicyVersion"]
    resources = ["${local.arn_prefix}:iam::aws:policy/*"]
  }
}

# Root module: domain, access, blueprints, profiles, domain projects, bucket, genAI, Git, alarms
data "aws_iam_policy_document" "domain" {
  #checkov:skip=CKV_AWS_111:DataZone and Identity Center application actions do not support resource-level permissions
  #checkov:skip=CKV_AWS_356:DataZone and Identity Center application actions do not support resource-level permissions
  count = var.enabled ? 1 : 0

  # DataZone has limited resource-level support; actions are listed explicitly instead of datazone:*
  statement {
    sid    = "DataZoneDomain"
    effect = "Allow"
    actions = [
      "datazone:AddPolicyGrant", "datazone:CreateDomain", "datazone:CreateGroupProfile",
      "datazone:CreateProject", "datazone:CreateProjectProfile", "datazone:CreateUserProfile",
      "datazone:DeleteDomain", "datazone:DeleteEnvironmentBlueprintConfiguration", "datazone:DeleteProject",
      "datazone:DeleteProjectProfile", "datazone:GetDomain", "datazone:GetDomainUnit",
      "datazone:GetEnvironmentBlueprint", "datazone:GetEnvironmentBlueprintConfiguration",
      "datazone:GetGroupProfile", "datazone:GetProject", "datazone:GetProjectProfile",
      "datazone:GetUserProfile", "datazone:ListDomains", "datazone:ListEnvironmentBlueprintConfigurations",
      "datazone:ListEnvironmentBlueprints", "datazone:ListPolicyGrants", "datazone:ListProjectProfiles",
      "datazone:ListProjects", "datazone:ListTagsForResource", "datazone:PutEnvironmentBlueprintConfiguration",
      "datazone:RemovePolicyGrant", "datazone:TagResource", "datazone:UntagResource",
      "datazone:UpdateDomain", "datazone:UpdateGroupProfile", "datazone:UpdateProject",
      "datazone:UpdateProjectProfile", "datazone:UpdateUserProfile",
    ]
    resources = ["*"]
  }

  # The domain registers an Identity Center application and resolves groups and users
  statement {
    sid    = "IdentityCenterForDomain"
    effect = "Allow"
    actions = [
      "identitystore:DescribeGroup", "identitystore:DescribeUser", "sso:CreateApplication",
      "sso:CreateApplicationAssignment", "sso:DeleteApplication", "sso:DeleteApplicationAssignment",
      "sso:DescribeApplication", "sso:DescribeInstance", "sso:GetApplicationAccessScope",
      "sso:GetApplicationGrant", "sso:ListApplicationAssignments", "sso:ListInstances",
      "sso:PutApplicationAccessScope", "sso:PutApplicationAssignmentConfiguration",
      "sso:PutApplicationAuthenticationMethod", "sso:PutApplicationGrant",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "PassStudioRoles"
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = [local.sus_role_arns]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["datazone.amazonaws.com"]
    }
  }

  statement {
    sid       = "NetworkLookups"
    effect    = "Allow"
    actions   = ["ec2:DescribeSubnets", "ec2:DescribeVpcs"]
    resources = ["*"]
  }

  statement {
    sid    = "ToolingBucket"
    effect = "Allow"
    actions = [
      "s3:CreateBucket", "s3:DeleteBucket", "s3:DeleteBucketPolicy", "s3:Get*Configuration",
      "s3:GetBucket*", "s3:GetLifecycleConfiguration", "s3:ListBucket", "s3:ListBucketVersions",
      "s3:PutBucket*", "s3:PutEncryptionConfiguration", "s3:PutLifecycleConfiguration",
      "s3:DeleteObject", "s3:DeleteObjectVersion",
    ]
    resources = [
      "${local.arn_prefix}:s3:::${var.name_prefix}-sus-*",
      "${local.arn_prefix}:s3:::${var.name_prefix}-sus-*/*",
    ]
  }
}

# Root module optional features: generative AI, Amazon Q, Git, alarm rules
data "aws_iam_policy_document" "domain_features" {
  count = var.enabled ? 1 : 0

  statement {
    sid    = "GenerativeAi"
    effect = "Allow"
    actions = [
      "bedrock:CreateInferenceProfile", "bedrock:DeleteInferenceProfile", "bedrock:GetFoundationModel",
      "bedrock:GetInferenceProfile", "bedrock:ListTagsForResource", "bedrock:TagResource",
      "bedrock:UntagResource",
    ]
    resources = [
      "${local.arn_prefix}:bedrock:${var.region}:${var.account_id}:application-inference-profile/*",
      "${local.arn_prefix}:bedrock:*::foundation-model/*",
      "${local.arn_prefix}:bedrock:*:${var.account_id}:inference-profile/*",
    ]
  }

  statement {
    sid    = "AmazonQSettings"
    effect = "Allow"
    actions = [
      "ssm:AddTagsToResource", "ssm:DeleteParameter", "ssm:GetParameter", "ssm:GetParameters",
      "ssm:ListTagsForResource", "ssm:PutParameter", "ssm:RemoveTagsFromResource",
    ]
    resources = ["${local.arn_prefix}:ssm:${var.region}:${var.account_id}:parameter/amazon/datazone/q/*"]
  }

  statement {
    sid    = "GitConnections"
    effect = "Allow"
    actions = [
      "codeconnections:CreateConnection", "codeconnections:CreateHost", "codeconnections:DeleteConnection",
      "codeconnections:DeleteHost", "codeconnections:GetConnection", "codeconnections:GetHost",
      "codeconnections:ListTagsForResource", "codeconnections:TagResource", "codeconnections:UntagResource",
    ]
    resources = [
      "${local.arn_prefix}:codeconnections:${var.region}:${var.account_id}:connection/*",
      "${local.arn_prefix}:codeconnections:${var.region}:${var.account_id}:host/*",
    ]
  }

  statement {
    sid    = "AlarmRules"
    effect = "Allow"
    actions = [
      "events:DeleteRule", "events:DescribeRule", "events:ListTagsForResource", "events:ListTargetsByRule",
      "events:PutRule", "events:PutTargets", "events:RemoveTargets", "events:TagResource",
      "events:UntagResource",
    ]
    resources = ["${local.arn_prefix}:events:${var.region}:${var.account_id}:rule/${var.name_prefix}-sus-*"]
  }

  statement {
    sid     = "LakehouseIdentityCheck"
    effect  = "Allow"
    actions = ["sso:DescribeApplication"]
    resources = [
      "${local.arn_prefix}:sso::${var.account_id}:application/*",
      "${local.arn_prefix}:sso:::instance/*",
    ]
  }
}

# modules/project: project, memberships, connections, project data-access role, Redshift Serverless
data "aws_iam_policy_document" "project" {
  #checkov:skip=CKV_AWS_111:DataZone project actions and EC2 security group creation do not support resource-level scoping to names
  #checkov:skip=CKV_AWS_356:DataZone project actions and EC2 security group creation do not support resource-level scoping to names
  count = var.enabled ? 1 : 0

  statement {
    sid    = "DataZoneProject"
    effect = "Allow"
    actions = [
      "datazone:CreateConnection", "datazone:CreateProject", "datazone:CreateProjectMembership",
      "datazone:DeleteConnection", "datazone:DeleteProject", "datazone:DeleteProjectMembership",
      "datazone:GetConnection", "datazone:GetProject", "datazone:ListConnections",
      "datazone:ListProjectMemberships", "datazone:UpdateConnection", "datazone:UpdateProject",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "ProjectDataAccessRoles"
    effect = "Allow"
    actions = [
      "iam:CreateRole", "iam:DeleteRole", "iam:DeleteRolePolicy", "iam:GetRole", "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole", "iam:ListRolePolicies",
      "iam:PutRolePolicy", "iam:TagRole", "iam:UntagRole", "iam:UpdateAssumeRolePolicy",
    ]
    resources = [local.project_role_arns]
  }

  # Connections reference external or project data-access roles
  statement {
    sid       = "PassDataAccessRoles"
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = ["${local.arn_prefix}:iam::${var.account_id}:role/*"]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["datazone.amazonaws.com"]
    }
  }

  statement {
    sid    = "ProjectRedshiftServerless"
    effect = "Allow"
    actions = [
      "redshift-serverless:CreateNamespace", "redshift-serverless:CreateUsageLimit",
      "redshift-serverless:CreateWorkgroup", "redshift-serverless:DeleteNamespace",
      "redshift-serverless:DeleteUsageLimit", "redshift-serverless:DeleteWorkgroup",
      "redshift-serverless:GetNamespace", "redshift-serverless:GetUsageLimit",
      "redshift-serverless:GetWorkgroup", "redshift-serverless:ListTagsForResource",
      "redshift-serverless:TagResource", "redshift-serverless:UntagResource",
      "redshift-serverless:UpdateNamespace", "redshift-serverless:UpdateUsageLimit",
      "redshift-serverless:UpdateWorkgroup",
    ]
    resources = ["${local.arn_prefix}:redshift-serverless:${var.region}:${var.account_id}:*"]
  }

  # Redshift Serverless network placement
  statement {
    sid    = "RedshiftServerlessDependencies"
    effect = "Allow"
    actions = [
      "ec2:AuthorizeSecurityGroupIngress", "ec2:CreateSecurityGroup", "ec2:CreateTags",
      "ec2:DeleteSecurityGroup", "ec2:DescribeAccountAttributes", "ec2:DescribeAddresses",
      "ec2:DescribeAvailabilityZones", "ec2:DescribeInternetGateways", "ec2:DescribeSecurityGroupRules",
      "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcAttribute", "ec2:DescribeVpcs",
      "ec2:RevokeSecurityGroupEgress", "ec2:RevokeSecurityGroupIngress",
    ]
    resources = ["*"]
  }

  # Redshift Serverless managed admin password secrets are named redshift!<namespace>-admin
  statement {
    sid    = "RedshiftManagedAdminSecrets"
    effect = "Allow"
    actions = [
      "secretsmanager:CreateSecret", "secretsmanager:DeleteSecret", "secretsmanager:DescribeSecret",
      "secretsmanager:RotateSecret", "secretsmanager:TagResource",
    ]
    resources = ["${local.arn_prefix}:secretsmanager:${var.region}:${var.account_id}:secret:redshift!${var.name_prefix}-*"]
  }
}
