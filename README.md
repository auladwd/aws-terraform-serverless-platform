# Project 06: AWS Free Tier Cloud Platform (Terraform + Serverless + EC2 + GitHub Actions)

An industry-standard, **cost-guarded AWS Free Tier** cloud infrastructure and CI/CD project. Provisions a custom VPC, an IMDSv2-hardened Ubuntu 24.04 EC2 web tier managed keyless via **AWS Systems Manager (SSM)**, an encrypted **S3** artifact store, a **Serverless API** (API Gateway HTTP API v2 + Python 3.12 Lambda + DynamoDB), and optional **AWS Budgets** alerts — all automated with **modular Terraform** and **GitHub Actions** (CI validation, Trivy IaC scanning, and CD deployment).

---

## System Architecture

```mermaid
flowchart TB
    Dev([DevOps Engineer]) -->|git push| GHA[GitHub Actions\nCI: fmt, validate, unittest, Trivy]
    GHA -->|workflow_dispatch CD| AWS_API[AWS APIs]

    subgraph AWS ["AWS Free Tier Account (ap-southeast-2)"]
        subgraph VPC ["Custom VPC (10.0.0.0/16)"]
            IGW[Internet Gateway]
            subgraph PubSub ["Public Subnets (2 AZs)"]
                EC2["EC2 t2.micro (Ubuntu 24.04)\nNginx Dashboard + /health\nIMDSv2 + 8GB gp3 Encrypted"]
            end
            IGW --- PubSub
        end

        SSM[AWS SSM Session Manager\nKeyless Shell Access] -.->|No Port 22 Needed| EC2
        S3[(S3 Artifacts Bucket\nSSE-S3 AES256 + Versioning)] -->|IAM ReadOnly| EC2

        APIGW[API Gateway HTTP API v2\nGET /health, GET /status, POST /ping] --> LAM[Python 3.12 Lambda\n128MB + 7-day CW Logs]
        LAM -->|5 RCU / 5 WCU| DDB[(DynamoDB Table\nevents)]
        BUD[AWS Budgets Guardrail\n$5 Monthly Email Alert]
    end

    EC2 -->|Browser Fetch| APIGW
```

---

## AWS Free Tier Cost-Safety Design

Every component is intentionally scoped to stay within AWS Free Tier limits:

| Service | Configuration | Free Tier Quota / Cost Guard |
| --- | --- | --- |
| **EC2** | `t2.micro` (or `t3.micro`), 1 instance | 750 hrs/month (12-month Free Tier) |
| **EBS** | `8 GB gp3`, encrypted | 30 GB/month Free Tier |
| **VPC / IGW** | Custom VPC, 2 public subnets, IGW | Free (no NAT Gateway used; NAT costs ~\$32/mo) |
| **S3** | AES-256 encryption, 30-day noncurrent expiry | 5 GB storage Free Tier |
| **Lambda** | Python 3.12, 128 MB RAM | 1M requests/month Always Free |
| **API Gateway** | HTTP API v2 (`$default` stage, throttled) | 1M calls/month (12-month Free Tier) |
| **DynamoDB** | `PROVISIONED` (5 RCU / 5 WCU) | 25 GB + 25 RCU/WCU Always Free |
| **CloudWatch Logs** | 7-day retention on Lambda log group | 5 GB ingestion Always Free |
| **AWS Budgets** | Optional `$5` monthly cost alert | First 2 budgets Always Free |

---

## Project Structure

```text
06-aws-free-tier-cloud-platform/
├── .github/workflows/
│   ├── ci.yml                     # Python unit tests, Terraform fmt/validate, Trivy IaC scan
│   └── deploy.yml                 # Manual CD workflow (plan / apply / destroy) with smoke tests
├── app/lambda/
│   ├── handler.py                 # Serverless API (/health, /status, /ping -> DynamoDB)
│   └── test_handler.py            # Unit tests using unittest + MagicMock
├── terraform/
│   ├── main.tf                    # Root stack wiring all 5 modules
│   ├── providers.tf               # AWS ~> 5.60, Archive, Random + default tags
│   ├── variables.tf               # Validated inputs (Free Tier instance restriction)
│   ├── outputs.tf                 # Web URL, API URL, SSM command, S3 & DynamoDB outputs
│   ├── terraform.tfvars.example   # Template variables file
│   ├── environments/{dev,prod}.tfvars
│   └── modules/
│       ├── vpc/                   # VPC, 2 public subnets, IGW, route table, Security Group
│       ├── s3_artifacts/          # Encrypted versioned S3 bucket + lifecycle + manifest
│       ├── ec2_web/               # Ubuntu 24.04 AMI lookup, IMDSv2, SSM IAM role, Nginx UI
│       ├── serverless_api/        # DynamoDB, Python Lambda, HTTP API v2, 7-day CW Logs
│       └── billing_guardrail/     # Optional AWS Budgets alert
├── scripts/
│   ├── verify-aws.sh              # End-to-end verification of S3, API, DynamoDB & EC2
│   └── cost-check.sh              # Audits active EC2, EBS, EIPs & NAT Gateways
├── .trivyignore                   # Documented Free Tier exclusions (e.g. paid KMS CMKs)
├── .env.example
├── .gitignore
└── README.md
```

---

## Quick Start

### Prerequisites

* [AWS CLI v2](https://aws.amazon.com/cli/) configured (`aws configure`) with an IAM User/Role (avoid using your AWS Root account for daily work)
* [Terraform](https://developer.hashicorp.com/terraform/downloads) `>= 1.6.0`
* `git` and `curl` (plus `bash` / WSL on Windows for helper scripts)

### 1. Configure AWS CLI

```bash
aws configure
# Enter your IAM Access Key ID, Secret Access Key, default region (e.g., ap-southeast-2), and output (json)
aws sts get-caller-identity
```

### 2. Deploy with Terraform

```bash
git clone https://github.com/auladwd/aws-free-tier-cloud-platform.git
cd aws-free-tier-cloud-platform

cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# Optional: edit terraform/terraform.tfvars and set billing_alert_email = "you@example.com"

terraform -chdir=terraform init
terraform -chdir=terraform plan -var-file="environments/dev.tfvars"
terraform -chdir=terraform apply -auto-approve -var-file="environments/dev.tfvars"
```

### 3. Verify All Live AWS Services

From WSL / Git Bash / Linux:

```bash
chmod +x scripts/verify-aws.sh scripts/cost-check.sh
./scripts/verify-aws.sh
```

Or inspect Terraform outputs directly (works in PowerShell too):

```powershell
terraform -chdir=terraform output
```

Open `web_dashboard_url` in your browser to view the EC2 Nginx dashboard and trigger live `POST /ping` and `GET /status` calls against **API Gateway → Lambda → DynamoDB**.

### 4. Keyless Server Access via SSM Session Manager

Port 22 (SSH) is intentionally closed by default. Connect securely using AWS Systems Manager:

```bash
aws ssm start-session --target $(terraform -chdir=terraform output -raw ec2_instance_id) --region ap-southeast-2
```

*(Requires the AWS Session Manager Plugin for AWS CLI.)*

---

## GitHub Actions CI/CD Setup

1. **CI (`ci.yml`)** runs automatically on every push and pull request to `main` (no AWS credentials required):
   * Python `unittest` suite for `app/lambda/handler.py`
   * `terraform fmt -check -recursive` and `terraform validate`
   * Trivy IaC misconfiguration scan (`CRITICAL,HIGH`)
2. **CD (`deploy.yml`)** runs manually via **Actions → CD - Deploy or Destroy AWS Free Tier Stack → Run workflow**:
   * Add GitHub Repository Secrets:
     * **Recommended (OIDC):** `AWS_ROLE_TO_ASSUME`
     * **Or IAM Keys:** `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`
   * Optional Repository Variable: `AWS_REGION` (defaults to `ap-southeast-2`)
   * Choose `plan`, `apply`, or `destroy` for `dev` or `prod`.

> **Note on Terraform State in CD:** For multi-developer production use, configure an S3 remote backend in `terraform/providers.tf` so `deploy.yml` shares state across workflow runs.

---

## Cleanup (Prevent Unexpected Bills)

Always destroy lab resources when finished testing, and run the leak audit script:

```bash
terraform -chdir=terraform destroy -auto-approve -var-file="environments/dev.tfvars"
./scripts/cost-check.sh
```

---

## CV / Resume Summary

* *Architected and provisioned a cost-guarded AWS Free Tier cloud platform using modular Terraform (custom VPC, IMDSv2-hardened EC2 with SSM Session Manager, encrypted S3, API Gateway HTTP API v2, Python 3.12 Lambda, DynamoDB, and AWS Budgets).*
* *Built an automated GitHub Actions CI/CD pipeline integrating Python unit tests, Terraform formatting/validation, Trivy IaC security scanning, and post-deployment API smoke tests.*

## Screenshot

![Terraform Output](docs/screenshots/01-terraform-outputs.png)
![Verify AWS](docs/screenshots/02-verify-aws.png)
![EC2 Dashboard](docs/screenshots/03-live-dashboard.png)
![Lambda](docs/screenshots/05-local-tests.png)
![Github Action](docs/screenshots/06-github-actions-ci.png)
![Cost](docs/screenshots/07-destroy-and-cost-check.png)



