# Development Setup Guide

Complete guide for setting up HouseScanner in development mode using Docker Compose or Kubernetes.

---

## 🚀 Quick Setup (0 to Running)

### Docker Compose (5 minutes)

```bash
# 1. Clone and configure
git clone https://github.com/InonELGABSI/houseScanner.git
cd houseScanner
cp client-pwa/.env.template client-pwa/.env
cp backend/.env.template backend/.env
cp agents-service/.env.template agents-service/.env
# Edit agents-service/.env and add: OPENAI_API_KEY=sk-...

# 2. Setup and start
cd ansible && ansible-playbook dev-infra-setup.yml
cd .. && docker compose -f docker-compose.dev.yml up -d

# 3. Access
open http://localhost:5173
```

### Kubernetes (10 minutes)

```bash
# 1. Prerequisites
brew install minikube kubectl helm  # macOS
# OR follow installation guide below for Linux

# 2. Deploy everything
make dev-setup

# 3. Start port forwarding
make dev-ports

# 4. Access
open http://localhost:3001
```

---

## Table of Contents

- [Docker Compose Setup](#docker-compose-setup) (Recommended for beginners)
- [Kubernetes Setup](#kubernetes-setup) (Advanced, includes monitoring)
- [Troubleshooting](#troubleshooting)

---

## Docker Compose Setup

### Prerequisites

- **Docker Desktop** (includes Docker Compose)
- **Python 3.11+** and **Node.js 18+**
- **Ansible** for infrastructure setup

```bash
pip3 install ansible
```

### Quick Start

```bash
# 1. Clone repository
git clone https://github.com/InonELGABSI/houseScanner.git
cd houseScanner

# 2. Create environment files
cp client-pwa/.env.template client-pwa/.env
cp backend/.env.template backend/.env
cp agents-service/.env.template agents-service/.env

# 3. Add your OpenAI API key to agents-service/.env
# OPENAI_API_KEY=your-key-here

# 4. Setup infrastructure (PostgreSQL, Redis, MinIO)
cd ansible && ansible-playbook dev-infra-setup.yml

# 5. Start all services
cd .. && docker compose -f docker-compose.dev.yml up -d
```

### Access Points

Once services are running:

- **Application:** http://localhost:5173
- **Backend API:** http://localhost:3000/api/v1
- **API Docs:** http://localhost:3000/api-docs
- **Agents Service:** http://localhost:8000
- **Agents Docs:** http://localhost:8000/docs
- **MinIO Console:** http://localhost:9001 (minio/minio123)

**Default Login:** housescanner@gmail.com / 12121212

### Common Tasks

**View logs:**
```bash
# All services
docker compose -f docker-compose.dev.yml logs -f

# Specific service
docker compose -f docker-compose.dev.yml logs -f backend
docker compose -f docker-compose.dev.yml logs -f agents-service
```

**Stop services (keeps data):**
```bash
docker compose -f docker-compose.dev.yml down
```

**Restart services:**
```bash
docker compose -f docker-compose.dev.yml restart
```

**Reset database:**
```bash
cd ansible
ansible-playbook dev-infra-setup.yml --extra-vars "force_import=true"
```

**Complete teardown (⚠️ deletes all data):**
```bash
cd ansible
ansible-playbook dev-infra-teardown.yml --extra-vars "remove_volumes=true"
```

---

## Kubernetes Setup

### Prerequisites

- **Minikube** or **Docker Desktop** (with Kubernetes enabled)
- **kubectl** - Kubernetes CLI
- **Helm 3** - Package manager
- **Make** - Build automation
- Minimum resources: 8GB RAM, 4 CPU cores, 20GB disk

### Installation

```bash
# macOS
brew install minikube kubectl helm

# Linux
curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64
sudo install minikube-linux-amd64 /usr/local/bin/minikube
```

### Quick Start

```bash
# 1. Start Minikube cluster and deploy everything
make dev-setup

# 2. Start port forwarding
make dev-ports
```

That's it! The application is now accessible at http://localhost:3001.

### What `make dev-setup` Does

1. **Starts Minikube** - Creates `housescanner-dev` cluster (8GB RAM, 4 CPUs)
2. **Enables addons** - ingress, metrics-server, storage-provisioner
3. **Builds images** - Frontend, Backend, AI Agents (with localhost URLs)
4. **Loads images** - Imports into Minikube
5. **Deploys via Helm** - All 6 services + monitoring stack
6. **Waits for ready** - Ensures all pods are Running

**Expected output:**
```
✓ Minikube started: housescanner-dev
✓ Built images: client-pwa (~55MB), backend (~606MB), agents (~340MB)
✓ Loaded into Minikube
✓ Deployed 6 pods: client, backend, agents, postgres, redis, minio
✓ Monitoring: grafana, prometheus (5 pods)
✓ All pods Running and Ready
```

### Access Points

When port-forwarding is active (`make dev-ports`):

- **Application:** http://localhost:3001
- **Backend API:** http://localhost:3000/api/v1
- **Agents Service:** http://localhost:8000
- **PostgreSQL:** localhost:5432
- **Redis:** localhost:6379
- **MinIO API:** http://localhost:9000
- **MinIO Console:** http://localhost:9001 (admin/admin123)
- **Grafana:** http://localhost:3002 (admin/admin123)
- **Prometheus:** http://localhost:9090

### Daily Workflow

**Check status:**
```bash
make dev-status          # Cluster and deployment status
make dev-ports-status    # Port forwarding status
kubectl get pods -n housescanner-dev
```

**View logs:**
```bash
# Using kubectl
kubectl logs -f deployment/housescanner-backend -n housescanner-dev
kubectl logs -f deployment/housescanner-agents-service -n housescanner-dev
kubectl logs -f statefulset/housescanner-postgres -n housescanner-dev

# Using make (shortcut)
make dev-logs service=backend
make dev-logs service=agents
make dev-logs  # All services
```

**Code changes:**
```bash
# Stop port forwarding
make dev-ports-stop

# Rebuild and redeploy
make dev-upgrade

# Restart port forwarding
make dev-ports
```

**Clean rebuild:**
```bash
make dev-ports-stop
make dev-clean        # Clean deployment (keeps Minikube)
make dev-setup        # Rebuild everything
make dev-ports
```

**Complete teardown:**
```bash
make dev-ports-stop
make dev-clean-all    # Deletes Minikube cluster
```

**Nuclear option (delete cluster):**
```bash
make dev-nuke         # Deletes housescanner-dev cluster completely
make dev-setup        # Recreate from scratch
make dev-ports
```

### Monitoring (Prometheus + Grafana)

The dev setup includes a complete monitoring stack:

**Access Grafana:**
```bash
# Already accessible via port-forwarding
open http://localhost:3002

# Or use make command
make monitoring-grafana env=dev
```

**Credentials:** admin/admin123

**Pre-built Dashboards:**
1. **Kubernetes / Compute Resources / Cluster** - Overall cluster health and resource usage
2. **Kubernetes / Compute Resources / Namespace (Pods)** - Per-namespace resource breakdown
3. **Kubernetes / Compute Resources / Node (Pods)** - Node-level metrics and capacity
4. **Kubernetes / Networking / Cluster** - Network traffic, bandwidth, packet rates
5. **Kubernetes / Persistent Volumes** - Storage usage and capacity
6. **Node Exporter / Nodes** - Detailed node-level system metrics

**What You Should See in Grafana:**
- 📊 Real-time CPU/memory graphs for all pods in `housescanner-dev` namespace
- 📈 Network I/O charts (ingress/egress traffic)
- 🔄 Pod status, restart counts, and uptime
- 📦 Resource utilization vs requests/limits
- 💾 Disk I/O and storage metrics
- 🕒 Historical trends (7-day retention in dev)

**Prometheus Metrics:**
```bash
open http://localhost:9090
```

**Key Metrics Available:**

Active monitoring targets:
- ✅ Kubernetes API Server (cluster control plane)
- ✅ CoreDNS (DNS service)
- ✅ Kube Proxy (networking)
- ✅ Kube State Metrics (cluster state)
- ✅ Node Exporter (node-level metrics)

Container & Pod metrics:
- `container_cpu_usage_seconds_total` - CPU usage by container
- `container_memory_working_set_bytes` - Memory usage by container
- `container_network_receive_bytes_total` - Network ingress
- `container_network_transmit_bytes_total` - Network egress
- `kube_pod_container_status_restarts_total` - Pod restart count
- `kube_pod_status_phase` - Pod lifecycle state

**Example Queries:**
```promql
# CPU usage by pod (last 5 minutes)
rate(container_cpu_usage_seconds_total{namespace="housescanner-dev"}[5m])

# Memory usage by pod
container_memory_working_set_bytes{namespace="housescanner-dev"}

# Pod restart count
kube_pod_container_status_restarts_total{namespace="housescanner-dev"}

# Network traffic by pod
rate(container_network_receive_bytes_total{namespace="housescanner-dev"}[5m])
```

**Uninstall monitoring (optional):**
```bash
make monitoring-uninstall env=dev
```

### Configuration Files

**Dev configurations:**
- `k8s/environments/dev.yaml` - Base dev config (Ingress hostnames)
- `k8s/environments/dev.local.yaml` - Localhost overrides (port-forwarding)
- `k8s/environments/dev.secrets.yaml` - Secrets (not in git)

**Build configuration:**
- Frontend built with `VITE_API_BASE_URL=http://localhost:3000/api/v1`
- Backend gets `CORS_ORIGIN=http://localhost:3001,http://localhost:3000`
- MinIO public URL: `http://localhost:9000/housescanner`

### Architecture Details

**Why localhost URLs?**

The dev environment uses port-forwarding instead of Ingress because:
1. **Simpler** - No /etc/hosts editing or minikube tunnel
2. **More reliable** - Works on all OS without sudo
3. **Better isolation** - Each developer has their own ports
4. **Easier debugging** - Direct service access

**How it works:**
1. **Build time:** Frontend compiled with localhost API URLs
2. **Deploy time:** Backend/Agents get localhost CORS from ConfigMap
3. **Runtime:** Port-forward exposes services on localhost
4. **Access:** Browser → localhost:3001 → localhost:3000 API

### Resource Allocation

**Minikube:**
- RAM: 8GB
- CPUs: 4
- Disk: 20GB

**Pods:**
- PostgreSQL: 256Mi RAM
- Redis: 64Mi RAM
- MinIO: 128Mi RAM
- Backend: 256Mi RAM
- Agents: 512Mi RAM
- Frontend: 64Mi RAM
- Monitoring: ~600Mi RAM

**Total:** ~2GB RAM used

---

## Makefile Commands Reference

The project includes a comprehensive Makefile to simplify common tasks. Run `make help` to see all available commands.

### Essential Development Commands

**Setup & Deployment:**
```bash
make dev-setup           # Complete setup: start minikube, build, deploy, install monitoring
make dev-build           # Build Docker images with localhost URLs
make dev-deploy          # Deploy to minikube (assumes images are built)
make dev-upgrade         # Rebuild images and redeploy (after code changes)
```

**Port Forwarding:**
```bash
make dev-ports           # Start port-forwarding for all services
make dev-ports-stop      # Stop all port-forwarding
make dev-ports-status    # Check which ports are forwarded
```

**Status & Monitoring:**
```bash
make dev-status          # Show cluster, pods, and service status
make dev-logs            # View logs from all services
make dev-logs service=backend    # View specific service logs
make dev-logs service=agents     # View AI agents logs
```

**Cleanup:**
```bash
make dev-clean           # Remove deployment (keeps minikube running)
make dev-clean-all       # Stop minikube cluster
make dev-nuke            # Delete minikube cluster completely
```

**Database & Storage:**
```bash
make dev-shell service=postgres   # Open PostgreSQL shell
make dev-shell service=redis      # Open Redis CLI
make dev-shell service=backend    # Shell into backend pod
make minio-console                # Show MinIO credentials
```

**Monitoring:**
```bash
make monitoring-install env=dev   # Install Prometheus + Grafana
make monitoring-grafana env=dev   # Open Grafana dashboard
make monitoring-uninstall env=dev # Uninstall monitoring stack
```

**Minikube Management:**
```bash
make minikube-start      # Start minikube cluster
make minikube-stop       # Stop minikube cluster
make minikube-delete     # Delete minikube cluster
```

### Common Workflows

**Initial setup:**
```bash
make dev-setup && make dev-ports
```

**After code changes:**
```bash
make dev-ports-stop
make dev-upgrade
make dev-ports
```

**View application logs:**
```bash
make dev-logs service=backend
```

**Database operations:**
```bash
make dev-shell service=postgres
# Inside shell: \dt to list tables, \q to exit
```

**Complete restart:**
```bash
make dev-clean-all
make dev-setup
make dev-ports
```

---

## Troubleshooting

### Docker Compose Issues

**Port already in use:**
```bash
# Find what's using the port
lsof -i :3000

# Stop the process or change docker-compose.dev.yml ports
```

**Database connection failed:**
```bash
# Check PostgreSQL is running
docker compose -f docker-compose.dev.yml ps postgres

# View logs
docker compose -f docker-compose.dev.yml logs postgres

# Restart database
docker compose -f docker-compose.dev.yml restart postgres
```

**MinIO images not loading:**
```bash
# Check MinIO is running and accessible
curl http://localhost:9000/minio/health/live

# Check CORS settings
docker compose -f docker-compose.dev.yml logs backend | grep CORS
```

### Kubernetes Issues

**Pods not starting:**
```bash
# Check pod status
kubectl get pods -n housescanner-dev

# Describe failing pod
kubectl describe pod <pod-name> -n housescanner-dev

# View logs
kubectl logs <pod-name> -n housescanner-dev
```

**Port-forwarding stopped:**
```bash
# Check status
make dev-ports-status

# Kill all and restart
make dev-ports-stop
make dev-ports

# Or manually
pkill -f "kubectl port-forward"
make dev-ports
```

**Frontend shows ERR_CONNECTION_REFUSED:**

The frontend might have cached JavaScript with old URLs. Hard refresh:
- Chrome/Edge: `Cmd+Shift+R` (Mac) or `Ctrl+Shift+R` (Windows)
- Firefox: `Cmd+Shift+R` (Mac) or `Ctrl+F5` (Windows)

Or rebuild:
```bash
make dev-upgrade
make dev-ports
```

**CORS errors:**
```bash
# Check backend CORS config
kubectl get configmap housescanner-config -n housescanner-dev -o yaml | grep CORS

# Should show: http://localhost:3001,http://localhost:3000

# If wrong, redeploy
make dev-upgrade
```

**Images failing to load:**
```bash
# Check MinIO pod
kubectl get pods -n housescanner-dev -l app.kubernetes.io/component=minio

# Test MinIO health
curl http://localhost:9000/minio/health/live

# Check port-forward is running
ps aux | grep "port-forward.*minio"
```

**Minikube won't start:**
```bash
# Check Docker Desktop is running
docker ps

# Delete and recreate cluster
minikube delete -p housescanner-dev
make dev-setup
```

**Out of disk space:**
```bash
# Clean Docker
docker system prune -a --volumes

# Clean Minikube
minikube delete -p housescanner-dev
make dev-setup
```

### General Issues

**OpenAI API errors:**
```bash
# Verify API key is set
cat agents-service/.env | grep OPENAI_API_KEY

# Or in Kubernetes
kubectl get secret housescanner-secrets -n housescanner-dev -o jsonpath='{.data.OPENAI_API_KEY}' | base64 -d
```

**LangSmith not logging:**
```bash
# Check LangChain API key
cat agents-service/.env | grep LANGCHAIN_API_KEY

# Enable tracing
# In agents-service/.env:
LANGCHAIN_TRACING_V2=true
LANGCHAIN_PROJECT=house-check
```

---

## Summary

### Docker Compose (Quick & Simple)

```bash
# Start
cd ansible && ansible-playbook dev-infra-setup.yml
cd .. && docker compose -f docker-compose.dev.yml up -d

# Access
open http://localhost:5173

# Stop
docker compose -f docker-compose.dev.yml down
```

### Kubernetes (Production-like)

```bash
# Start
make dev-setup && make dev-ports

# Access
open http://localhost:3001

# Stop
make dev-ports-stop && make dev-clean-all
```

**Recommended:** Start with Docker Compose for quick development, move to Kubernetes for production-like testing.
