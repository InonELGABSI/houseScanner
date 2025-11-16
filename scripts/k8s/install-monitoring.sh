#!/bin/bash

# =============================================================================
# Install Prometheus & Grafana Monitoring Stack
# =============================================================================
# This script installs the kube-prometheus-stack (Prometheus + Grafana)
# Works for both dev (Minikube) and prod (EKS)
#
# Usage:
#   ./scripts/k8s/install-monitoring.sh dev
#   ./scripts/k8s/install-monitoring.sh prod

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Get environment (dev or prod)
ENV=${1:-dev}

if [ "$ENV" != "dev" ] && [ "$ENV" != "prod" ]; then
    echo -e "${RED}[ERROR]${NC} Invalid environment. Use 'dev' or 'prod'"
    exit 1
fi

NAMESPACE="monitoring-${ENV}"
RELEASE_NAME="monitoring"

echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  Installing Monitoring Stack (Prometheus + Grafana)${NC}"
echo -e "${GREEN}  Environment: ${ENV}${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
echo ""

# Add Helm repo
echo -e "${YELLOW}[1/4]${NC} Adding Helm repository..."
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>/dev/null || true
helm repo update

# Create namespace
echo -e "${YELLOW}[2/4]${NC} Creating namespace: ${NAMESPACE}..."
kubectl create namespace ${NAMESPACE} 2>/dev/null || echo "Namespace already exists"

# Set values based on environment
if [ "$ENV" = "dev" ]; then
    # Development: Smaller resources, NodePort access
    echo -e "${YELLOW}[3/4]${NC} Installing for development (Minikube)..."
    helm upgrade --install ${RELEASE_NAME} prometheus-community/kube-prometheus-stack \
        --namespace ${NAMESPACE} \
        --set grafana.adminPassword=admin123 \
        --set grafana.service.type=NodePort \
        --set grafana.service.nodePort=32000 \
        --set prometheus.service.type=NodePort \
        --set prometheus.service.nodePort=32090 \
        --set prometheus.prometheusSpec.retention=7d \
        --set prometheus.prometheusSpec.resources.requests.memory=400Mi \
        --set prometheus.prometheusSpec.resources.limits.memory=800Mi \
        --set grafana.resources.requests.memory=128Mi \
        --set grafana.resources.limits.memory=256Mi \
        --set alertmanager.enabled=false \
        --wait
else
    # Production: Larger resources, LoadBalancer access
    echo -e "${YELLOW}[3/4]${NC} Installing for production (EKS)..."
    helm upgrade --install ${RELEASE_NAME} prometheus-community/kube-prometheus-stack \
        --namespace ${NAMESPACE} \
        --set grafana.adminPassword=admin123 \
        --set grafana.service.type=LoadBalancer \
        --set prometheus.service.type=ClusterIP \
        --set prometheus.prometheusSpec.retention=15d \
        --set prometheus.prometheusSpec.resources.requests.memory=1Gi \
        --set prometheus.prometheusSpec.resources.limits.memory=2Gi \
        --set grafana.resources.requests.memory=256Mi \
        --set grafana.resources.limits.memory=512Mi \
        --set alertmanager.enabled=true \
        --wait
fi

echo -e "${YELLOW}[4/4]${NC} Verifying installation..."
sleep 5
kubectl get pods -n ${NAMESPACE}

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  Monitoring Stack Installed Successfully!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
echo ""

if [ "$ENV" = "dev" ]; then
    echo -e "${YELLOW}Access Grafana:${NC}"
    echo "  Option 1 (Port Forward):"
    echo "    kubectl port-forward -n ${NAMESPACE} svc/${RELEASE_NAME}-grafana 3002:80"
    echo "    Then open: http://localhost:3002"
    echo ""
    echo "  Option 2 (NodePort - Minikube):"
    echo "    minikube service ${RELEASE_NAME}-grafana -n ${NAMESPACE} --profile housescanner-dev"
    echo ""
    echo -e "${YELLOW}Access Prometheus:${NC}"
    echo "  kubectl port-forward -n ${NAMESPACE} svc/${RELEASE_NAME}-kube-prometheus-prometheus 9090:9090"
    echo "  Then open: http://localhost:9090"
    echo ""
else
    echo -e "${YELLOW}Access Grafana:${NC}"
    echo "  Getting LoadBalancer URL..."
    kubectl get svc -n ${NAMESPACE} ${RELEASE_NAME}-grafana -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
    echo ""
    echo ""
    echo -e "${YELLOW}Access Prometheus:${NC}"
    echo "  kubectl port-forward -n ${NAMESPACE} svc/${RELEASE_NAME}-kube-prometheus-prometheus 9090:9090"
    echo "  Then open: http://localhost:9090"
    echo ""
fi

echo -e "${YELLOW}Credentials:${NC}"
echo "  Username: admin"
echo "  Password: admin123"
echo ""
echo -e "${YELLOW}Pre-installed Dashboards:${NC}"
echo "  - Kubernetes Cluster Overview"
echo "  - Node Exporter"
echo "  - Pod Resources"
echo "  - Persistent Volumes"
echo ""
echo -e "${GREEN}Next Steps:${NC}"
echo "  1. Access Grafana and explore dashboards"
echo "  2. Add ServiceMonitors for your apps (optional)"
echo "  3. Configure alerts (optional)"
echo ""
