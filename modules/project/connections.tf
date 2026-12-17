# ----
# Data platform connections (FR-021, FR-022, FR-023)
# ----

# Athena workgroup the project queries lakehouse tables through, accessed as the data-access role.
# The module never manages an external workgroup or role; it only references them.
resource "awscc_datazone_connection" "athena" {
  # Decided from configuration: the created role's ARN is unknown until apply
  count = local.data_lake_enabled || local.external_data_access ? 1 : 0

  domain_identifier  = local.ctx.domain_id
  project_identifier = local.project_id
  name               = "lakehouse-athena"
  description        = "Lakehouse tables through Athena workgroup ${local.athena_workgroup_name}"

  aws_location = {
    access_role    = local.data_access_role_arn
    aws_account_id = local.ctx.account_id
    aws_region     = local.ctx.region
  }

  props = {
    athena_properties = {
      workgroup_name = local.athena_workgroup_name
    }
  }
}

# Writes (INSERT, UPDATE, DELETE, MERGE) on S3 Tables cannot run in the tenant's SSE-KMS query
# workgroup, so the project-owned tenant also gets its DML workgroup and a second connection.
resource "awscc_datazone_connection" "athena_dml" {
  count = local.data_lake_enabled ? 1 : 0

  domain_identifier  = local.ctx.domain_id
  project_identifier = local.project_id
  name               = "lakehouse-athena-dml"
  description        = "Lakehouse table writes through Athena DML workgroup ${local.tenant_dml_workgroup_name}"

  aws_location = {
    access_role    = local.data_access_role_arn
    aws_account_id = local.ctx.account_id
    aws_region     = local.ctx.region
  }

  props = {
    athena_properties = {
      workgroup_name = local.tenant_dml_workgroup_name
    }
  }
}

locals {
  # Project-owned serverless warehouse takes precedence over the shared external one
  redshift_connection = local.redshift_serverless_enabled ? {
    kind           = "project"
    cluster_name   = null
    workgroup_name = aws_redshiftserverless_workgroup.this[0].workgroup_name
    host           = aws_redshiftserverless_workgroup.this[0].endpoint[0].address
    port           = aws_redshiftserverless_workgroup.this[0].port
    database_name  = var.redshift_config.database_name
    secret_arn     = aws_redshiftserverless_namespace.this[0].admin_password_secret_arn
    } : (local.shared_redshift != null ? {
      kind           = "shared"
      cluster_name   = local.shared_redshift.type == "cluster" ? local.shared_redshift.cluster_name : null
      workgroup_name = local.shared_redshift.type == "serverless" ? local.shared_redshift.workgroup_name : null
      host           = local.shared_redshift.host
      port           = local.shared_redshift.port
      database_name  = local.shared_redshift.database_name
      secret_arn     = local.shared_redshift.secret_arn
  } : null)
}

resource "awscc_datazone_connection" "redshift" {
  count = var.enabled && (local.redshift_serverless_enabled || local.shared_redshift != null) ? 1 : 0

  domain_identifier  = local.ctx.domain_id
  project_identifier = local.project_id
  name               = "redshift-${local.redshift_connection.kind}"
  description        = "Redshift ${local.redshift_connection.kind} warehouse"

  props = {
    redshift_properties = {
      database_name = local.redshift_connection.database_name
      host          = local.redshift_connection.host
      port          = local.redshift_connection.port
      storage = {
        cluster_name   = local.redshift_connection.cluster_name
        workgroup_name = local.redshift_connection.workgroup_name
      }
      credentials = {
        secret_arn = local.redshift_connection.secret_arn
      }
    }
  }
}
