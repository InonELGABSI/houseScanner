#!/bin/bash

# =============================================================================
# Minikube Start Script for HouseScanner Development
# =============================================================================
# This script starts minikube with optimal settings for HouseScanner development
# and enables required addons for the application to work properly.

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Logging functions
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

# Configuration
MINIKUBE_PROFILE="housescanner-dev"
KUBERNETES_VERSION="v1.28.3"
MEMORY="4096mb"
CPUS="2"
DRIVER="docker"  # Use docker driver by default
REGISTRY_PORT="64494"  # Registry addon port for docker driver (default 5000 not available)

# Check if minikube is installed
check_minikube() {
    if ! command -v minikube >/dev/null 2>&1; then
        log_error "Minikube is not installed"
        log_info "Install minikube: https://minikube.sigs.k8s.io/docs/start/"
        exit 1
    fi
    log_success "Minikube is installed"
}

# Detect best driver for the platform
detect_driver() {
    local detected_driver="$DRIVER"
    
    case "$(uname -s)" in
        Darwin)  # macOS
            if command -v hyperkit >/dev/null 2>&1; then
                detected_driver="hyperkit"
            elif command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
                detected_driver="docker"
            fi
            ;;
        Linux)
            if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
                detected_driver="docker"
            elif command -v kvm2 >/dev/null 2>&1; then
                detected_driver="kvm2"
            fi
            ;;
    esac
    
    log_info "Using driver: $detected_driver"
    DRIVER="$detected_driver"
}

# Start minikube if not running
start_minikube() {
    log_info "Checking minikube status..."
    
    # Check if profile exists and is running
    if minikube status -p "$MINIKUBE_PROFILE" >/dev/null 2>&1; then
        local status
        status=$(minikube status -p "$MINIKUBE_PROFILE" --format='{{.Host}}')
        
        if [[ "$status" == "Running" ]]; then
            log_success "Minikube profile '$MINIKUBE_PROFILE' is already running"
            return 0
        else
            log_info "Minikube profile exists but is not running. Starting..."
        fi
    else
        log_info "Creating new minikube profile: $MINIKUBE_PROFILE"
    fi
    
    # Start minikube with HouseScanner-specific configuration
    log_info "Starting minikube with configuration:"
    log_info "  Profile: $MINIKUBE_PROFILE"
    log_info "  Kubernetes: $KUBERNETES_VERSION"
    log_info "  Memory: $MEMORY"
    log_info "  CPUs: $CPUS"
    log_info "  Driver: $DRIVER"
    
    local start_args=(
        --profile="$MINIKUBE_PROFILE"
        --kubernetes-version="$KUBERNETES_VERSION"
        --memory="$MEMORY"
        --cpus="$CPUS"
        --driver="$DRIVER"
        --disk-size="20gb"
        --container-runtime="docker"
        --wait=apiserver,system_pods,default_sa
        --wait-timeout=10m0s
        --extra-config="kubelet.housekeeping-interval=10s"
        --extra-config="kubelet.image-gc-high-threshold=90"
        --extra-config="kubelet.image-gc-low-threshold=80"
    )

    if [[ "$DRIVER" != "docker" ]]; then
        log_info "Enabling Calico CNI for driver $DRIVER"
        start_args+=(--network-plugin="cni" --cni="calico")
    else
        log_info "Skipping custom CNI for docker driver (uses built-in bridge)"
    fi

    minikube start "${start_args[@]}"
    
    log_success "Minikube started successfully"
}

wait_for_apiserver() {
    log_info "Waiting for Kubernetes API to become reachable..."

    local -i attempts=0
    local -i max_attempts=60

    until minikube -p "$MINIKUBE_PROFILE" kubectl -- get nodes >/dev/null 2>&1; do
        attempts+=1
        echo -n "."
        if (( attempts >= max_attempts )); then
            echo ""
            log_error "Kubernetes API did not become ready in time"
            log_info "Try: minikube logs -p $MINIKUBE_PROFILE"
            log_info "If this persists, try running with --reset to clean the cluster first."
            exit 1
        fi
        sleep 5
    done
    echo ""

    log_success "Kubernetes API is reachable"
}

# Enable required addons
enable_addons() {
    log_info "Enabling required minikube addons..."
    
    # Essential addons for HouseScanner (storage-provisioner is already enabled by default)
    local addons=(
        "metrics-server"    # For resource monitoring
    )
    
    # Optional addons (enable if available, don't wait for verification)
    local optional_addons=(
        "dashboard"         # Kubernetes dashboard
    )
    
    for addon in "${addons[@]}"; do
        log_info "Enabling addon: $addon"
        # Check if already enabled
        if minikube addons list -p "$MINIKUBE_PROFILE" 2>/dev/null | grep -q "$addon.*enabled"; then
            log_success "Addon $addon already enabled"
            continue
        fi
        # Enable without waiting for verification (run in background with timeout)
        (timeout 30 minikube addons enable "$addon" -p "$MINIKUBE_PROFILE" >/dev/null 2>&1 &)
        log_success "Requested enable for addon: $addon"
    done
    
    # Enable optional addons (don't fail if they don't exist, run in background to avoid hanging)
    for addon in "${optional_addons[@]}"; do
        log_info "Attempting to enable optional addon: $addon"
        # Check if already enabled
        if minikube addons list -p "$MINIKUBE_PROFILE" 2>/dev/null | grep -q "$addon.*enabled"; then
            log_success "Optional addon $addon already enabled"
            continue
        fi
        # Just fire and forget - don't wait
        (minikube addons enable "$addon" -p "$MINIKUBE_PROFILE" >/dev/null 2>&1 &)
        log_warning "Optional addon queued: $addon (continuing without waiting)"
    done
    
    log_success "Addon configuration completed"
}

# Configure kubectl context
configure_kubectl() {
    log_info "Configuring kubectl context..."
    
    # Set the kubectl context to the minikube profile
    kubectl config use-context "$MINIKUBE_PROFILE"
    
    # Verify connection
    if kubectl cluster-info >/dev/null 2>&1; then
        log_success "kubectl configured successfully"
        
        # Show cluster info
        local cluster_ip
        cluster_ip=$(minikube ip -p "$MINIKUBE_PROFILE")
        log_info "Cluster IP: $cluster_ip"
        
        local kubernetes_version
        kubernetes_version=$(kubectl version -o json 2>/dev/null | grep -o '"gitVersion":"[^"]*"' | head -1 | cut -d'"' -f4 || echo "unknown")
        log_info "Kubernetes version: $kubernetes_version"
    else
        log_error "Failed to configure kubectl"
        return 1
    fi
}

# Configure local DNS (for *.local domains)
configure_local_dns() {
    log_info "Configuring local DNS for development domains..."
    
    local minikube_ip
    minikube_ip=$(minikube ip -p "$MINIKUBE_PROFILE")
    
    # Create hosts entries for local development
    local hosts_entries=(
        "housescanner.dev.local"
        "api.housescanner.dev.local"
        "agents.housescanner.dev.local"
        "minio.housescanner.dev.local"
    )
    
    log_info "To access HouseScanner locally, add these entries to your /etc/hosts file:"
    for host in "${hosts_entries[@]}"; do
        echo "$minikube_ip $host"
    done
    
    log_warning "Note: You'll need to manually add these entries to /etc/hosts or use minikube tunnel"
    log_info "Alternative: Run 'minikube tunnel -p $MINIKUBE_PROFILE' in another terminal"
}

# Wait for system pods to be ready
wait_for_system_pods() {
    log_info "Waiting for system pods to be ready..."
    
    # Wait for ingress controller (only the main controller, not admission jobs)
    log_info "Waiting for ingress controller..."
    if kubectl wait --for=condition=ready pod \
        -l app.kubernetes.io/component=controller \
        -n ingress-nginx \
        --timeout=300s 2>/dev/null; then
        log_success "Ingress controller is ready"
    else
        log_warning "Ingress controller not ready yet (this is okay if pods are still starting)"
    fi
    
    # Wait for metrics server
    log_info "Waiting for metrics server..."
    if kubectl wait --for=condition=ready pod \
        -l k8s-app=metrics-server \
        -n kube-system \
        --timeout=300s 2>/dev/null; then
        log_success "Metrics server is ready"
    else
        log_warning "Metrics server not ready yet (this is okay if pods are still starting)"
    fi
    
    log_success "System pods check completed"
}

# Show useful information
show_info() {
    log_success "Minikube setup completed successfully!"
    echo ""
    log_info "Useful commands:"
    echo "  kubectl get pods --all-namespaces    # List all pods"
    echo "  kubectl get services --all-namespaces # List all services"
    echo "  minikube dashboard -p $MINIKUBE_PROFILE # Open Kubernetes dashboard"
    echo "  minikube tunnel -p $MINIKUBE_PROFILE   # Enable LoadBalancer services"
    echo ""
    log_info "Registry access:"
    echo "  Registry port: $REGISTRY_PORT (docker driver uses non-standard port)"
    echo "  Point Docker to registry: localhost:$REGISTRY_PORT"
    echo "  Example: docker tag myimage:latest localhost:$REGISTRY_PORT/myimage:latest"
    echo "  Example: docker push localhost:$REGISTRY_PORT/myimage:latest"
    echo ""
    log_info "HouseScanner deployment:"
    echo "  make dev-start                       # Deploy HouseScanner"
    echo "  make dev-logs                        # View application logs"
    echo "  make dev-status                      # Check deployment status"
    echo ""
    log_info "Docker environment:"
    echo "  eval \$(minikube docker-env -p $MINIKUBE_PROFILE)  # Use minikube Docker"
    echo "  docker images                        # List images in minikube"
}

# Cleanup function
cleanup() {
    local force=${2:-false}
    if [[ "${1:-}" == "stop" ]]; then
        log_info "Stopping minikube profile: $MINIKUBE_PROFILE"
        minikube stop -p "$MINIKUBE_PROFILE"
        log_success "Minikube stopped"
    elif [[ "${1:-}" == "delete" ]]; then
        log_warning "Deleting minikube profile: $MINIKUBE_PROFILE"
        if [[ "$force" != "true" ]]; then
            read -p "Are you sure? This will delete all data! (y/N): " -n 1 -r
            echo
            if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                log_info "Cancelled"
                return
            fi
        fi
        minikube delete -p "$MINIKUBE_PROFILE"
        log_success "Minikube profile deleted"
    fi
}

# Main function
main() {
    local reset_mode=false
    for arg in "$@"; do
        if [[ "$arg" == "--reset" ]]; then
            reset_mode=true
            break
        fi
    done

    log_info "Starting HouseScanner development environment with minikube"
    echo "================================================================"
    
    if [[ "$reset_mode" == "true" ]]; then
        log_warning "Reset requested. Cleaning up existing cluster..."
        cleanup delete true
    fi
    
    check_minikube
    detect_driver
    start_minikube
    wait_for_apiserver
    enable_addons
    configure_kubectl
    wait_for_system_pods
    configure_local_dns
    
    echo "================================================================"
    show_info
}

# Handle arguments
case "${1:-start}" in
    start)
        if [ -n "${1:-}" ]; then
            shift
        fi
        main "$@"
        ;;
    reset)
        main --reset
        ;;
    stop)
        cleanup stop
        ;;
    delete|destroy)
        cleanup delete
        ;;
    status)
        minikube status -p "$MINIKUBE_PROFILE" || log_warning "Minikube profile not found: $MINIKUBE_PROFILE"
        ;;
    ip)
        minikube ip -p "$MINIKUBE_PROFILE" 2>/dev/null || log_error "Minikube not running"
        ;;
    dashboard)
        log_info "Opening Kubernetes dashboard..."
        minikube dashboard -p "$MINIKUBE_PROFILE"
        ;;
    tunnel)
        log_info "Starting minikube tunnel (run in separate terminal)..."
        log_warning "This requires sudo privileges and should be run in a separate terminal"
        minikube tunnel -p "$MINIKUBE_PROFILE"
        ;;
    -h|--help)
        cat << 'EOF'
HouseScanner Minikube Management Script

USAGE:
    ./minikube-start.sh [COMMAND]

COMMANDS:
    start       Start minikube with HouseScanner configuration (default)
    stop        Stop the minikube cluster
    delete      Delete the minikube cluster and all data
    status      Show minikube cluster status
    ip          Show minikube cluster IP address
    dashboard   Open Kubernetes dashboard
    tunnel      Start minikube tunnel for LoadBalancer services

EXAMPLES:
    ./minikube-start.sh              # Start minikube
    ./minikube-start.sh status       # Check status
    ./minikube-start.sh stop         # Stop cluster
    ./minikube-start.sh delete       # Delete cluster

The script configures minikube with optimal settings for HouseScanner development
including ingress controller, metrics server, and local DNS configuration.
EOF
        ;;
    *)
        log_error "Unknown command: $1"
        log_info "Use --help for usage information"
        exit 1
        ;;
esac