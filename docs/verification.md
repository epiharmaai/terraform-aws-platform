# Terraform portfolio verification

**Verified on 2026-12-09.** The projects use separate root configurations and trust boundaries. This repository defines an AWS platform and validates it without AWS access. The companion lab tests the real Terraform lifecycle against temporary Docker objects; it does not provision AWS.

| Project / revision | Hosted verification | Evidence | Linux runner time |
|---|---|---|---:|
| AWS reference, `f8db76f` | [AWS Actions run](https://github.com/epiharmaai/terraform-aws-platform/actions/runs/48385695212) | Locked provider initialized, configuration valid, **6/6 native mock plans**, **13/13 policy tests**, sanitized report | 21 s |
| Lifecycle, `abffb67` | [Docker Actions run](https://github.com/epiharmaai/terraform-lifecycle-lab/actions/runs/48384656537) | **8/8 live scenarios**, 84 sanitized observations, no remaining lease-owned containers, networks or volumes | 2 min 33 s |

## Architecture and ownership

[Root composition](../main.tf) connects [network](../modules/network/main.tf), [data](../modules/data/main.tf) and [service](../modules/service/main.tf) modules. Public ALB terminates TLS; tasks have no public IP; the database lives in isolated subnets. Dev, staging and production choose their own profiles and state keys, without using Terraform workspaces as an access boundary. ECS rather than EKS limits operational overhead for this one workload. The S3 backend, ACM certificate, ECR image and application database-role bootstrap are deployment prerequisites, not resources proven by this portfolio.

The companion [Terraform Lifecycle Lab](https://github.com/epiharmaai/terraform-lifecycle-lab) independently exercises convergence, update versus replacement, drift, non-destructive refactor, import, state migration and restore, lock contention, partial apply recovery, and destroy. It checks actual Docker identities and retained volume data, not only plan text. See its [proof matrix](https://github.com/epiharmaai/terraform-lifecycle-lab/blob/main/docs/terraform-competency-matrix.md) for individual assertions.

## Verification boundaries and debugging

- **AWS:** schema and native mocked planning passed. JSON policy rejects the supplied insecure profiles and destructive plans; it is not a full IAM evaluator and does not prove effective permissions, routing or workload health in AWS. Production RDS deletion protection and backup configuration were asserted in mocks; backup restore was not performed. Private ALB-to-task traffic is HTTP in this design.
- **Terraform state:** real local-backend path migration, concurrent-process lock rejection and recovery were observed in the Docker lab. S3 remote locking, cross-account IAM, production backup and disaster recovery remain documented only; no cloud credentials or infrastructure were used.
- **Corrected before publishing:** independent review caught an ALB subnet-size floor and a cleanup fallback that could be skipped on timeout. Both were corrected. The scratch provider listener was not usable in the restricted environment; hosted schema, mocks and live Docker completed on the first submitted runs. No hosted failure or fix was fabricated.
- **Artifacts:** only sanitized JSON, test names and status are retained; no binary plans, Terraform state or deployed credentials. Evidence: [AWS artifact](https://github.com/epiharmaai/terraform-aws-platform/actions/runs/48385695212/artifacts/16326557326), [lifecycle artifact](https://github.com/epiharmaai/terraform-lifecycle-lab/actions/runs/48384656537/artifacts/16326376897). GitHub retention is seven days; rerun to regenerate them.

## Verdicts

| Area | Verdict |
|---|---|
| Implementation, architecture and module engineering | Reproducible reference implementation with typed contracts, environment profiles and narrow module boundaries. |
| State management and infrastructure lifecycle | Runtime verified in local Docker lab; remote AWS backend unexercised. |
| Cloud infrastructure static/design verification | Schema, native mocks and plan-policy fixtures passed. |
| Cloud infrastructure runtime and effective security | Not verified; no AWS calls or resources. |
| Security and reproducibility | Selected network, encryption and change controls tested; pinned CLI, providers, Actions and fixture image. Not a comprehensive security audit. |
| Portfolio readiness | Ready for review in existing private repositories. |
| Production readiness | Not claimed. Requires a separate approved AWS account, credentials, service integration, threat review and operational recovery exercises. |

Observed Linux runner time total: **2 min 54 s** of the 120-minute task cap; both runs used standard included compute. Quota before execution: $0.33 used of $12.00 included. No persistent resources, paid services or repository access changes. Public visibility and any license still require approval.

**Review order:** read the module/state decisions; inspect one allowed profile and one rejected policy fixture; replay lifecycle cases B, D, F and G before running all A–H. For an interview, explain which identity survives each change, which layer can verify it, and why a mocked cloud plan is not a live deployment.
