package test

import (
	"os"
	"testing"

	"github.com/gruntwork-io/terratest/modules/terraform"
	test_structure "github.com/gruntwork-io/terratest/modules/test-structure"
	"github.com/stretchr/testify/assert"
)

func TestTerraformCompleteExample(t *testing.T) {
	t.Parallel()
	requireLiveInputs(t, "vpc_id", "identity_center_instance_arn")

	terraformOptions := getBaseTerraformOptions(test_structure.CopyTerraformFolderToTemp(t, "..", "examples/complete"))
	terraformOptions.Vars = map[string]interface{}{
		"name_prefix": generateTestNamePrefix("comp"),
	}
	// Redshift Serverless needs subnets in three AZs; plan it only when such subnets are supplied
	redshiftServerless := os.Getenv("TF_VAR_project_redshift_subnet_ids") != ""
	if !redshiftServerless {
		terraformOptions.Vars["project_redshift_serverless"] = false
	}

	terraform.Init(t, terraformOptions)
	planOutput := terraform.Plan(t, terraformOptions)

	// Generative AI: profile, blueprints, inference profiles, Amazon Q (FR-012)
	assert.Contains(t, planOutput, `module.main.awscc_datazone_project_profile.this["Generative AI"]`)
	assert.Contains(t, planOutput, `module.main.aws_datazone_environment_blueprint_configuration.this["AmazonBedrockChatAgent"]`)
	assert.Contains(t, planOutput, "module.main.aws_bedrock_inference_profile.this")
	assert.Contains(t, planOutput, "module.main.aws_ssm_parameter.q_enabled[0]")

	// Git connection (FR-014) and Production alarms (FR-029)
	assert.Contains(t, planOutput, "module.main.aws_codeconnections_connection.git[0]")
	assert.Contains(t, planOutput, "module.main.aws_sns_topic.alarms[0]")
	assert.Contains(t, planOutput, `module.main.aws_cloudwatch_event_rule.alarms["domain-changes"]`)

	// Project with its own Redshift Serverless when three-AZ subnets are supplied (FR-023); no
	// project data lake (FR-021a)
	assert.Contains(t, planOutput, "module.project.awscc_datazone_project.this[0]")
	if redshiftServerless {
		assert.Contains(t, planOutput, "module.project.aws_redshiftserverless_workgroup.this[0]")
		assert.Contains(t, planOutput, "module.project.awscc_datazone_connection.redshift[0]")
	} else {
		assert.NotContains(t, planOutput, "aws_redshiftserverless_workgroup")
	}
	assert.NotContains(t, planOutput, "module.project.module.tenant")

	for _, addr := range forbiddenBlueprintAddresses {
		assert.NotContains(t, planOutput, addr)
	}
}

func TestEnabledFalse(t *testing.T) {
	t.Parallel()
	requireLiveInputs(t, "vpc_id", "identity_center_instance_arn")

	terraformOptions := getBaseTerraformOptions(test_structure.CopyTerraformFolderToTemp(t, "..", "examples/complete"))
	terraformOptions.Vars = map[string]interface{}{
		"enabled":     false,
		"name_prefix": generateTestNamePrefix("dis"),
	}

	terraform.Init(t, terraformOptions)
	planOutput := terraform.Plan(t, terraformOptions)

	// FR-033: nothing is created
	assert.NotContains(t, planOutput, "will be created")
}
