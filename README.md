# AWS AI Platform IaC & Eval-Gated CI/CD (Terraform + ECS Fargate + OIDC)

Production-hardened AWS Terraform infrastructure and passwordless GitHub Actions OIDC release pipeline designed to deploy containerized AI backend services ([llm-reliability-gateway](https://github.com/TrebaDripat/llm-reliability-gateway) and [hybrid-search-benchmark](https://github.com/TrebaDripat/hybrid-search-benchmark)) onto **AWS ECS Fargate**, **ECR**, **Application Load Balancer**, **RDS PostgreSQL 16 (`pgvector`-compatible)**, **ElastiCache Redis 7**, **Secrets Manager**, and **CloudWatch Alarms**.

## Architecture

```mermaid
flowchart TB
    GH[GitHub Actions CI/CD<br/>Eval & Benchmark Gate] -->|OIDC AssumeRole<br/>Zero Static AWS Keys| ECR[Amazon ECR<br/>Immutable SHA Tags<br/>Scan-on-Push]
    GH -->|Rolling Deploy| ECS_GW

    USER[Client Traffic] -->|HTTPS 443 / TLS 1.3| ALB[Public ALB<br/>Public Subnets AZ-a/b]
    ALB -->|Path: /* :3000| ECS_GW[ECS Fargate<br/>llm-reliability-gateway<br/>Private App Subnets]
    ALB -->|Path: /v1/search :8000| ECS_SRCH[ECS Fargate<br/>hybrid-search-benchmark<br/>Private App Subnets]

    ECS_GW -->|:5432 SG-only| RDS[(RDS PostgreSQL 16<br/>Encrypted, Private Data Subnets)]
    ECS_SRCH -->|:5432 SG-only| RDS
    ECS_GW -->|:6379 TLS SG-only| REDIS[(ElastiCache Redis 7<br/>TLS + At-Rest Encryption)]

    SM[AWS Secrets Manager<br/>API Keys & DB URLs] -. ARN Injection .-> ECS_GW
    SM -. ARN Injection .-> ECS_SRCH
    ECS_GW -->|awslogs| CW[CloudWatch Logs & Alarms<br/>5xx / p95 Latency / CPU]
    ECS_SRCH -->|awslogs| CW
```

## Security & Reliability Invariants

- **Three-tier VPC isolation (`terraform/network.tf`):** Public subnets hold only the ALB and NAT Gateway; ECS Fargate tasks run in private app subnets (`assign_public_ip = false`); RDS PostgreSQL and ElastiCache Redis sit in isolated data subnets with zero internet route and zero `0.0.0.0/0` ingress.
- **Zero static AWS keys in CI (`terraform/iam_oidc.tf`):** GitHub Actions authenticates via AWS IAM OIDC (`sts:AssumeRoleWithWebIdentity`) restricted strictly to `repo:<owner/repo>:ref:refs/heads/main`, scoped to ECR push and ECS service update permissions.
- **Immutable image provenance (`terraform/ecr_ecs.tf`):** Both ECR repositories enforce `image_tag_mutability = "IMMUTABLE"`, `scan_on_push = true`, and explicit Git SHA tags (Terraform variable validation rejects `"latest"`).
- **Automated rollback on bad releases (`terraform/ecr_ecs.tf`):** Both ECS services enable `deployment_circuit_breaker { enable = true, rollback = true }` paired with `/health` target-group probes.
- **Secrets hygiene (`terraform/data_stores.tf`):** LLM provider keys (`ANTHROPIC_API_KEY`, `OPENAI_API_KEY`), `DATABASE_URL`, and Redis AUTH tokens are injected from Secrets Manager ARNs at task launch and never stored in Git, task env vars, or `.tfvars`.
- **Eval-gated delivery (`.github/workflows/deploy-ecs-eval-gate.yml`):** Deployment job explicitly depends on `eval-and-security-gate` so regressions in tests, benchmark metrics, or IaC security invariants block rollout before Docker build or ECR push.

## Cost-Aware Staging vs Production Profiles

| Setting | `envs/staging.tfvars.example` | `envs/prod.tfvars.example` |
|---|---|---|
| Gateway Fargate tasks | 1x (`512 CPU / 1024 MiB`) | 2x (`1024 CPU / 2048 MiB`) |
| Hybrid Search Fargate tasks | 1x (`1024 CPU / 2048 MiB`) | 2x (`2048 CPU / 4096 MiB`) |
| RDS PostgreSQL 16 | `db.t4g.micro`, Single-AZ, 3d backups | `db.t4g.small`, Multi-AZ, 14d backups, deletion protection |
| ElastiCache Redis 7 | `cache.t4g.micro` (1 node) | `cache.t4g.small` (2 nodes, auto-failover) |
| CloudWatch Log retention | 14 days | 90 days |

## Verification & Honest Scope Boundaries

- **Verified locally (`tests/test_iac_invariants.py`):** Automated `pytest` suite validates HCL delimiter balance across all `.tf` files, confirms every `var.*` reference is declared, enforces zero hardcoded secrets or `:latest` tags, verifies private SG isolation, RDS/Redis encryption, ECR immutability, ECS rollback circuit breakers, OIDC branch scoping, and valid GitHub Actions YAML.
- **CI validation (`.github/workflows/terraform-ci.yml`):** Configured to run `terraform fmt -check`, `terraform init -backend=false`, `terraform validate`, and Trivy `HIGH/CRITICAL` IaC misconfiguration checks on every PR.
- **Scope boundary (not live-applied):** This repository is a verified IaC blueprint and CI/CD reference architecture; `terraform apply` was intentionally **not** executed against a live AWS account during local build to avoid cloud charges.

## Usage (When Deploying to Your Own AWS Account)

```powershell
# 1. Run local static IaC & workflow invariant verification
uv venv .venv --python 3.13
uv pip install --python .venv\Scripts\python.exe pytest pyyaml
.venv\Scripts\python.exe -m pytest -v

# 2. Validate & plan against your AWS account (requires Terraform >= 1.9 and AWS CLI auth)
cd terraform
terraform init -backend=false
terraform validate
terraform plan -var-file="envs/staging.tfvars.example"
```
