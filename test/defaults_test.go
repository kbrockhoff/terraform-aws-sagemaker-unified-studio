package test

import (
	"testing"

	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/assert"
)

func TestTerraformDefaultsExample(t *testing.T) {
	t.Parallel()
	requireLiveInputs(t, "vpc_id", "identity_center_instance_arn")

	terraformOptions := getBaseTerraformOptions("../examples/defaults")
	terraformOptions.Vars = map[string]interface{}{
		"name_prefix": generateTestNamePrefix("def"),
	}

	terraform.Init(t, terraformOptions)
	planOutput := terraform.Plan(t, terraformOptions)

	// Domain, key, bucket and Tooling
	assert.Contains(t, planOutput, "module.main.awscc_datazone_domain.main[0]")
	assert.Contains(t, planOutput, "module.main.aws_kms_key.main[0]")
	assert.Contains(t, planOutput, "module.main.aws_s3_bucket.domain[0]")
	assert.Contains(t, planOutput, `module.main.aws_datazone_environment_blueprint_configuration.this["Tooling"]`)

	// Domain-level projects are on by default (FR-006, FR-007)
	assert.Contains(t, planOutput, "module.main.awscc_datazone_project.admin[0]")
	assert.Contains(t, planOutput, "module.main.awscc_datazone_project.model_governance[0]")

	// Default profiles: All capabilities and SQL analytics, not Generative AI (FR-009)
	assert.Contains(t, planOutput, `module.main.awscc_datazone_project_profile.this["All capabilities"]`)
	assert.Contains(t, planOutput, `module.main.awscc_datazone_project_profile.this["SQL analytics"]`)
	assert.NotContains(t, planOutput, `module.main.awscc_datazone_project_profile.this["Generative AI"]`)

	// No generative AI resources by default (FR-012)
	assert.NotContains(t, planOutput, "aws_bedrock_inference_profile")
	assert.NotContains(t, planOutput, "aws_ssm_parameter.q_enabled")

	// Never project-owned data blueprints (FR-010) or lakehouse permissions (FR-016)
	for _, addr := range forbiddenBlueprintAddresses {
		assert.NotContains(t, planOutput, addr)
	}
	assert.NotContains(t, planOutput, "aws_lakeformation_")

	// Alarms are off below Production
	assert.NotContains(t, planOutput, "aws_sns_topic.alarms")
	assert.NotContains(t, planOutput, "aws_cloudwatch_event_rule.alarms")
}
