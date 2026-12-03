# ShopSphere — AWS DevOps Microservices Project

A production-style DevOps engineering project demonstrating containerization, CI/CD automation, Infrastructure as Code, AWS ECS deployments, security scanning, monitoring, and cost management.

## 1. Project Overview

ShopSphere is a containerized microservices application deployed on AWS using Docker, Jenkins, Terraform, Amazon ECS Fargate, and supporting AWS services.

The project focuses on implementing practical DevOps engineering workflows, including:

- Automated CI/CD pipelines using Jenkins.
- Docker image creation and vulnerability scanning.
- Automated image publishing to Amazon ECR.
- ECS Fargate deployment automation.
- Infrastructure provisioning using Terraform.
- AWS IAM and Secrets Manager security.
- CloudWatch monitoring and alerting.
- AWS cost monitoring and budget alerts.

**Project focus:** DevOps engineering and infrastructure automation rather than application feature development.

## 2. Technology Stack

| Category | Technologies |
|---|---|
| Operating System | Linux, Ubuntu on WSL2 |
| Version Control | Git, GitHub |
| Containers | Docker, Docker Compose |
| CI/CD | Jenkins |
| Security Scanning | Trivy |
| Cloud Provider | AWS |
| Container Registry | Amazon ECR |
| Container Orchestration | Amazon ECS Fargate |
| Infrastructure as Code | Terraform |
| Networking | AWS VPC, Subnets, Security Groups, ALB |
| Database | PostgreSQL |
| Service Discovery | AWS Cloud Map |
| Secrets Management | AWS Secrets Manager |
| Monitoring | Amazon CloudWatch |
| Deployment Automation | Bash, AWS CLI, jq |

## 3. Application Architecture

ShopSphere contains five containerized services:

| Service | Port | Responsibility |
|---|---:|---|
| API Gateway | 5000 | Entry point for application requests |
| Auth Service | 5001 | Authentication |
| Product Service | 5002 | Product operations |
| Order Service | 5003 | Order operations |
| Payment Service | 5004 | Payment operations |
| PostgreSQL | 5432 | Persistent database |

### High-Level Architecture

```mermaid
flowchart TD
    User[Users / Clients]
    ALB[AWS Application Load Balancer]
    Gateway[API Gateway]

    User --> ALB
    ALB --> Gateway

    Gateway --> Auth[Auth Service]
    Gateway --> Product[Product Service]
    Gateway --> Order[Order Service]
    Gateway --> Payment[Payment Service]

    Auth --> DB[(PostgreSQL)]
    Product --> DB
    Order --> DB
    Payment --> DB
```

## 4. AWS Infrastructure Architecture

The infrastructure is deployed in the AWS Mumbai region (`ap-south-1`).

### Networking

- Custom AWS VPC with CIDR `10.0.0.0/16`.
- Two public subnets.
- Two private subnets.
- Internet Gateway.
- Public and private route tables.
- Security groups controlling service communication.
- VPC endpoints for AWS service connectivity.
- No NAT Gateway, helping reduce infrastructure costs.

### Compute and Deployment

- Amazon ECS cluster: `shopsphere-cluster`.
- Five ECS Fargate services.
- One running task per service under the configured desired count.
- Amazon ECR repositories for container images.
- Application Load Balancer for external HTTP traffic.
- AWS Cloud Map for private service discovery.
- PostgreSQL hosted on an EC2 instance with persistent EBS storage.

### AWS Security Services

- IAM roles for ECS task execution and application tasks.
- Dedicated IAM users for Jenkins ECR publishing and ECS deployment.
- Least-privilege policies for repository access and deployment operations.
- AWS Secrets Manager for sensitive configuration.
- Security groups restricting database and application access.

**Note:** The current ALB configuration uses HTTP. HTTPS with ACM is a planned improvement requiring a domain name.

## 5. Infrastructure as Code — Terraform

Terraform manages the AWS infrastructure.

Infrastructure includes:

- VPC and networking.
- Public and private subnets.
- Internet Gateway and route tables.
- Security groups.
- VPC endpoints.
- IAM roles and policies.
- ECS cluster and services.
- ECS task definitions.
- Application Load Balancer.
- Cloud Map service discovery.
- PostgreSQL EC2 instance and EBS storage.
- CloudWatch log groups.

### Remote State Management

Terraform state is stored remotely in Amazon S3.

Configuration includes:

- S3 remote backend.
- Server-side encryption using AES256.
- Terraform state locking using the S3 lockfile mechanism.

### Validation Commands

```bash
cd infrastructure/terraform

terraform init
terraform fmt -check -recursive
terraform validate
terraform plan
```

Review the Terraform plan before applying infrastructure changes.

## 6. CI/CD Pipeline — Jenkins

Jenkins automates the build, test, security scanning, image publishing, and ECS deployment process.

### Pipeline Stages

1. Checkout source code from GitHub.
2. Start the test PostgreSQL database.
3. Test Auth Service.
4. Test Product Service.
5. Test Order Service.
6. Test Payment Service.
7. Test API Gateway.
8. Build Docker images.
9. Scan images using Trivy.
10. Push images to Amazon ECR.
11. Verify ECS deployment permissions.
12. Deploy Auth Service to ECS.
13. Deploy Product Service to ECS.
14. Deploy Order Service to ECS.
15. Deploy Payment Service to ECS.
16. Deploy API Gateway to ECS.
17. Clean up test resources.

```mermaid
flowchart TD
    A[Developer Pushes Code to GitHub]
    B[Jenkins SCM Polling]
    C[Checkout Source Code]
    D[Start Test PostgreSQL]
    E[Run Service Tests]
    F[Build Docker Images]
    G[Trivy Vulnerability Scan]
    H[Push Images to Amazon ECR]
    I[Verify ECS Deployment Access]
    J[Register New ECS Task Definitions]
    K[Update ECS Services]
    L[Wait for Deployment Stability]
    M{Deployment Successful?}
    N[Deployment Complete]
    O[Collect ECS Diagnostics]
    P[ECS Circuit Breaker Rollback]

    A --> B --> C --> D --> E --> F --> G
    G --> H --> I --> J --> K --> L --> M
    M -->|Yes| N
    M -->|No| O --> P
```

### Pipeline Features

- Automated application testing.
- Docker image tagging using Git commit SHA and Jenkins build number.
- Container vulnerability scanning.
- Amazon ECR image publishing.
- Automated ECS task definition updates.
- ECS deployment stability checks.
- Deployment failure diagnostics.
- Configurable ECS deployment through the `DEPLOY_TO_ECS` parameter.

Jenkins uses SCM polling because the Jenkins instance runs locally and is not publicly exposed for GitHub webhooks.

## 7. Container Security — Trivy

Trivy is integrated into the Jenkins pipeline.

The pipeline scans Docker images for vulnerabilities before publishing them to ECR.

Security improvements include:

- Vulnerability scanning during CI/CD.
- Remediation of identified npm package vulnerabilities.
- Updated npm versions in service Dockerfiles.

The latest completed scan reported:

- HIGH vulnerabilities: 0
- CRITICAL vulnerabilities: 0

These results reflect the images scanned at that point in the project.

## 8. ECS Deployment Automation

A custom Bash script automates ECS service deployments.

Script:

`scripts/deploy-ecs-service.sh`

Capabilities include:

- Input validation.
- ECR repository validation.
- Image tag validation.
- Service-to-container mapping.
- Task definition retrieval.
- Task definition sanitization using jq.
- Container image updates.
- Task definition registration.
- ECS service updates.
- Deployment stability checks.
- Failure diagnostics using ECS service events and deployment details.

ECS deployment circuit breakers are enabled with automatic rollback on all five services.

The deployment script has undergone syntax checks and mock-based success and failure testing.

## 9. IAM and Secrets Management

The project separates permissions for different workloads.

### ECS

- ECS task execution role.
- ECS task role.
- Restricted Secrets Manager access.
- Separate permissions for task execution and application workloads.

### Jenkins

Two dedicated IAM users:

- ECR publishing permissions.
- ECS deployment permissions.

The deployment policy restricts updates to ShopSphere ECS services and includes scoped IAM PassRole permissions.

Sensitive values are stored in AWS Secrets Manager rather than committed to Git.

## 10. Monitoring and Alerting

Amazon CloudWatch is used for infrastructure monitoring.

### CloudWatch Dashboard

Dashboard:

`ShopSphere-Production-Monitoring`

The dashboard contains six widgets covering:

- ECS CPU utilization.
- ECS memory utilization.
- ALB request count.
- ALB target response time.
- ALB and target HTTP 5XX errors.
- Healthy ALB targets.

### CloudWatch Alarms

Thirteen alarms have been configured:

- Five ECS CPU alarms.
- Five ECS memory alarms.
- One ALB healthy-target alarm.
- One ALB load balancer 5XX alarm.
- One ALB target 5XX alarm.

The ECS alarms use an 80% threshold with two evaluation periods.

**Note:** The alarms currently monitor state changes. SNS email notifications have not been configured.

## 11. AWS Cost Management

A recurring AWS monthly cost budget has been configured.

Budget name:

`ShopSphere-Monthly-Budget`

| Configuration | Value |
|---|---:|
| Monthly budget | $10 USD |
| Warning threshold | 50% |
| Second threshold | 80% |
| Final threshold | 100% |

Email notifications are configured for these thresholds.

The architecture also avoids a NAT Gateway and uses VPC endpoints to reduce unnecessary networking costs.

AWS Budgets sends notifications; it does not automatically stop resources when the budget is exceeded.

## 12. Repository Structure

```text
shopsphere-devops/
│
├── database/
│   └── init/
│
├── infrastructure/
│   ├── iam/
│   │   ├── jenkins-ecr-push-policy.json
│   │   └── jenkins-ecs-deploy-policy.json
│   │
│   ├── jenkins/
│   │   ├── Dockerfile
│   │   └── docker-compose.yml
│   │
│   └── terraform/
│
├── jenkins/
│
├── monitoring/
│
├── scripts/
│   └── deploy-ecs-service.sh
│
├── services/
│   ├── api-gateway/
│   ├── auth-service/
│   ├── product-service/
│   ├── order-service/
│   └── payment-service/
│
├── docker-compose.yml
├── Jenkinsfile
├── .gitignore
└── README.md
```

## 13. Local Development

### Prerequisites

- Linux or WSL2.
- Git.
- Docker Engine.
- Docker Compose.
- Node.js for local development where required.

### Clone the Repository

```bash
git clone https://github.com/NandaDatta/shopsphere-devops.git

cd shopsphere-devops
```

### Configure Environment

Create the required local environment configuration using the variables expected by the application services.

Do not commit `.env` files, credentials, database passwords, or secrets.

### Start the Application

```bash
docker compose up -d --build
```

### Check Running Containers

```bash
docker compose ps
```

### Stop the Application

```bash
docker compose down
```

## 14. Deployment and Operations

The deployment workflow uses Jenkins to build, scan, publish, and deploy images.

The Terraform configuration manages the AWS infrastructure, while the deployment script handles ECS task definition updates.

Before performing infrastructure changes:

```bash
cd infrastructure/terraform

terraform plan
```

Review the proposed changes before applying them.

AWS operations should be performed with appropriately scoped credentials.

## 15. Key DevOps Engineering Outcomes

This project demonstrates practical experience with:

- Building CI/CD pipelines using Jenkins.
- Containerizing microservices using Docker.
- Managing multi-container development environments using Docker Compose.
- Automating AWS infrastructure using Terraform.
- Deploying containerized workloads using ECS Fargate.
- Managing container images using Amazon ECR.
- Implementing vulnerability scanning using Trivy.
- Applying IAM least-privilege principles.
- Managing secrets using AWS Secrets Manager.
- Implementing automated deployment failure diagnostics.
- Configuring ECS deployment circuit breakers and rollback.
- Monitoring infrastructure using CloudWatch.
- Configuring AWS budget alerts.
- Troubleshooting infrastructure and deployment issues.

## 16. Future Improvements

Potential improvements include:

- HTTPS using AWS Certificate Manager and a custom domain.
- SNS notifications for CloudWatch alarms.
- Further security group egress restrictions.
- Additional deployment and rollback verification.
- Automated architecture diagrams.
- Expanded operational documentation.

## 17. Project Completion and Final Verification

**Project Status: COMPLETED**

ShopSphere is a DevOps-focused microservices deployment project demonstrating infrastructure provisioning, containerization, CI/CD automation, security scanning, deployment automation, monitoring, and AWS operations.

### Final Deployment Verification

The final Jenkins deployment completed successfully.

| Verification | Result |
|---|---|
| Jenkins pipeline | SUCCESS |
| Docker image builds | SUCCESS |
| Trivy vulnerability scans | HIGH: 0, CRITICAL: 0 in the verified scan |
| ECR image publishing | All five images pushed successfully |
| ECS API Gateway | ACTIVE |
| ECS Auth Service | ACTIVE |
| ECS Product Service | ACTIVE |
| ECS Order Service | ACTIVE |
| ECS Payment Service | ACTIVE |
| ECS desired task count | 1 per service |
| ECS running task count | 1 per service |
| ECS pending task count | 0 |
| ECS deployment rollout | COMPLETED for all five services |
| ALB target health | HEALTHY |
| API Gateway health endpoint | PASSED |
| API Gateway readiness endpoint | PASSED |
| Downstream service readiness | All four dependencies READY |
| Git repository | Synchronized with origin/main |

### Infrastructure and DevOps Capabilities Demonstrated

- AWS VPC networking with public and private subnets.
- Internet Gateway and VPC endpoints without a NAT Gateway.
- Terraform infrastructure provisioning and remote state management.
- Docker containerization and Docker Compose.
- Amazon ECR image repositories.
- Amazon ECS Fargate microservices deployment.
- Application Load Balancer and AWS Cloud Map service discovery.
- PostgreSQL on EC2 with encrypted EBS storage.
- IAM roles and least-privilege deployment policies.
- AWS Secrets Manager integration.
- Jenkins CI/CD automation.
- Automated application testing.
- Trivy container vulnerability scanning.
- Automated ECS task definition registration and service updates.
- ECS deployment circuit breaker and rollback configuration.
- Deployment failure diagnostics.
- CloudWatch dashboard and alarms.
- AWS Budget alerts and cost-awareness practices.

### Known Limitations and Future Improvements

- HTTPS is not configured because a custom domain is not available. The ALB currently uses HTTP.
- CloudWatch alarms do not have SNS notification delivery configured.
- The ECS deployment failure and rollback path was verified through configuration and script testing, but a real production deployment failure was not deliberately induced.
- The final simulated deployment troubleshooting exercise was not performed.

### Project Conclusion

The ShopSphere project successfully demonstrates an end-to-end DevOps workflow, from source control and automated testing to secure container publishing, ECS deployment, monitoring, and deployment health verification.

All five ECS services were independently verified as ACTIVE, with one running task each, zero pending tasks, and completed deployment rollouts.

The API Gateway readiness endpoint confirmed that all four downstream microservices were READY.

**Final Status: Project completed successfully.**

---

## Author

**Nanda Datta**

GitHub: https://github.com/NandaDatta

Project: [ShopSphere DevOps](https://github.com/NandaDatta/shopsphere-devops)