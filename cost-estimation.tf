# ----
# Pricing Calculator
# ----

module "pricing" {
  source = "./modules/cost-estimation"

  providers = {
    aws = aws.pricing
  }

  enabled       = var.enabled && var.cost_estimation_config.enabled
  region        = local.region
  kms_key_count = var.enabled && var.encryption_config.create_kms_key ? 1 : 0
  # Alerting uses EventBridge rules on the default bus (no charge for management events), not
  # CloudWatch metrics or alarms. The domain itself, blueprints, profiles, projects and application
  # inference profiles have no standing charge; an empty tooling bucket costs nothing. The KMS key is
  # the only fixed cost; SNS notifications are usage-based.
  cloudwatch_metric_count = 0
  cloudwatch_alarm_count  = 0
}
