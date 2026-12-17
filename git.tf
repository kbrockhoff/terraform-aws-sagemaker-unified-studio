# ----
# Optional Git source connection (FR-014)
# ----

locals {
  git_enabled        = var.enabled && var.git_config.enabled
  git_self_managed   = contains(["GitHubEnterpriseServer", "GitLabSelfManaged"], var.git_config.provider_type)
  git_connection_arn = local.git_enabled ? aws_codeconnections_connection.git[0].arn : ""
}

resource "aws_codeconnections_host" "git" {
  count = local.git_enabled && local.git_self_managed ? 1 : 0

  name              = "${local.name_prefix}-sus-git"
  provider_type     = var.git_config.provider_type
  provider_endpoint = var.git_config.host_url

  tags = local.common_tags
}

# Requires a one-time handshake in the console (PENDING until completed)
resource "aws_codeconnections_connection" "git" {
  count = local.git_enabled ? 1 : 0

  name          = "${local.name_prefix}-sus-git"
  provider_type = local.git_self_managed ? null : var.git_config.provider_type
  host_arn      = local.git_self_managed ? aws_codeconnections_host.git[0].arn : null

  # Makes the connection available to every project in the domain
  tags = merge(local.common_tags, {
    for-use-with-all-datazone-projects = "true"
  })
}
