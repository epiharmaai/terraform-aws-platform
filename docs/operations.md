# Operations and technical walkthrough

## Current permission boundary

Do not deploy the examples. They deliberately name synthetic accounts, a fictional image digest and certificate, and a nonexistent backend. CI runs in plan-mock mode, with no AWS secret, AWS session, OIDC request permission, or real backend initialization. No Terraform state, plan, test workspace or credential file is uploaded. A provider binary downloaded from the registry is not an AWS service call.

## A future, separately approved delivery

1. Have platform/security select isolated accounts and approved region, bootstrap versioned state buckets with public-block, KMS, TLS enforcement, narrow access and retention in a **different** root/state. Use S3 lockfiles. Restrict role access to the exact state object and corresponding lock; the lock object needs delete permission, the state need not. Check bucket ownership and KMS policy. Do not copy a live backend key to a test root.
2. Select exactly one environment and job identity, verify the AWS account and role, bind GitHub OIDC trust to the required audience (sts.amazonaws.com) and exact repo environment subject, and independently protect that environment/refs. Separate plan and apply permissions where provider refresh APIs allow. Do not grant platform operations to task roles. Do not add standing AWS secrets.
3. Review proposed change, generated graph and dependency lock diff. For a separately authorized deployment, authenticate with short-lived credentials and create a reviewed saved plan with the intended backend and profile. Save it only to trusted, encrypted, short-lived storage. Binary plans and full JSON can contain sensitive values: the sensitive attribute affects rendering, not storage.
4. Evaluate plan JSON with **python3 -m scripts.plan_policy /path/to/private-plan.json** in the same restricted job, keep findings but not raw plan JSON. A policy pass is not approval; inspect unknown IAM/ingress findings and effective IAM, quotas, subnet capacity and proposed effect. Any deletion/replacement is rejected; use a separate reviewed migration/runbook instead of bypassing or dropping the check.
5. Apply only the reviewed immutable plan against the same state serial, configuration, tool/provider version and expected account. If it is stale or identity/environment has changed, refresh, replan and seek review again. Then verify service health, encryption/role outcomes, monitoring, data backups, remaining drift and state.

## Failure and migration drill

- **Lock contention:** stop concurrent writers and wait/confirm current operation. Never force-unlock another active run; reserve lock removal for a stale lock confirmed by state owner. In migrate: backup, record lineage/serial, schedule quiet time, run Terraform init with migrate-state, verify identities and no-op, then retire previous access. Backend setup is not inferred by apply.
- **Failed deploy:** ECS circuit breaker can roll back a failed deployment, not state or database migrations. Get rollout events and target reason, check image digest, task execution policy, app port/root filesystem/health contract and NAT reachability. If Terraform committed part of an apply, refresh and replan against observed resources; do not assume undo or blindly replay.
- **Unexpected replacement:** inspect provider forced-new options and replace paths. When only Terraform addresses change, prefer a reviewed committed moved block; verify no AWS recreate and matching physical identity after an authorized migration. Never change AZ slot IDs casually.
- **Import/ownership:** establish authorization and exclusive state ownership, prepare exact destination config, capture current identity and state backup, verify a declarative import plan proposes no recreation, apply only if approved, then check no-op. A removed block with destroy=false unmanages a resource, not deletes it. Restore management with approved import, not blind state push.
- **State recovery:** treat state versions and backup artifacts as credentials-equivalent. A version restore is not a resource restore. Confirm source lineage/serial with lock ownership, first reconcile physical resources and all dependent permissions, and rehearse in isolation. For RDS, restore snapshots/point-in-time to a fresh DB and validate app/data compatibility before approved cutover.
- **Drift:** compare ordinary refresh-plus-plan (propose convergence) with refresh-only (record observed state without reconciling settings). Avoid permanent broad ignore_changes; explicitly assign ownership for any field another controller owns.

## Plan gate boundary

Cloud-specific fixtures are synthetic Terraform JSON; the built-in plan check uses actual Terraform show -json without AWS. The gate rejects deletion and both replacement orderings, wrong region/type, selected insecure or unknown flags, missing tags, public ECS IP, open non-edge ingress, and broad IAM action wildcards or literal Resource * grants other than ECR token retrieval. Known edge target IDs must match; unknown IDs and unresolved IAM JSON raise manual-review findings. It is not a complete IAM policy evaluator: it does not resolve ARN wildcard breadth, explicit denies, KMS/resource policy/SCP effects, quotas, service state or runtime reachability.

## Interview study sequence

1. Trace ALB ingress, NAT/app egress and RDS ingress: which dependencies are implied by IDs vs explicitly expressing readiness?
2. Change only a named profile's AZ order vs change its numeric slot. Explain why for_each needs known keys while unknown subnet IDs can flow as values, and what replacement an AWS plan might show.
3. Read native mock assertions and one policy mutation. Explain what provider schema and mocks establish, why this AWS design remains unverified against the service, and where the independent lab provides runtime evidence.
4. Walk through backend bootstrapping, state identity/lineage, stale plan protection, and an incident where infrastructure changed mid-apply.
5. Explain the cost/failure tradeoff of one NAT or per-AZ NAT and the security tradeoff of port-only egress vs VPC endpoints and controlled outbound proxy.
