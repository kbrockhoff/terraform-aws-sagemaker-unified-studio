package test

import (
	"testing"

	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/assert"
)

func TestTerraformLakehouseExample(t *testing.T) {
	t.Parallel()
	requireLiveInputs(t, "vpc_id", "identity_center_instance_arn",
		"tenant_athena_workgroup_name", "tenant_data_access_role_arn")

	terraformOptions := getBaseTerraformOptions("../examples/lakehouse")
	terraformOptions.Vars = map[string]interface{}{
		"name_prefix": generateTestNamePrefix("lh"),
	}

	terraform.Init(t, terraformOptions)
	planOutput := terraform.Plan(t, terraformOptions)

	// Integration roles exist outside the root module (FR-004)
	assert.Contains(t, planOutput, `module.integration_roles.aws_iam_role.this["provisioning"]`)
	assert.NotContains(t, planOutput, "module.main.module.integration_roles.aws_iam_role")

	// The project connects to the external workgroup and role without managing them (FR-021)
	assert.Contains(t, planOutput, "module.project.awscc_datazone_connection.athena[0]")
	assert.NotContains(t, planOutput, "module.project.aws_iam_role.data_access")
	assert.NotContains(t, planOutput, "module.project.module.tenant")
	assert.NotContains(t, planOutput, "aws_athena_workgroup")

	// The domain never changes lakehouse permissions (FR-016)
	assert.NotContains(t, planOutput, "aws_lakeformation_")
}
