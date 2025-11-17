# HouseScanner Kubernetes Deployment Guide

This guide covers the complete setup, deployment, and cleanup process for HouseScanner in both development and production environments.

## Table of Contents
- [Prerequisites](#prerequisites)
- [Development Environment](#development-environment)
  - [Initial Setup](#initial-setup)
  - [Daily Workflow](#daily-workflow)
  - [Cleanup](#cleanup)
  - [Troubleshooting](#troubleshooting)
- [Production Environment](#production-environment)
  - [AWS Infrastructure Setup](#aws-infrastructure-setup)
  - [Deployment](#deployment)
  - [Cleanup](#cleanup-1)
- [Monitoring (Prometheus + Grafana)](#monitoring-prometheus--grafana)
- [Makefile Commands Reference](#makefile-commands-reference)

---

## Prerequisites

### For Development (Local)
- **Docker Desktop** (with Kubernetes enabled) or **Minikube**
- **kubectl** - Kubernetes CLI
- **Helm 3** - Package manager for Kubernetes
- **Make** - Build automation tool
- Minimum resources:
  - 8GB RAM allocated to Docker/Minikube
  - 4 CPU cores
  - 20GB disk space

### For Production (AWS)
- **Ansible** - Automation tool
- **AWS CLI** configured with credentials
- **Terraform** - Infrastructure as Code
- AWS account with appropriate permissions
- SSH key pair for EC2 instances

---

## Development Environment

The development environment runs entirely on your local machine using Minikube with port-forwarding to access services via localhost.

### Initial Setup

#### 1. Start Minikube
```bash
make dev-infra
```
This command:
- Creates a Minikube cluster named `housescanner-dev`
- Allocates 8GB RAM and 4 CPUs
- Enables required addons (ingress, storage-provisioner, metrics-server)
- Sets up the cluster context

#### 2. Build and Deploy
```bash
make dev-setup
```
This command:
- Builds Docker images for all three services (frontend, backend, agents)
  - Frontend: React Vite PWA with `VITE_API_BASE_URL=http://localhost:3000/api/v1`
  - Backend: NestJS API
  - Agents: FastAPI service with OpenAI integration
- Loads images into Minikube
- Deploys via Helm using `k8s/environments/dev.local.yaml` configuration
- Waits for all pods to become ready

**Expected output:**
```
✓ Built images: client-pwa (~55MB), backend (~606MB), agents (~340MB)
✓ Loaded into Minikube
✓ Deployed 6 pods: client-pwa, backend, agents, postgres-0, redis-0, minio-0
✓ All pods Running and Ready
```

#### 3. Start Port Forwarding
```bash
make dev-ports
```
This establishes port forwarding for all services:
- **Frontend**: http://localhost:3001
- **Backend API**: http://localhost:3000
- **Agents API**: http://localhost:8000
- **PostgreSQL**: localhost:5432
- **Redis**: localhost:6379
- **MinIO API**: http://localhost:9000
- **MinIO Console**: http://localhost:9001

#### 4. Access the Application
Open your browser and navigate to: **http://localhost:3001**

Default credentials:
- Email: `admin@housescanner.com`
- Password: `admin123`

---

### Daily Workflow

#### Check Status
```bash
# Check if Minikube is running
make dev-status

# Check port forwarding status
make dev-ports-status

# View pod status
kubectl get pods -n housescanner-dev
```

#### Restart Services
If you need to rebuild and redeploy:
```bash
# Stop port forwarding
make dev-ports-stop

# Clean and rebuild everything
make dev-clean
make dev-setup

# Start port forwarding again
make dev-ports
```

#### View Logs
```bash
# Frontend logs
kubectl logs -f deployment/housescanner-client-pwa -n housescanner-dev

# Backend logs
kubectl logs -f deployment/housescanner-backend -n housescanner-dev

# Agents logs
kubectl logs -f deployment/housescanner-agents-service -n housescanner-dev

# Database logs
kubectl logs -f statefulset/housescanner-postgres -n housescanner-dev
```

#### Quick Code Changes
For frontend or backend code changes:
```bash
# Rebuild only the changed service
make dev-setup  # This rebuilds all images and redeploys

# Or manually rebuild specific service:
cd backend && docker build -f Dockerfile.dev -t housescanner-backend:dev .
minikube image load housescanner-backend:dev --profile housescanner-dev
kubectl rollout restart deployment/housescanner-backend -n housescanner-dev
```

---

### Cleanup

#### Stop Port Forwarding
```bash
make dev-ports-stop
```

#### Remove Deployment (Keep Cluster)
```bash
make dev-clean
```
This removes the Helm release but keeps Minikube running.

#### Complete Teardown
```bash
make dev-teardown
```
This command:
- Stops all port forwarding
- Removes the Helm deployment
- Deletes the Minikube cluster
- Cleans up all resources

**Use this when:**
- Finished working for the day and want to free resources
- Need to start fresh with a clean cluster
- Troubleshooting persistent issues

---

### Troubleshooting

#### Pods Not Starting
```bash
# Check pod status
kubectl get pods -n housescanner-dev

# View pod events
kubectl describe pod <pod-name> -n housescanner-dev

# Check pod logs
kubectl logs <pod-name> -n housescanner-dev
```

#### Port Forwarding Issues
```bash
# Check if ports are already in use
lsof -i :3001 -i :3000 -i :8000

# Stop existing port forwards
make dev-ports-stop

# Restart port forwarding
make dev-ports
```

#### CORS Errors in Browser
Check that:
1. Port forwarding is running: `make dev-ports-status`
2. Backend environment has correct CORS configuration:
   ```bash
   kubectl get configmap housescanner-env -n housescanner-dev -o yaml | grep CORS
   ```
   Should show: `CORS_ORIGINS: ["http://localhost:3001", "http://localhost:3000"]`

#### Database Connection Issues
```bash
# Check if PostgreSQL is ready
kubectl get pod housescanner-postgres-0 -n housescanner-dev

# Test connection
kubectl exec -it housescanner-postgres-0 -n housescanner-dev -- psql -U housescanner -d housescanner -c "SELECT 1;"
```

#### MinIO Images Not Loading
Verify MinIO public URL:
```bash
kubectl get configmap housescanner-env -n housescanner-dev -o yaml | grep STORAGE_PUBLIC_URL
```
Should show: `STORAGE_PUBLIC_URL: http://localhost:9000/housescanner`

#### Full Reset
If nothing else works:
```bash
make dev-teardown
make dev-infra
make dev-setup
make dev-ports
```

---

## Production Environment

The production environment deploys to AWS EKS with external services (RDS, ElastiCache, S3).

### AWS Infrastructure Setup

#### 1. Configure Secrets
```bash
cp ansible/group_vars/secrets.yaml.template ansible/group_vars/secrets.yaml
```
Edit `secrets.yaml` with your:
- AWS credentials
- Database passwords
- API keys (OpenAI, LangSmith)
- Domain configuration

#### 2. Provision Infrastructure
```bash
make prod-provision
```
This Ansible playbook:
- Creates VPC, subnets, security groups
- Provisions EKS cluster with worker nodes
- Sets up RDS PostgreSQL database
- Creates ElastiCache Redis cluster
- Configures S3 bucket for storage
- Sets up Route53 DNS records
- Configures ALB Ingress Controller

**Duration:** ~15-20 minutes

#### 3. Verify Infrastructure
```bash
# Check EKS cluster
kubectl get nodes

# Verify services
kubectl get svc -n housescanner-prod
```

---

### Deployment

#### Build and Deploy
```bash
make prod-deploy
```
This command:
- Builds production Docker images
- Pushes images to ECR
- Deploys via Helm using `k8s/environments/prod.yaml`
- Configures external services (RDS, ElastiCache, S3)
- Sets up Ingress with SSL/TLS

#### Verify Deployment
```bash
# Check pods
kubectl get pods -n housescanner-prod

# Check ingress
kubectl get ingress -n housescanner-prod

# View logs
kubectl logs -f deployment/housescanner-backend -n housescanner-prod
```

#### Access Application
The application will be available at your configured domain (e.g., `https://housescanner.yourdomain.com`)

---

### Cleanup

#### Remove Application Only
```bash
make prod-clean
```
Removes the Helm deployment but keeps AWS infrastructure running.

#### Complete Teardown
```bash
make prod-teardown
```
This command:
- Removes the Helm deployment
- Deletes EKS cluster
- Removes RDS, ElastiCache, S3
- Cleans up VPC and networking
- Deletes Route53 records

**⚠️ WARNING:** This destroys all infrastructure and data. Use with caution!

**Cost Savings:** Run this when not actively using production to avoid AWS charges.

---

## Monitoring (Prometheus + Grafana)

HouseScanner includes a complete monitoring stack with Prometheus and Grafana for observability.

### Quick Setup

**Development:**
```bash
# Install monitoring stack
make monitoring-install env=dev

# Access Grafana dashboard
make monitoring-grafana env=dev
# Opens http://localhost:3002
```

**Production:**
```bash
# Install monitoring stack
make monitoring-install env=prod

# Get Grafana URL
make monitoring-grafana env=prod
```

**Default Credentials:**
- Username: `admin`
- Password: `admin123`

### What's Included

The monitoring stack provides:
- **Pre-built Dashboards**: Kubernetes cluster metrics, node stats, pod resources
- **Prometheus**: Collects and stores time-series metrics
- **Grafana**: Beautiful visualizations and dashboards
- **AlertManager**: Alert notifications (prod only)

### Key Dashboards

1. **Kubernetes / Compute Resources / Cluster** - Overall cluster health
2. **Kubernetes / Compute Resources / Namespace** - Per-service metrics
3. **Kubernetes / Persistent Volumes** - Storage usage
4. **Node Exporter** - Server-level metrics

### Uninstall

```bash
make monitoring-uninstall env=dev
# or
make monitoring-uninstall env=prod
```

📖 **Full Documentation**: See [k8s/MONITORING.md](./MONITORING.md) for detailed setup, custom metrics, and alerting.

---

## Makefile Commands Reference

### Development Commands

| Command | Description |
|---------|-------------|
| `make dev-infra` | Create Minikube cluster |
| `make dev-setup` | Build images and deploy to dev |
| `make dev-clean` | Remove Helm deployment (keep cluster) |
| `make dev-teardown` | Complete cleanup (remove cluster) |
| `make dev-ports` | Start port forwarding |
| `make dev-ports-stop` | Stop port forwarding |
| `make dev-ports-status` | Check port forwarding status |
| `make dev-status` | Check Minikube and deployment status |

### Production Commands

| Command | Description |
|---------|-------------|
| `make prod-provision` | Create AWS infrastructure |
| `make prod-deploy` | Build and deploy application |
| `make prod-clean` | Remove application (keep infra) |
| `make prod-teardown` | Complete teardown (destroy all) |

### Monitoring Commands

| Command | Description |
|---------|-------------|
| `make monitoring-install env=dev` | Install Prometheus + Grafana (dev) |
| `make monitoring-install env=prod` | Install Prometheus + Grafana (prod) |
| `make monitoring-grafana env=dev` | Access Grafana (port-forward) |
| `make monitoring-grafana env=prod` | Get Grafana LoadBalancer URL |
| `make monitoring-uninstall env=dev` | Uninstall monitoring stack |

### Quick Workflows

#### Fresh Dev Start
```bash
make dev-infra && make dev-setup && make dev-ports
```

#### Dev Restart
```bash
make dev-ports-stop && make dev-clean && make dev-setup && make dev-ports
```

#### Complete Dev Cleanup
```bash
make dev-ports-stop && make dev-teardown
```

#### Production Full Cycle
```bash
# Deploy
make prod-provision && make prod-deploy

# Later, teardown
make prod-teardown
```

---

## Architecture Overview

### Development (Local)
```
┌─────────────────────────────────────────┐
│         Minikube Cluster                │
│                                         │
│  ┌──────────┐  ┌──────────┐  ┌────────┐│
│  │ Frontend │  │ Backend  │  │ Agents ││
│  │   Pod    │  │   Pod    │  │  Pod   ││
│  └────┬─────┘  └────┬─────┘  └───┬────┘│
│       │             │             │     │
│  ┌────┴─────────────┴─────────────┴────┐│
│  │      Internal Services              ││
│  │  PostgreSQL │ Redis │ MinIO         ││
│  └──────────────────────────────────────┘│
│                 ▲                        │
└─────────────────┼────────────────────────┘
                  │
        Port Forwarding (kubectl)
                  │
         ┌────────┴─────────┐
         │   Localhost      │
         │  :3001 :3000     │
         │  :8000 :5432     │
         │  :6379 :9000     │
         └──────────────────┘
```

### Production (AWS)
```
┌─────────────────────────────────────────┐
│            AWS Cloud                    │
│                                         │
│  ┌─────────────────────────────────────┐│
│  │         EKS Cluster                 ││
│  │  ┌──────┐ ┌──────┐ ┌──────┐        ││
│  │  │Client││Backend││Agents│        ││
│  │  └──────┘ └──────┘ └──────┘        ││
│  └────────┬──────────────────────────┬─┘│
│           │                          │  │
│  ┌────────┴─────┐          ┌─────────┴─┐│
│  │     RDS      │          │ElastiCache││
│  │  PostgreSQL  │          │   Redis   ││
│  └──────────────┘          └───────────┘│
│                                         │
│  ┌──────────────┐                       │
│  │      S3      │                       │
│  │   Storage    │                       │
│  └──────────────┘                       │
│           ▲                             │
└───────────┼─────────────────────────────┘
            │
    ┌───────┴────────┐
    │  ALB Ingress   │
    │  + Route53     │
    │  + SSL/TLS     │
    └────────────────┘
```

---

## Configuration Files

### Development
- **k8s/environments/dev.local.yaml** - Local development overrides
  - Uses `http://localhost:*` URLs for all services
  - CORS configured for localhost origins
  - In-cluster PostgreSQL, Redis, MinIO

### Production
- **k8s/environments/prod.yaml** - Production configuration
  - Uses Ingress hostnames (e.g., `api.housescanner.com`)
  - External AWS services (RDS, ElastiCache, S3)
  - SSL/TLS enabled
  - Production-grade resource limits

### Secrets
- **k8s/environments/dev.secrets.yaml** - Development secrets (committed)
- **k8s/environments/prod.secrets.yaml** - Production secrets (gitignored)
- **ansible/group_vars/secrets.yaml** - Ansible secrets (gitignored)

---

## Important Notes

### Development
- ✅ All changes are permanent - `make dev-setup` works from scratch
- ✅ Frontend builds with correct localhost URLs automatically
- ✅ CORS configured for localhost origins
- ✅ Port forwarding provides full localhost access
- ⚠️ Database data persists in Minikube volumes until `dev-teardown`
- ⚠️ Keep port forwarding running while using the application

### Production
- ⚠️ AWS resources incur costs - use `prod-teardown` when not needed
- ⚠️ Always backup data before running `prod-teardown`
- ⚠️ DNS propagation may take 5-10 minutes after deployment
- ✅ SSL certificates auto-provisioned via cert-manager
- ✅ Auto-scaling enabled for application pods

---

## Support

For issues or questions:
1. Check [Troubleshooting](#troubleshooting) section
2. Review pod logs: `kubectl logs <pod-name> -n housescanner-dev`
3. Check Helm status: `helm status housescanner -n housescanner-dev`
4. Verify configuration: `kubectl get configmap housescanner-env -n housescanner-dev -o yaml`

---

## Next Steps

After successful setup:
1. ✅ Access frontend at http://localhost:3001
2. ✅ Login with admin credentials
3. ✅ Create a new house
4. ✅ Upload room images
5. ✅ Run AI analysis with agents service
6. ✅ Review scan results and recommendations

Happy coding! 🚀
