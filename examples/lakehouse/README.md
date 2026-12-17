# Lakehouse Example

Connects a SageMaker Unified Studio domain to a lakehouse built with `kbrockhoff/lakehouse/aws`.

## Deployment order

1. `modules/integration-roles`: creates the domain and blueprint roles, named from `name_prefix`.
2. `kbrockhoff/lakehouse/aws`: set `studio_config.integration_principal_arns` to
   `lakehouse_integration_principal_arns` from step 1, and grant each external project
   data-access role reader or writer access on its tenant.
3. The root module: pass step 1's `iam_config` output and the lakehouse outputs as `lakehouse_config`.
4. `modules/project` for each project: pass the tenant Athena workgroup and data-access role as
   `data_access_config`.

Then, for each project, the external role's owner adds the project's `project_id` output to the
role's trust policy (below). The ID exists only after step 4.

No step re-applies an earlier module. This example plans steps 1, 3 and 4 together and takes the
lakehouse outputs (step 2) as variables.

## External data-access role trust

The project's workspace roles assume the external data-access role. Its trust policy needs:

```json
{
  "Effect": "Allow",
  "Principal": { "AWS": "arn:aws:iam::<account-id>:root" },
  "Action": ["sts:AssumeRole", "sts:TagSession", "sts:SetSourceIdentity"],
  "Condition": { "StringEquals": { "aws:PrincipalTag/AmazonDataZoneProject": "<project-id>" } }
}
```

plus a statement allowing `datazone.amazonaws.com` (`sts:AssumeRole`, `sts:TagSession`,
`sts:SetContext`) with `aws:SourceAccount` set to the account ID.
