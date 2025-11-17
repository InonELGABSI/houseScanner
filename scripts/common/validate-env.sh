#!/bin/bash

# =============================================================================
# HouseScanner Environment Validation Script
# =============================================================================
# This script validates that all required tools and dependencies are installed
# and properly configured for the specified environment (dev or prod).

set -euo pipefail  # Exit on error, undefined vars, pipe failures

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Default environment
ENV=${1:-dev}

# Script configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
MINIKUBE_PROFILE="${MINIKUBE_PROFILE:-housescanner-dev}"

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

# Check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check version requirements
check_version() {
    local tool="$1"
    local required_version="$2"
    local current_version="$3"
    
    if [[ "$current_version" == *"$required_version"* ]] || [[ "$current_version" > "$required_version" ]]; then
        log_success "$tool version $current_version (>= $required_version required)"
        return 0
    else
        log_error "$tool version $current_version is too old (>= $required_version required)"
        return 1
    fi
}

# Validation functions
validate_docker() {
    log_info "Validating Docker..."
    
    if ! command_exists docker; then
        log_error "Docker is not installed"
        log_info "Install Docker: https://docs.docker.com/get-docker/"
        return 1
    fi
    
    local docker_version
    docker_version=$(docker --version | cut -d' ' -f3 | sed 's/,//')
    check_version "Docker" "20.0" "$docker_version"
    
    # Check if Docker daemon is running
    if ! docker info >/dev/null 2>&1; then
        log_error "Docker daemon is not running"
        log_info "Start Docker daemon and try again"
        return 1
    fi
    
    log_success "Docker is properly configured"
    return 0
}

validate_kubernetes_tools() {
    log_info "Validating Kubernetes tools..."
    
    # Check kubectl
    if ! command_exists kubectl; then
        log_error "kubectl is not installed"
        log_info "Install kubectl: https://kubernetes.io/docs/tasks/tools/"
        return 1
    fi
    
    local kubectl_version
    kubectl_version=$(kubectl version --client --short 2>/dev/null | cut -d' ' -f3 | sed 's/v//')
    check_version "kubectl" "1.20" "$kubectl_version"
    
    # Check Helm
    if ! command_exists helm; then
        log_error "Helm is not installed"
        log_info "Install Helm: https://helm.sh/docs/intro/install/"
        return 1
    fi
    
    local helm_version
    helm_version=$(helm version --short | cut -d'+' -f1 | sed 's/v//')
    check_version "Helm" "3.0" "$helm_version"
    
    log_success "Kubernetes tools are properly configured"
    return 0
}

validate_minikube() {
    log_info "Validating Minikube (for dev environment)..."
    
    if ! command_exists minikube; then
        log_error "Minikube is not installed"
        log_info "Install Minikube: https://minikube.sigs.k8s.io/docs/start/"
        return 1
    fi
    
    local minikube_version
    minikube_version=$(minikube version | head -n1 | cut -d' ' -f3 | sed 's/v//')
    check_version "Minikube" "1.25" "$minikube_version"
    
    # Check if minikube is running
    if minikube status -p "$MINIKUBE_PROFILE" >/dev/null 2>&1; then
        log_success "Minikube profile '$MINIKUBE_PROFILE' is running"
        
        # Check minikube addons
        log_info "Checking Minikube addons..."
        
        if minikube addons list -p "$MINIKUBE_PROFILE" | grep -q "ingress.*enabled"; then
            log_success "Ingress addon is enabled"
        else
            log_warning "Ingress addon is not enabled"
            log_info "Enable with: minikube addons enable ingress -p $MINIKUBE_PROFILE"
        fi
        
        if minikube addons list -p "$MINIKUBE_PROFILE" | grep -q "metrics-server.*enabled"; then
            log_success "Metrics server addon is enabled"
        else
            log_warning "Metrics server addon is not enabled"
            log_info "Enable with: minikube addons enable metrics-server -p $MINIKUBE_PROFILE"
        fi
    else
        log_warning "Minikube profile '$MINIKUBE_PROFILE' is not running"
        log_info "Start with: minikube start -p $MINIKUBE_PROFILE"
    fi
    
    return 0
}

validate_development_env() {
    log_info "Validating development environment..."
    
    # Check Node.js (for building frontend)
    if command_exists node; then
        local node_version
        node_version=$(node --version | sed 's/v//')
        check_version "Node.js" "16.0" "$node_version"
    else
        log_warning "Node.js not found (needed for frontend development)"
        log_info "Install Node.js: https://nodejs.org/"
    fi
    
    # Check Python (for agents service)
    if command_exists python3; then
        local python_version
        python_version=$(python3 --version | cut -d' ' -f2)
        check_version "Python" "3.9" "$python_version"
    else
        log_warning "Python3 not found (needed for agents service development)"
        log_info "Install Python: https://www.python.org/downloads/"
    fi
    
    # Check if project files exist
    if [[ ! -f "$PROJECT_ROOT/k8s/environments/dev.yaml" ]]; then
        log_error "Development environment configuration not found"
        log_info "Expected: $PROJECT_ROOT/k8s/environments/dev.yaml"
        return 1
    fi
    
    if [[ ! -f "$PROJECT_ROOT/k8s/helm/housescanner/Chart.yaml" ]]; then
        log_error "Helm chart not found"
        log_info "Expected: $PROJECT_ROOT/k8s/helm/housescanner/Chart.yaml"
        return 1
    fi
    
    log_success "Development environment files are present"
    return 0
}

validate_production_env() {
    log_info "Validating production environment..."
    
    # Check Terraform (for infrastructure management)
    if ! command_exists terraform; then
        log_error "Terraform is not installed"
        log_info "Install Terraform: https://www.terraform.io/downloads"
        return 1
    fi
    
    local terraform_version
    terraform_version=$(terraform version | head -n1 | cut -d'v' -f2)
    check_version "Terraform" "1.0" "$terraform_version"
    
    # Check AWS CLI (if using AWS)
    if command_exists aws; then
        local aws_version
        aws_version=$(aws --version | cut -d'/' -f2 | cut -d' ' -f1)
        check_version "AWS CLI" "2.0" "$aws_version"
        
        # Check AWS credentials
        if aws sts get-caller-identity >/dev/null 2>&1; then
            log_success "AWS credentials are configured"
        else
            log_warning "AWS credentials not configured"
            log_info "Configure with: aws configure"
        fi
    else
        log_warning "AWS CLI not found (needed for production deployment)"
        log_info "Install AWS CLI: https://aws.amazon.com/cli/"
    fi
    
    # Check if production config exists
    if [[ ! -f "$PROJECT_ROOT/k8s/environments/prod.yaml" ]]; then
        log_warning "Production environment configuration not found"
        log_info "Expected: $PROJECT_ROOT/k8s/environments/prod.yaml"
    fi
    
    return 0
}

validate_cluster_connectivity() {
    log_info "Validating Kubernetes cluster connectivity..."
    
    # Check if kubectl can connect to cluster
    if kubectl cluster-info >/dev/null 2>&1; then
        log_success "Successfully connected to Kubernetes cluster"
        
        # Show cluster info
        local cluster_context
        cluster_context=$(kubectl config current-context)
        log_info "Current context: $cluster_context"
        
        # Check cluster version
        local cluster_version
        cluster_version=$(kubectl version --short 2>/dev/null | grep "Server Version" | cut -d' ' -f3 | sed 's/v//')
        if [[ -n "$cluster_version" ]]; then
            log_info "Cluster version: $cluster_version"
        fi
        
        # Check if namespace exists
        local namespace="housescanner-$ENV"
        if kubectl get namespace "$namespace" >/dev/null 2>&1; then
            log_success "Namespace '$namespace' exists"
        else
            log_info "Namespace '$namespace' does not exist (will be created during deployment)"
        fi
        
    else
        log_error "Cannot connect to Kubernetes cluster"
        log_info "Check your kubeconfig and cluster status"
        return 1
    fi
    
    return 0
}

# Main validation function
main() {
    log_info "Validating HouseScanner environment: $ENV"
    echo "=============================================="
    
    local errors=0
    
    # Common validations for all environments
    validate_docker || ((errors++))
    validate_kubernetes_tools || ((errors++))
    
    # Environment-specific validations
    case "$ENV" in
        dev)
            validate_minikube || ((errors++))
            validate_development_env || ((errors++))
            ;;
        prod)
            validate_production_env || ((errors++))
            ;;
        *)
            log_error "Unknown environment: $ENV"
            log_info "Supported environments: dev, prod"
            exit 1
            ;;
    esac
    
    # Cluster connectivity (if cluster is expected to be running)
    if [[ "$ENV" == "dev" ]]; then
        if minikube status -p "$MINIKUBE_PROFILE" >/dev/null 2>&1; then
            validate_cluster_connectivity || ((errors++))
        else
            log_info "Skipping cluster connectivity check (minikube not running)"
        fi
    else
        validate_cluster_connectivity || ((errors++))
    fi
    
    echo "=============================================="
    
    if [[ $errors -eq 0 ]]; then
        log_success "All validations passed! Environment '$ENV' is ready."
        exit 0
    else
        log_error "Validation failed with $errors error(s)"
        log_info "Please fix the issues above and run again"
        exit 1
    fi
}

# Show help
show_help() {
    cat << EOF
HouseScanner Environment Validation Script

USAGE:
    $0 [ENVIRONMENT]

ENVIRONMENTS:
    dev     Validate development environment (minikube, local tools)
    prod    Validate production environment (terraform, cloud tools)

EXAMPLES:
    $0 dev      # Validate development environment
    $0 prod     # Validate production environment
    $0          # Defaults to dev environment

This script checks that all required tools and dependencies are properly
installed and configured for the specified environment.
EOF
}

# Handle arguments
case "${1:-}" in
    -h|--help)
        show_help
        exit 0
        ;;
    "")
        main
        ;;
    dev|prod)
        main
        ;;
    *)
        log_error "Unknown argument: $1"
        show_help
        exit 1
        ;;
esac