# Terraform AWS Platform

An AWS reference architecture for a small multi-AZ application. An internet-facing HTTPS ALB fronts ECS Fargate tasks in private subnets. PostgreSQL uses isolated subnets, encryption, physical backups, and an AWS-managed master secret; application objects live in a private, versioned KMS-encrypted S3 bucket. No AWS infrastructure is provisioned or contacted by the validation workflow.

| Start here | What you will see |
|---|---|
| [Architecture and decisions](docs/architecture.md) | Network and trust boundaries, failure modes, state isolation, cost drivers |
| [Operations and interview guide](docs/operations.md) | Reviewed plans, credential boundaries, migrations, incident recovery |
| [Competency and evidence matrix](docs/terraform-competency-matrix.md) | Implementation, verification, and out-of-scope claims |
| [Validation workflow](.github/workflows/validate.yml) | Pinned CLI/provider, schema, native mock plans, plan-policy tests and sanitized artifacts |
| [Profiles](environments/) | Explicit dev, stage and production inputs plus distinct partial backend templates |

## Reproduce the credentialless path

Use Terraform **1.14.6** and Python 3.11+. CI pins the official Linux amd64 distribution hash. The root locks AWS provider **6.34.0**; module constraints intentionally allow compatible minor releases, resolved by the consumer's lock.

~~~bash
export TF_IN_AUTOMATION=true CHECKPOINT_DISABLE=1 AWS_EC2_METADATA_DISABLED=true
export AWS_SHARED_CREDENTIALS_FILE=/dev/null AWS_CONFIG_FILE=/dev/null
terraform fmt -check -recursive
terraform init -backend=false -lockfile=readonly -input=false
terraform validate
terraform test
python3 -m unittest discover -s tests -p test_plan_policy.py -v
bash scripts/check-plan-format.sh
~~~

Native tests use a mocked AWS provider and explicit plan mode. The plan-format check creates a fresh temporary root, plans one Terraform built-in resource, runs the policy against genuine show -json output, and deletes the temporary files. Neither path uses a live backend nor applies a resource.

## Repository boundaries

This repository demonstrates an AWS design and credentialless checks. The independent [Terraform Lifecycle Lab](https://github.com/epiharmaai/terraform-lifecycle-lab) exercises apply, drift, refactoring, state and cleanup on temporary runner-local infrastructure. Splitting them keeps credentials, state, providers, execution paths and evidence claims separate. A separate module registry is not needed: the modules are reusable but share one architecture and release cadence.

Production-oriented controls are not evidence of production readiness. An image, a matching ACM certificate/DNS record, account-specific IAM deployment roles, an independently bootstrapped backend, and a least-privilege application DB role/credential are external contracts. AWS deployment behavior, application traffic, actual availability, cost, and recovery were not tested.
