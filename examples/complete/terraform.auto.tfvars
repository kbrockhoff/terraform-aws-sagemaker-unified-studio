enabled     = true
name_prefix = "complete-ex"
tags = {
  "Environment" = "Production"
  "Example"     = "complete"
}
data_tags = {
  "DataClassification" = "Confidential"
}
environment_type = "Production"
cost_estimation_config = {
  enabled = true
}
networktags_name = "NetworkTags"
alarms_config = {
  enabled          = true
  create_sns_topic = true
  sns_topic_arn    = ""
}
# Account-specific inputs (vpc_id, identity_center_instance_arn, ...) come from TF_VAR_ environment
# variables or -var flags; values here would override TF_VAR_ settings.
