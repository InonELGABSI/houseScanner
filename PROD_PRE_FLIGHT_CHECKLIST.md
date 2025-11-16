# Production Deployment Pre-Flight Checklist

**IMPORTANT:** Complete this checklist BEFORE running `make prod-all` to avoid costly AWS charges and deployment failures.

---

## ✅ 1. AWS Prerequisites

### AWS CLI Configuration
- [ ] AWS CLI installed: `aws --version` (should be v2.x)
- [ ] AWS credentials configured: `aws configure list`
- [ ] Verify access to AWS account: `aws sts get-caller-identity`
- [ ] Check AWS region is set: `echo $AWS_DEFAULT_REGION` (should be `eu-central-1`)
- [ ] Verify IAM permissions include: EC2, EKS, RDS, ElastiCache, S3, VPC, IAM

### Cost Awareness
- [ ] Understand monthly costs: **~$150-200/month** for production EKS setup
  - EKS Control Plane: $72/month
  - EC2 Nodes (t4g.medium x1): ~$25/month
  - RDS (db.t3.micro): ~$15/month
  - ElastiCache (cache.t3.micro): ~$12/month
  - NAT Gateway: ~$32/month
  - Load Balancer: ~$20/month
  - Data transfer: variable
- [ ] Budget alerts configured in AWS console
- [ ] Billing alarms enabled

---

## ✅ 2. Local Tools Installation

### Required Tools
- [ ] **Terraform** installed: `terraform version` (v1.5+)
- [ ] **kubectl** installed: `kubectl version --client` (v1.28+)
- [ ] **Helm** installed: `helm version` (v3.x)
- [ ] **Docker** installed and running: `docker version`
- [ ] **Docker Buildx** enabled: `docker buildx version`
- [ ] **Git** installed: `git --version`

### macOS Installation (if needed)
```bash
brew install terraform kubectl helm awscli
```

---

## ✅ 3. Terraform Configuration

### Configuration Files
- [ ] Navigate to: `cd k8s/terraform/environments/prod`
- [ ] File exists: `terraform.tfvars` (copied from template)
- [ ] **CRITICAL:** Set unique S3 bucket name in `terraform.tfvars`:
  ```hcl
  s3_bucket_name = "housescanner-images-YOURNAME-20241116"  # MUST BE GLOBALLY UNIQUE!
  ```
- [ ] Verify other settings in `terraform.tfvars`:
  - `aws_region` matches your preference (default: eu-central-1)
  - `cluster_name = "housescanner-prod"`
  - `node_instance_types = ["t4g.medium"]` (ARM64 for cost savings)
  - `node_desired_size = 1` (start small, scale later)
  - `domain_name` updated if you have a real domain

### Test Terraform
- [ ] Run: `cd k8s/terraform/environments/prod && terraform init`
- [ ] Run: `terraform validate` (should pass)
- [ ] **DRY RUN:** `terraform plan` (review what will be created)
- [ ] Review plan output: VPC, subnets, EKS cluster, RDS, ElastiCache, S3
- [ ] Return to project root: `cd ../../../../`

---

## ✅ 4. Kubernetes Configuration Files

### prod.yaml (Main Configuration)
- [ ] File exists: `k8s/environments/prod.yaml`
- [ ] Check image tag matches what you'll build (or use `latest` initially):
  ```yaml
  images:
    tag: "latest"  # Will be updated after first build
  ```
- [ ] Verify service account IAM role ARN (will be auto-updated by `apply-terraform-outputs.sh`)
- [ ] Domain configuration matches your setup

### prod.secrets.yaml (Sensitive Data)
- [ ] **CRITICAL:** File exists: `k8s/environments/prod.secrets.yaml`
- [ ] **NEVER COMMIT THIS FILE!** Verify in `.gitignore`
- [ ] All secrets filled in:
  
  **Database & Redis:**
  - [ ] `database.password` - Auto-filled by Terraform OR set manually
  - [ ] `redis.password` - Auto-filled by Terraform OR set manually
  
  **Application Secrets (MUST GENERATE):**
  - [ ] `app.jwtSecret` - Generate: `openssl rand -base64 64`
  - [ ] `app.jwtRefreshSecret` - Generate: `openssl rand -base64 64`
  - [ ] `app.sessionSecret` - Generate: `openssl rand -base64 64`
  - [ ] `app.encryptionKey` - Generate: `openssl rand -hex 32`
  
  **External Services (CRITICAL):**
  - [ ] `external.openai.apiKey` - Your OpenAI API key (sk-...)
  - [ ] `external.langsmith.apiKey` - Your LangSmith key (optional but recommended)
  
  **Docker Registry (REQUIRED FOR BUILDS):**
  - [ ] `dockerhub.username` - Your Docker Hub username
  - [ ] `dockerhub.password` - Docker Hub access token (NOT password!)
    - Create at: https://hub.docker.com/settings/security

### Generate Missing Secrets
```bash
# JWT secrets
openssl rand -base64 64  # Copy to app.jwtSecret
openssl rand -base64 64  # Copy to app.jwtRefreshSecret
openssl rand -base64 64  # Copy to app.sessionSecret

# Encryption key
openssl rand -hex 32     # Copy to app.encryptionKey
```

---

## ✅ 5. Docker Registry Access

### Docker Hub Setup
- [ ] Docker Hub account created
- [ ] Logged in locally: `docker login`
- [ ] Verify login: `docker info | grep Username`
- [ ] Access token created (NOT password) at: https://hub.docker.com/settings/security
- [ ] Token saved in `prod.secrets.yaml` under `dockerhub.password`
- [ ] Username saved in `prod.secrets.yaml` under `dockerhub.username`

### Test Multi-Arch Build Support
- [ ] Docker Buildx installed: `docker buildx version`
- [ ] Create builder instance:
  ```bash
  docker buildx create --name housescanner-builder --use
  docker buildx inspect --bootstrap
  ```

---

## ✅ 6. Database Schema File

- [ ] File exists: `backend/prisma/house_scanner_dump.sql`
- [ ] File is readable: `head backend/prisma/house_scanner_dump.sql`
- [ ] Contains valid PostgreSQL SQL statements
- [ ] Schema matches your application version

---

## ✅ 7. Application Environment Files

### Backend (.env files)
- [ ] Check: `backend/.env.production` or equivalent
- [ ] Verify environment variables are production-ready
- [ ] No hardcoded localhost URLs

### Agents Service
- [ ] Check: `agents-service/.env.prod`
- [ ] OpenAI API key configured (or uses secrets from Kubernetes)

### Client PWA
- [ ] Build args configured in `build-images.sh`
- [ ] API URLs will point to production domains (not localhost)

---

## ✅ 8. Network & DNS Preparation

### Load Balancer
- [ ] Understand ALB will be created automatically
- [ ] AWS Load Balancer Controller will be installed by Makefile
- [ ] Load balancer will get a public DNS name (AWS-generated)

### DNS Configuration (Optional - Post Deployment)
- [ ] Domain name registered (if using custom domain)
- [ ] Access to DNS management (Route53, Cloudflare, etc.)
- [ ] Plan to create CNAME records pointing to ALB DNS

---

## ✅ 9. Monitoring Setup

- [ ] Understand monitoring is part of `make prod-all`
- [ ] Prometheus + Grafana will be installed automatically
- [ ] Grafana credentials: `admin / admin123` (change after first login!)
- [ ] Access via port-forward: `kubectl port-forward -n monitoring-prod svc/monitoring-grafana 3002:80`

---

## ✅ 10. Backup & Disaster Recovery Planning

### Before Deployment
- [ ] All configuration files backed up locally
- [ ] `prod.secrets.yaml` saved in password manager (NOT git!)
- [ ] Terraform state will be stored locally (consider S3 backend later)
- [ ] Know how to destroy everything: `make prod-infra-destroy`

### Post-Deployment Backups
- [ ] Plan for RDS automated backups (enabled by default, 7-day retention)
- [ ] Plan for database manual snapshots before major changes
- [ ] S3 bucket versioning enabled (check Terraform module)

---

## ✅ 11. Security Checklist

### Secrets Management
- [ ] `prod.secrets.yaml` NOT committed to git
- [ ] `.gitignore` includes `*.secrets.yaml`
- [ ] Docker Hub token used (NOT password)
- [ ] All JWT secrets are strong random values (64+ characters)

### Network Security
- [ ] RDS is in private subnets (not publicly accessible)
- [ ] ElastiCache is in private subnets
- [ ] EKS nodes are in private subnets
- [ ] Security groups configured by Terraform (review with `terraform plan`)

### AWS IAM
- [ ] IRSA (IAM Roles for Service Accounts) configured for S3 access
- [ ] No long-lived AWS access keys in pod environments
- [ ] Service account annotations in `prod.yaml` match Terraform output

---

## ✅ 12. Cost Optimization Review

### Instance Sizing
- [ ] Using ARM64 instances (t4g.medium) for 20% cost savings
- [ ] Starting with `node_desired_size = 1` (scale later as needed)
- [ ] Single NAT gateway (set `single_nat_gateway = true`)
- [ ] RDS single-AZ deployment (set `db_multi_az = false`)

### Auto-Shutdown Options
- [ ] Consider using `terraform.tfvars.dev-hours-only` for testing
- [ ] Set up AWS Budget alerts
- [ ] Tag all resources for cost tracking (automatic via Terraform)

---

## ✅ 13. Rollback Plan

### If Deployment Fails
- [ ] Know how to check logs: `make prod-logs`
- [ ] Know how to check status: `make prod-status`
- [ ] Know deployment order (each step is idempotent):
  1. `make prod-infra` - Creates AWS resources
  2. `make prod-configure-kubectl` - Configures kubectl
  3. `make prod-apply-outputs` - Updates config files
  4. `make prod-load-db` - Loads database schema
  5. `make prod-install-alb` - Installs ALB controller
  6. `make prod-build` - Builds & pushes images
  7. `make prod-deploy` - Deploys to Kubernetes
  8. `make monitoring-install-prod` - Installs monitoring
  9. `make prod-verify` - Shows status

### If Need to Destroy
- [ ] Understand cleanup process: `make prod-infra-destroy`
- [ ] Know it will prompt for confirmation (`yes`)
- [ ] Cleanup removes Kubernetes resources THEN Terraform resources
- [ ] Data loss is permanent (backups important!)

---

## ✅ 14. Time & Attention Budget

### Estimated Timeline
- [ ] Have **60-90 minutes** available uninterrupted
- [ ] Understand deployment steps:
  - Infrastructure provisioning: ~15-20 min (Terraform)
  - Image builds & push: ~10-15 min (3 services, multi-arch)
  - Kubernetes deployment: ~5-10 min
  - Monitoring installation: ~5 min
  - Verification & testing: ~10-15 min

### What to Watch For
- [ ] Terraform `plan` output - review before `apply`
- [ ] Docker build progress - watch for errors
- [ ] Pod startup - check with `kubectl get pods -n housescanner-prod -w`
- [ ] Load balancer provisioning - can take 3-5 minutes

---

## ✅ 15. Final Verification Before `make prod-all`

### Configuration Review
```bash
# 1. Verify you're in the project root
pwd  # Should end in /houseScanner

# 2. Check Terraform config
cd k8s/terraform/environments/prod
terraform validate
terraform plan | grep "to add"  # See what will be created
cd ../../../../

# 3. Verify secrets file exists
test -f k8s/environments/prod.secrets.yaml && echo "✓ Secrets file exists" || echo "✗ MISSING!"

# 4. Check Docker login
docker info | grep Username

# 5. Verify AWS credentials
aws sts get-caller-identity
```

### Pre-Flight Command Summary
```bash
# Last check before deploying
echo "Terraform: $(terraform version | head -1)"
echo "kubectl: $(kubectl version --client --short 2>/dev/null)"
echo "Helm: $(helm version --short)"
echo "Docker: $(docker version --format '{{.Server.Version}}')"
echo "AWS CLI: $(aws --version)"
echo "AWS Account: $(aws sts get-caller-identity --query Account --output text)"
echo "AWS Region: $(aws configure get region)"
```

---

## 🚀 Ready to Deploy!

If ALL checkboxes above are checked, you're ready to run:

```bash
make prod-all
```

### During Deployment - What to Monitor
1. **Terminal output** - Each step shows progress
2. **AWS Console** - Watch resources being created (optional)
3. **Errors** - Stop and fix if you see errors, don't continue
4. **Timing** - Each major step should complete in ~5-20 minutes

### Post-Deployment - Immediate Verification
```bash
# 1. Check deployment status
make prod-status

# 2. Get LoadBalancer URL
make prod-verify

# 3. Check pod health
kubectl get pods -n housescanner-prod

# 4. Check logs
make prod-logs

# 5. Access Grafana (monitoring)
make monitoring-grafana env=prod
# Then: kubectl port-forward -n monitoring-prod svc/monitoring-grafana 3002:80
# Open: http://localhost:3002 (admin/admin123)
```

---

## 🆘 Emergency Contacts & Resources

### Documentation
- Main README: `README.md`
- Production Setup Guide: `PROD_SETUP.md`
- Development Setup: `DEV_SETUP.md`

### Troubleshooting
- Check Makefile targets: `make help`
- View logs: `make prod-logs`
- Check status: `make prod-status`
- Kubernetes events: `kubectl get events -n housescanner-prod --sort-by='.lastTimestamp'`

### Cost Management
- AWS Cost Explorer: https://console.aws.amazon.com/cost-management/home
- Destroy infrastructure: `make prod-infra-destroy`
- Stop nodes temporarily: `kubectl scale deployment --all --replicas=0 -n housescanner-prod`

---

## 📋 Post-Deployment Next Steps

After successful deployment:

1. **Update DNS** - Point domain to LoadBalancer URL
2. **Change Grafana Password** - Login and change from `admin123`
3. **Test Application** - Create account, scan house
4. **Configure Backups** - RDS snapshots, S3 lifecycle policies
5. **Set Up Alerts** - Configure Grafana alerts for critical metrics
6. **Enable SSL/TLS** - Add cert-manager and Let's Encrypt
7. **CI/CD Integration** - Set up GitHub Actions for automated deployments

---

**Last Updated:** November 16, 2024
**Version:** 1.0
**Owner:** DevOps Team
