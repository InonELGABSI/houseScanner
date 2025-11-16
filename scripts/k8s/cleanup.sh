#!/bin/bash

# =============================================================================
# HouseScanner Cleanup Script
# =============================================================================
# Clean up HouseScanner deployment and optionally minikube resources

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
HELM_RELEASE_NAME="housescanner"

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Clean up Helm release
cleanup_helm() {
    log_info "Cleaning up Helm release: $HELM_RELEASE_NAME"
    
    if helm status "$HELM_RELEASE_NAME" -n "$NAMESPACE" >/dev/null 2>&1; then
        helm uninstall "$HELM_RELEASE_NAME" -n "$NAMESPACE"
        log_success "Helm release uninstalled"
    else
        log_info "Helm release not found, skipping..."
    fi
}

# Clean up namespace
cleanup_namespace() {
    log_info "Cleaning up namespace: $NAMESPACE"
    
    if kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; then
        kubectl delete namespace "$NAMESPACE" --ignore-not-found=true
        log_success "Namespace deleted"
        
        # Wait for namespace to be fully deleted
        log_info "Waiting for namespace to be fully deleted..."
        while kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; do
            sleep 2
        done
        log_success "Namespace fully cleaned up"
    else
        log_info "Namespace not found, skipping..."
    fi
}

# Clean up port forwards
cleanup_port_forwards() {
    log_info "Cleaning up port forwards..."
    
    # Stop any active port forwards
    pkill -f "kubectl port-forward.*$NAMESPACE" 2>/dev/null || true
    
    # Remove PID files
    rm -f /tmp/housescanner-pf-*.pid 2>/dev/null || true
    
    log_success "Port forwards cleaned up"
}

# Clean up Docker images (dev only)
cleanup_docker_images() {
    if [[ "$ENV" != "dev" ]]; then
        return 0
    fi
    
    log_info "Cleaning up Docker images..."
    
    # Switch to minikube docker if available
    if command -v minikube >/dev/null 2>&1 && minikube status -p housescanner-dev >/dev/null 2>&1; then
        eval "$(minikube docker-env -p housescanner-dev)"
        log_info "Using minikube Docker environment"
    fi
    
    # Remove HouseScanner images
    local images
    images=$(docker images --format "{{.Repository}}:{{.Tag}}" | grep "housescanner-" || true)
    
    if [[ -n "$images" ]]; then
        echo "$images" | xargs docker rmi -f 2>/dev/null || true
        log_success "HouseScanner images removed"
    else
        log_info "No HouseScanner images found"
    fi
    
    # Clean up dangling images
    docker image prune -f >/dev/null 2>&1 || true
}

# Clean up persistent volumes (dev only)
cleanup_volumes() {
    if [[ "$ENV" != "dev" ]]; then
        return 0
    fi
    
    log_info "Cleaning up persistent volumes..."
    
    # Delete PVCs (this will also delete PVs in minikube)
    local pvcs
    pvcs=$(kubectl get pvc -n "$NAMESPACE" -o name 2>/dev/null || true)
    
    if [[ -n "$pvcs" ]]; then
        echo "$pvcs" | xargs kubectl delete -n "$NAMESPACE" --ignore-not-found=true
        log_success "Persistent volumes cleaned up"
    else
        log_info "No persistent volumes found"
    fi
}

# Standard cleanup (app only)
cleanup_app() {
    log_info "Cleaning up HouseScanner application"
    echo "========================================"
    
    cleanup_port_forwards
    cleanup_helm
    cleanup_namespace
    
    echo "========================================"
    log_success "Application cleanup completed"
}

# Full cleanup (app + infrastructure)
cleanup_full() {
    log_warning "Performing FULL cleanup (including data and images)"
    echo "========================================"
    
    cleanup_port_forwards
    cleanup_volumes
    cleanup_helm
    cleanup_namespace
    cleanup_docker_images
    
    echo "========================================"
    log_success "Full cleanup completed"
}

# Nuclear cleanup (everything including minikube)
cleanup_nuclear() {
    if [[ "$ENV" != "dev" ]]; then
        log_error "Nuclear cleanup only available for dev environment"
        exit 1
    fi
    
    log_warning "NUCLEAR cleanup - this will destroy the entire minikube cluster!"
    echo "This will delete:"
    echo "  - All HouseScanner resources"
    echo "  - All persistent data"
    echo "  - All Docker images"
    echo "  - The entire minikube cluster"
    echo ""
    
    read -p "Are you absolutely sure? Type 'nuclear' to confirm: " -r
    if [[ "$REPLY" != "nuclear" ]]; then
        log_info "Cancelled - not performing nuclear cleanup"
        exit 0
    fi
    
    log_warning "Performing NUCLEAR cleanup..."
    echo "========================================"
    
    cleanup_port_forwards
    
    if command -v minikube >/dev/null 2>&1; then
        log_info "Deleting minikube cluster..."
        minikube delete -p housescanner-dev 2>/dev/null || true
        log_success "Minikube cluster destroyed"
    fi
    
    echo "========================================"
    log_success "Nuclear cleanup completed - everything is gone!"
}

# Interactive cleanup menu
interactive_cleanup() {
    echo "HouseScanner Cleanup Options:"
    echo "=============================="
    echo "1) App only      - Remove HouseScanner deployment"
    echo "2) Full          - Remove app + data + images"  
    echo "3) Nuclear       - Remove everything + minikube cluster"
    echo "4) Cancel"
    echo ""
    
    read -p "Choose option (1-4): " -n 1 -r
    echo ""
    
    case $REPLY in
        1)
            cleanup_app
            ;;
        2)
            cleanup_full
            ;;
        3)
            cleanup_nuclear
            ;;
        4)
            log_info "Cancelled"
            exit 0
            ;;
        *)
            log_error "Invalid option"
            exit 1
            ;;
    esac
}

# Handle arguments
case "${1:-interactive}" in
    app)
        cleanup_app
        ;;
    full)
        cleanup_full
        ;;
    nuclear)
        cleanup_nuclear
        ;;
    interactive)
        interactive_cleanup
        ;;
    -h|--help)
        cat << 'EOF'
HouseScanner Cleanup Script

USAGE:
    ./cleanup.sh [TYPE]

CLEANUP TYPES:
    app           Clean up HouseScanner deployment only
    full          Clean up app + persistent data + images
    nuclear       Clean up everything + destroy minikube cluster (dev only)
    interactive   Show interactive cleanup menu (default)

EXAMPLES:
    ./cleanup.sh                # Interactive menu
    ./cleanup.sh app            # Remove deployment only
    ./cleanup.sh full           # Remove everything except cluster
    ./cleanup.sh nuclear        # Destroy everything (dev only)

WARNING: 'full' and 'nuclear' options will delete all data permanently!
EOF
        ;;
    *)
        log_error "Unknown cleanup type: $1"
        log_info "Use --help for usage information"
        exit 1
        ;;
esac