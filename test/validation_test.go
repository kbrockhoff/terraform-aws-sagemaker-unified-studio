package test

import (
	"strings"
	"testing"

	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/assert"
)

// Each case must fail at plan time with the given message fragment.
func TestPlanTimeValidation(t *testing.T) {
	t.Parallel()

	cases := map[string]struct {
		vars    map[string]interface{}
		message string
	}{
		"no profiles enabled": {
			vars: map[string]interface{}{
				"root":            true,
				"profiles_config": map[string]interface{}{"all_capabilities": false, "sql_analytics": false},
			},
			message: "At least one of profiles_config",
		},
		"generative ai profile without genai": {
			vars: map[string]interface{}{
				"root":            true,
				"profiles_config": map[string]interface{}{"generative_ai": true},
			},
			message: "profiles_config.generative_ai requires genai_config.enabled",
		},
		"model governance off with genai on": {
			vars: map[string]interface{}{
				"root":                   true,
				"genai_config":           map[string]interface{}{"enabled": true, "foundation_model_ids": []string{"anthropic.claude-3-haiku-20240307-v1:0"}},
				"domain_projects_config": map[string]interface{}{"model_governance_enabled": false},
			},
			message: "model_governance_enabled cannot be false",
		},
		"project profile outside the three": {
			vars:    map[string]interface{}{"project_profile": "Custom profile"},
			message: "profile must be one of",
		},
		"project profile not enabled in domain": {
			vars:    map[string]interface{}{"project_profile": "Generative AI"},
			message: "The profile is not enabled in this domain",
		},
		"only workgroup of external pair": {
			vars:    map[string]interface{}{"data_access_config": map[string]interface{}{"athena_workgroup_name": "wg"}},
			message: "must be supplied together",
		},
		"external pair and project data lake": {
			vars: map[string]interface{}{
				"data_access_config": map[string]interface{}{"athena_workgroup_name": "wg", "role_arn": "arn:aws:iam::123456789012:role/r"},
				"data_lake_config":   map[string]interface{}{"create": true, "owner": "team@example.com"},
			},
			message: "not both",
		},
	}

	// Subtests share the fixture directory, so they run sequentially after one init
	terraform.Init(t, &terraform.Options{TerraformDir: "fixtures/validation", NoColor: true})

	for name, tc := range cases {
		t.Run(name, func(t *testing.T) {
			opts := &terraform.Options{
				TerraformDir: "fixtures/validation",
				NoColor:      true,
				Vars:         tc.vars,
			}
			_, err := terraform.PlanE(t, opts)
			assert.Error(t, err)
			if err != nil {
				// Terraform wraps long messages; compare with whitespace collapsed
				assert.Contains(t, strings.Join(strings.Fields(err.Error()), " "), tc.message)
			}
		})
	}
}
