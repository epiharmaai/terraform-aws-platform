# Architecture and decisions

## Topology

~~~text
 Internet / approved client CIDRs
       | TCP 80 redirect / TCP 443 TLS 1.2+
       v
 +----------- VPC, two or three named Availability Zones -----------+
 | public edge subnets   ALB [edge security group]   IGW             |
 |                               | SG -> SG TCP 8080    ^            |
 | private app subnets   ECS Fargate [app SG]       AZ NAT(s)         |
 |                            |                 app route 443       |
 |                            |                 S3 gateway route   |
 |                       SG -> SG TCP 5432                   |       |
 | isolated data subnets PostgreSQL [db SG]                 |       |
 |                       local route only                   |       |
 +----------------------------------------------------------|-------+
                 CloudWatch logs/alarm   KMS <--> private S3 artifacts
~~~

- **Edge:** only configured IPv4 CIDRs on ALB listener ports. HTTP redirects; HTTPS uses a caller-supplied same-region/account ACM certificate. ALB-to-task is HTTP inside a security-group boundary, so this is not end-to-end TLS. No SSH, publicly assigned ECS task IP, ECS Exec, or default ingress to RDS.
- **Application:** Fargate in private subnets uses an IP target group and /healthz. Non-root UID/GID, read-only root filesystem and dropped Linux capabilities constrain the hypothetical workload. Deployment circuit breaker and a target health alarm offer separate controls; the latter has no notification destination and treats missing samples as not breaching, so it alone is not an outage detector. CPU and memory are fixed deliberate defaults.
- **Data:** RDS PostgreSQL 16 requests KMS, automatic backups and an RDS-managed master secret, and forces TLS via the parameter group. The S3 bucket activates versioning, account-ownership semantics, KMS-by-default, all four public access blocks, and policies denying insecure transport or an explicitly non-KMS encryption algorithm. The source policy does not validate the identity of an explicitly supplied alternative KMS key; task IAM grants only the declared KMS key through S3 for this bucket. Bucket keys reduce KMS requests and are part of the task IAM encryption-context contract.
- **Credentials:** the root manages neither a DB password nor an AWS credential. PGHOST and PGSSLMODE=verify-full describe a connection contract only. The image must contain the trusted RDS CA, listen on 8080, implement /healthz, and tolerate a read-only root filesystem. A separate, authorized bootstrap process must create a limited database role and supply its rotated credentials; this task role does not read the master secret or include any DB credential delivery. Provisioning RDS with a master secret does not bootstrap the application.
- **Egress:** the S3 gateway endpoint routes app traffic privately; NAT handles AWS public endpoints such as logs/ECR and permits HTTPS egress. This is port control, not destination allowlisting or exfiltration prevention. The execution role can fetch the exact ECR repo and write its own app streams; token retrieval is AWS resource-star-only. The task role can touch app-prefix objects and invoke KMS through S3 for this bucket. Neither is the infrastructure deployment role.
- **Monitoring:** application logs retain 30 days or 90 in production. RDS publishes engine/upgrade logs, whose retention is not set by this stack. ECS Container Insights is enabled when desired task count exceeds one. A production rollout would add ALB access logs, alarms on missing/low healthy targets and 5xx, routing to on-call, log lifecycle for RDS, and runtime failure exercises.

## ADRs

| Decision | Alternative and failure mode | What verifies it / limits |
|---|---|---|
| ECS/Fargate + ALB + RDS | EKS shifts cost and day-two work to an extra control plane; per-task startup, ALB readiness, and DB recovery still matter with ECS. | Native configuration mock checks and schema; neither AWS accepts nor executes this in CI. |
| Separate network, data and service modules | One large root would hide dependency directions; excessively small modules make refactors harder. Data and service inputs are injected; readiness dependencies are explicit only where subnet/SG identity is insufficient. | Root/module schema and mocked composition. AWS eventual consistency is unknown. |
| Stable AZ names + explicit subnet indices in for_each | List index identity silently moves on reorder. A stable key whose slot **changes** is still a CIDR replacement; never renumber deployed slots in place. Account-specific AZ letter mapping must be checked before multi-account AZ alignment. | Native mocks exercise noncontiguous slots and reject duplicates and /24. Four added CIDR bits preserve at least /27 subnet size; keep capacity headroom beyond the ALB's minimum. |
| Single NAT outside prod; per-AZ in prod | Single NAT costs less at idle but loses app egress if its AZ/NAT fails and can add cross-AZ data transfer. Per-AZ NAT cuts that dependency, costs more and does not guarantee application failover. | Native mocks check NAT count; no AZ outage simulation in AWS. |
| Each environment has its own backend key and approved account | CLI workspaces alone do not provide IAM isolation; three cloned roots can drift. Same root is reused with explicit profiles and distinct S3 bucket/key/account pairing. Bootstrap state is separate. | Profile examples and backend templates reviewed; remote S3 state and lock operation not tested here. |
| Separate edge and DB TLS; app traffic remains private HTTP | End-to-end encryption adds certificate rotation and connection changes. Private HTTP is an explicit limitation, not suitable where internal transport encryption is mandatory. | Listener contract and DB parameter source; no live handshake evidence. |
| Retain data on unsafe changes | S3 force-delete is off; protected RDS profiles require an intentional protection change, then an independently approved final snapshot. Snapshots can collide on the fixed identifier during repeated teardown attempts; change its approved name after diagnosing. | JSON gate rejects deletes/replacements, including create-before-destroy; no future exception bypass token is supplied. |
| Three verification tiers | Mock checks can catch wiring and plan-known booleans but do not validate AWS behavior. Mock outputs must not substitute for production plans. | Formatter/schema, native plan mocks and separate policy fixtures/built-in plan; runtime belongs to a separately approved isolated exercise. |

## Cost and failure-domain notes

Major fixed costs: each NAT Gateway's hourly charge, ALB hours/capacity units, RDS instance/storage (and Multi-AZ standby), ECS vCPU/memory, and per-key KMS charges. Variable exposure: NAT processing and cross-AZ transfer, ALB traffic, S3 requests/retained versions, KMS requests, backups and logs/Container Insights. An S3 gateway endpoint avoids NAT processing when routing those requests. Lower dev sizing and single NAT control costs but are not production equivalents. No quote is estimated without chosen traffic, region pricing and retention assumptions.

The reference only spans one region and the configured AZs. It lacks cross-region backup/recovery, audited DNS failover, measured RTO/RPO, pooled DB connections, DNS ownership, third-party access review, and a live load/failover exercise. Platform operates state/edge/network; the app team owns image and readiness; data operations owns restore and user bootstrap; security reviews IAM/KMS and release boundaries.

Official semantics: [Terraform provider mocking](https://developer.hashicorp.com/terraform/language/tests/mocking), [S3 state backend](https://developer.hashicorp.com/terraform/language/backend/s3), [ALB requirements](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/application-load-balancers.html).
