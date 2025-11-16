#!/bin/bash

# =============================================================================
# HouseScanner Logs Script
# =============================================================================
# View logs from HouseScanner services running in Kubernetes

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuration
ENV=${1:-dev}
NAMESPACE="housescanner-$ENV"

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Main services to show logs for
SERVICES=(
    "client-pwa"
    "backend" 
    "agents-service"
)

# Show logs for a specific service
show_service_logs() {
    local service="$1"
    local deployment="housescanner-$service"
    
    log_info "Logs for $service:"
    echo "=================================="
    
    if kubectl get deployment "$deployment" -n "$NAMESPACE" >/dev/null 2>&1; then
        kubectl logs -f deployment/"$deployment" -n "$NAMESPACE" --tail=50
    else
        log_error "Deployment $deployment not found"
        return 1
    fi
}

# Show logs for all services
show_all_logs() {
    log_info "Showing logs for all HouseScanner services in $ENV environment"
    
    # Check if namespace exists
    if ! kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; then
        log_error "Namespace $NAMESPACE not found"
        log_info "Deploy first with: make dev-start"
        exit 1
    fi
    
    # Show recent events first
    log_info "Recent events in $NAMESPACE:"
    kubectl get events --namespace "$NAMESPACE" --sort-by='.lastTimestamp' | tail -10
    echo ""
    
    # Follow logs from all services (requires stern or kubectl logs)
    if command -v stern >/dev/null 2>&1; then
        log_info "Following logs with stern..."
        stern "housescanner-.*" --namespace "$NAMESPACE" --tail 10
    else
        log_info "Following logs with kubectl (install stern for better experience)..."
        # Show logs from all deployments
        for service in "${SERVICES[@]}"; do
            echo "--- $service ---"
            kubectl logs deployment/"housescanner-$service" -n "$NAMESPACE" --tail=10 --prefix=true 2>/dev/null || true
        done
        
        log_info "To follow live logs, install stern: https://github.com/stern/stern"
    fi
}

# Show specific pod logs
show_pod_logs() {
    local pod_name="$1"
    
    log_info "Logs for pod: $pod_name"
    kubectl logs "$pod_name" -n "$NAMESPACE" -f --tail=100
}

# List available pods
list_pods() {
    log_info "Available pods in $NAMESPACE:"
    kubectl get pods -n "$NAMESPACE" -o wide
}

# Handle arguments
case "${1:-all}" in
    all)
        show_all_logs
        ;;
    client-pwa|backend|agents-service)
        show_service_logs "$1"
        ;;
    pods)
        list_pods
        ;;
    pod)
        if [[ -z "${2:-}" ]]; then
            log_error "Pod name required"
            log_info "Usage: $0 pod <pod-name>"
            exit 1
        fi
        show_pod_logs "$2"
        ;;
    -h|--help)
        cat << 'EOF'
HouseScanner Logs Script

USAGE:
    ./logs.sh [SERVICE|COMMAND]

SERVICES:
    all           Show logs from all services (default)
    client-pwa    Show frontend logs
    backend       Show backend API logs  
    agents-service Show AI agents logs

COMMANDS:
    pods          List all pods
    pod <name>    Show logs for specific pod

EXAMPLES:
    ./logs.sh                    # All services
    ./logs.sh backend            # Backend only
    ./logs.sh pods               # List pods
    ./logs.sh pod backend-abc123 # Specific pod
EOF
        ;;
    *)
        if kubectl get pods "$1" -n "$NAMESPACE" >/dev/null 2>&1; then
            show_pod_logs "$1"
        else
            log_error "Unknown service or pod: $1"
            log_info "Use --help for usage information"
            exit 1
        fi
        ;;
esac