package test

import (
	"os"
	"testing"
)

// requireLiveInputs skips a plan test unless the TF_VAR_ environment variables naming real AWS
// resources are set. With REQUIRE_LIVE_INPUTS=true (CI) a missing input fails the test instead, so
// CI cannot pass without planning the examples.
func requireLiveInputs(t *testing.T, names ...string) {
	t.Helper()
	for _, n := range names {
		if os.Getenv("TF_VAR_"+n) != "" {
			continue
		}
		if os.Getenv("REQUIRE_LIVE_INPUTS") == "true" {
			t.Fatalf("TF_VAR_%s not set; plan tests need real AWS resource IDs (REQUIRE_LIVE_INPUTS=true)", n)
		}
		t.Skipf("TF_VAR_%s not set; plan tests need real AWS resource IDs", n)
	}
}

// forbiddenBlueprintAddresses are blueprint configurations that must never be planned (FR-010)
var forbiddenBlueprintAddresses = []string{
	`aws_datazone_environment_blueprint_configuration.this["DataLake"]`,
	`aws_datazone_environment_blueprint_configuration.this["LakehouseCatalog"]`,
	`aws_datazone_environment_blueprint_configuration.this["RedshiftServerless"]`,
}
