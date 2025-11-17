#!/bin/bash

# =============================================================================
# HouseScanner Deployment Script
# =============================================================================
# This script deploys HouseScanner to Kubernetes using Helm.
# It supports both development (minikube) and production (managed cluster) environments.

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
ENV=${1:-dev}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

# Helm configuration
HELM_CHART_PATH="$PROJECT_ROOT/k8s/helm/housescanner"
HELM_VALUES_FILE="$PROJECT_ROOT/k8s/environments/$ENV.yaml"
HELM_RELEASE_NAME="housescanner"
NAMESPACE="housescanner-$ENV"

# Validate environment
validate_environment() {
    log_info "Validating environment: $ENV"
    
    # Check if environment config exists
    if [[ ! -f "$HELM_VALUES_FILE" ]]; then
        log_error "Environment configuration not found: $HELM_VALUES_FILE"
        log_info "Available environments:"
        find "$PROJECT_ROOT/k8s/environments" -name "*.yaml" -exec basename {} .yaml \; 2>/dev/null || true
        exit 1
    fi
    
    # Check if Helm chart exists
    if [[ ! -f "$HELM_CHART_PATH/Chart.yaml" ]]; then
        log_error "Helm chart not found: $HELM_CHART_PATH/Chart.yaml"
        exit 1
    fi
    
    # Validate Helm chart
    log_info "Validating Helm chart..."
    if helm lint "$HELM_CHART_PATH" -f "$HELM_VALUES_FILE" >/dev/null 2>&1; then
        log_success "Helm chart validation passed"
    else
        log_error "Helm chart validation failed"
        helm lint "$HELM_CHART_PATH" -f "$HELM_VALUES_FILE"
        exit 1
    fi
}

# Check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check kubectl
    if ! command -v kubectl >/dev/null 2>&1; then
        log_error "kubectl is not installed"
        exit 1
    fi
    
    # Check Helm
    if ! command -v helm >/dev/null 2>&1; then
        log_error "Helm is not installed"
        exit 1
    fi
    
    # Check cluster connectivity
    if ! kubectl cluster-info >/dev/null 2>&1; then
        log_error "Cannot connect to Kubernetes cluster"
        log_info "For dev: Start minikube with ./scripts/k8s/minikube-start.sh"
        log_info "For prod: Configure kubectl with your cluster credentials"
        exit 1
    fi
    
    local current_context
    current_context=$(kubectl config current-context)
    log_info "Using Kubernetes context: $current_context"
    
    # Environment-specific checks
    case "$ENV" in
        dev)
            if [[ "$current_context" != *"minikube"* ]] && [[ "$current_context" != *"housescanner-dev"* ]]; then
                log_warning "Current context doesn't look like a development cluster: $current_context"
                read -p "Continue anyway? (y/N): " -n 1 -r
                echo
                if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                    log_info "Cancelled"
                    exit 0
                fi
            fi
            ;;
        prod)
            if [[ "$current_context" == *"minikube"* ]]; then
                log_error "Cannot deploy to production using minikube context"
                log_info "Switch to your production cluster context first"
                exit 1
            fi
            ;;
    esac
    
    log_success "Prerequisites check passed"
}

# Setup namespace and RBAC
setup_namespace() {
    log_info "Setting up namespace: $NAMESPACE"
    
    # Check if namespace exists
    if kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; then
        log_info "Namespace '$NAMESPACE' already exists"
    else
        log_info "Creating namespace: $NAMESPACE"
        kubectl create namespace "$NAMESPACE"
        log_success "Created namespace: $NAMESPACE"
    fi
    
    # Label the namespace
    kubectl label namespace "$NAMESPACE" \
        app.kubernetes.io/name=housescanner \
        app.kubernetes.io/environment="$ENV" \
        --overwrite
    
    log_success "Namespace setup completed"
}

# Deploy using Helm
deploy_helm() {
    log_info "Deploying HouseScanner using Helm..."
    
    # Helm deployment arguments
    local helm_args=(
        upgrade
        --install
        --create-namespace
        --namespace "$NAMESPACE"
        --values "$HELM_VALUES_FILE"
        --timeout "10m"
        --wait
    )
    
    # Add environment-specific arguments
    case "$ENV" in
        dev)
            helm_args+=(
                --set "environment=dev"
                --set "features.enableDebug=true"
                --set "features.seedDatabase=true"
                --set "features.createBuckets=true"
            )
            ;;
        prod)
            helm_args+=(
                --set "environment=prod"
                --set "features.enableDebug=false"
                --set "features.seedDatabase=false"
                --set "features.createBuckets=false"
            )
            ;;
    esac
    
    # Add local values file if it exists (for personal overrides)
    local local_values_file="$PROJECT_ROOT/k8s/environments/$ENV.local.yaml"
    if [[ -f "$local_values_file" ]]; then
        log_info "Using local values file: $local_values_file"
        helm_args+=(--values "$local_values_file")
    fi
    
    # Add secrets file if it exists (for sensitive values)
    local secrets_file="$PROJECT_ROOT/k8s/environments/$ENV.secrets.yaml"
    if [[ -f "$secrets_file" ]]; then
        log_info "Using secrets file: $secrets_file"
        helm_args+=(--values "$secrets_file")
    fi
    
    # Show deployment command (for debugging)
    log_info "Helm command: helm ${helm_args[*]} $HELM_RELEASE_NAME $HELM_CHART_PATH"
    
    # Execute Helm deployment
    if helm "${helm_args[@]}" "$HELM_RELEASE_NAME" "$HELM_CHART_PATH"; then
        log_success "Helm deployment completed successfully"
    else
        log_error "Helm deployment failed"
        log_info "Check the logs above for details"
        
        # Show recent events for debugging
        log_info "Recent cluster events:"
        kubectl get events --namespace "$NAMESPACE" --sort-by='.lastTimestamp' | tail -10
        
        exit 1
    fi
}

# Wait for deployment to be ready
wait_for_deployment() {
    log_info "Waiting for deployment to be ready..."
    
    # Wait for all deployments to be ready
    local deployments=(
        "housescanner-client-pwa"
        "housescanner-backend" 
        "housescanner-agents-service"
    )
    
    # Add database deployments for local mode
    if [[ "$ENV" == "dev" ]]; then
        deployments+=(
            "housescanner-postgres"
            "housescanner-redis"
            "housescanner-minio"
        )
    fi
    
    for deployment in "${deployments[@]}"; do
        log_info "Waiting for $deployment to be ready..."
        
        # Check if deployment exists first
        if kubectl get deployment "$deployment" -n "$NAMESPACE" >/dev/null 2>&1; then
            kubectl rollout status deployment/"$deployment" -n "$NAMESPACE" --timeout=300s
            log_success "$deployment is ready"
        elif kubectl get statefulset "$deployment" -n "$NAMESPACE" >/dev/null 2>&1; then
            kubectl rollout status statefulset/"$deployment" -n "$NAMESPACE" --timeout=300s
            log_success "$deployment is ready"
        else
            log_warning "$deployment not found (may be conditional)"
        fi
    done
    
    log_success "All deployments are ready"
}

# Run post-deployment jobs
run_post_deployment() {
    log_info "Running post-deployment tasks..."
    
    # Wait for database migration job (if it exists)
    local migration_job="housescanner-prisma-migrate"
    if kubectl get job "$migration_job" -n "$NAMESPACE" >/dev/null 2>&1; then
        log_info "Waiting for database migration job..."
        kubectl wait --for=condition=complete job/"$migration_job" -n "$NAMESPACE" --timeout=300s
        log_success "Database migration completed"
    fi
    
    # Wait for MinIO bootstrap job (dev only)
    if [[ "$ENV" == "dev" ]]; then
        local minio_job="housescanner-minio-bootstrap"
        if kubectl get job "$minio_job" -n "$NAMESPACE" >/dev/null 2>&1; then
            log_info "Waiting for MinIO bootstrap job..."
            kubectl wait --for=condition=complete job/"$minio_job" -n "$NAMESPACE" --timeout=300s
            log_success "MinIO bootstrap completed"
        fi
    fi
    
    log_success "Post-deployment tasks completed"
}

# Show deployment status
show_status() {
    log_info "Deployment Status:"
    echo "=================================="
    
    # Show Helm releases
    log_info "Helm Releases:"
    helm list -n "$NAMESPACE" 2>/dev/null || log_warning "No Helm releases found"
    
    echo ""
    
    # Show pods
    log_info "Pods:"
    kubectl get pods -n "$NAMESPACE" -o wide 2>/dev/null || log_warning "No pods found"
    
    echo ""
    
    # Show services
    log_info "Services:"
    kubectl get services -n "$NAMESPACE" 2>/dev/null || log_warning "No services found"
    
    echo ""
    
    # Show ingress
    log_info "Ingress:"
    kubectl get ingress -n "$NAMESPACE" 2>/dev/null || log_warning "No ingress found"
    
    echo ""
    
    # Show persistent volumes
    if [[ "$ENV" == "dev" ]]; then
        log_info "Persistent Volume Claims:"
        kubectl get pvc -n "$NAMESPACE" 2>/dev/null || log_warning "No PVCs found"
    fi
}

# Show access information
show_access_info() {
    log_success "HouseScanner deployed successfully!"
    echo "=================================="
    
    case "$ENV" in
        dev)
            log_info "Development Access URLs:"
            echo "  Frontend: http://housescanner.dev.local"
            echo "  Backend API: http://api.housescanner.dev.local"
            echo "  Agents API: http://agents.housescanner.dev.local"
            echo "  MinIO Console: http://minio.housescanner.dev.local"
            echo ""
            log_info "Add these entries to your /etc/hosts file:"
            local minikube_ip
            if command -v minikube >/dev/null 2>&1; then
                minikube_ip=$(minikube ip -p housescanner-dev 2>/dev/null || echo "127.0.0.1")
                echo "$minikube_ip housescanner.dev.local"
                echo "$minikube_ip api.housescanner.dev.local"
                echo "$minikube_ip agents.housescanner.dev.local"
                echo "$minikube_ip minio.housescanner.dev.local"
            fi
            echo ""
            log_info "Alternatively, run 'minikube tunnel' in another terminal"
            ;;
        prod)
            log_info "Production Access:"
            echo "  Check your ingress controller for external IPs"
            echo "  Configure DNS to point to your load balancer"
            ;;
    esac
    
    echo ""
    log_info "Useful commands:"
    echo "  make ${ENV}-logs         # View application logs"
    echo "  make ${ENV}-status       # Check deployment status"
    echo "  make ${ENV}-clean        # Clean up deployment"
}

# Main deployment function
main() {
    log_info "Deploying HouseScanner to $ENV environment"
    echo "================================================================"
    
    validate_environment
    check_prerequisites
    # setup_namespace  # Let Helm handle namespace creation with --create-namespace
    deploy_helm
    wait_for_deployment
    run_post_deployment
    show_status
    
    echo "================================================================"
    show_access_info
}

# Handle arguments
case "${1:-deploy}" in
    deploy)
        main
        ;;
    status)
        show_status
        ;;
    clean)
        log_warning "Cleaning up HouseScanner deployment in $ENV environment"
        read -p "Are you sure? This will delete all data! (y/N): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            helm uninstall "$HELM_RELEASE_NAME" -n "$NAMESPACE" 2>/dev/null || true
            kubectl delete namespace "$NAMESPACE" --ignore-not-found=true
            log_success "Cleanup completed"
        else
            log_info "Cancelled"
        fi
        ;;
    upgrade)
        ENV="$ENV" main
        ;;
    -h|--help)
        cat << 'EOF'
HouseScanner Deployment Script

USAGE:
    ./deploy.sh [ENV] [ACTION]

ENVIRONMENTS:
    dev     Deploy to development environment (minikube)
    prod    Deploy to production environment (managed cluster)

ACTIONS:
    deploy  Deploy HouseScanner (default)
    status  Show deployment status
    clean   Clean up deployment and data
    upgrade Upgrade existing deployment

EXAMPLES:
    ./deploy.sh dev             # Deploy to dev
    ./deploy.sh prod            # Deploy to prod
    ./deploy.sh dev status      # Show dev status
    ./deploy.sh dev clean       # Clean up dev environment

The script uses Helm to deploy the complete HouseScanner stack including
all services, databases, and required infrastructure components.
EOF
        ;;
    *)
        if [[ "$1" =~ ^(dev|prod)$ ]]; then
            ENV="$1"
            shift
            ACTION="${1:-deploy}"
            case "$ACTION" in
                deploy)
                    main
                    ;;
                status)
                    show_deployment_status
                    ;;
                clean)
                    cleanup_deployment
                    ;;
                upgrade)
                    main
                    ;;
                *)
                    log_error "Unknown action: $ACTION"
                    exit 1
                    ;;
            esac
        else
            log_error "Unknown argument: $1"
            log_info "Use --help for usage information"
            exit 1
        fi
        ;;
esac