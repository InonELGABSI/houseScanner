#!/bin/bash

# =============================================================================
# HouseScanner Image Build Script
# =============================================================================
# This script builds Docker images for all HouseScanner services.
# It adapts based on the environment (dev uses minikube docker, prod pushes to registry).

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
MINIKUBE_PROFILE="${MINIKUBE_PROFILE:-housescanner-dev}"

# Services to build
SERVICES="client-pwa backend agents-service"

# Control whether dev builds use the "Dockerfile.dev" images with hot reload.
# Default keeps Kubernetes images aligned with production Dockerfiles so they
# behave consistently in-cluster while still picking up dev configuration.
USE_DEV_DOCKERFILES=${USE_DEV_DOCKERFILES:-false}

# Image tags
case "$ENV" in
    dev)
        IMAGE_TAG="dev"
        REGISTRY=""
        ;;
    prod)
        # Use git commit hash or provided tag
        IMAGE_TAG="${IMAGE_TAG:-$(git rev-parse --short HEAD 2>/dev/null || echo 'latest')}"
        # Default to Docker Hub, but can be overridden with REGISTRY env var
        REGISTRY="${REGISTRY:-docker.io/inon11221}"
        ;;
    *)
        log_error "Unknown environment: $ENV"
        log_info "Supported environments: dev, prod"
        exit 1
        ;;
esac

# Setup Docker environment for minikube (dev only)
setup_docker_env() {
    if [[ "$ENV" == "dev" ]]; then
        log_info "Setting up Docker environment for minikube..."
        
        # Check if minikube is running
        if ! minikube status -p "$MINIKUBE_PROFILE" >/dev/null 2>&1; then
            log_error "Minikube profile '$MINIKUBE_PROFILE' is not running"
            log_info "Start minikube first: ./scripts/k8s/minikube-start.sh"
            exit 1
        fi
        
        # Configure Docker to use minikube's Docker daemon
        eval "$(minikube docker-env -p "$MINIKUBE_PROFILE")"
        log_success "Using minikube Docker environment"
        
        # Show Docker info
        local docker_host
        docker_host=$(echo "$DOCKER_HOST" | sed 's|tcp://||' | sed 's|:[0-9]*||')
        log_info "Docker daemon: $docker_host"
    else
        log_info "Using local Docker environment for production build"
    fi
}

# Docker login for production (reads from secrets file like Ansible)
docker_login() {
    if [[ "$ENV" != "prod" || -z "$REGISTRY" ]]; then
        log_info "Skipping Docker login (not production or no registry configured)"
        return 0
    fi
    
    log_info "Authenticating to Docker registry..."
    
    # Try to read credentials from prod.secrets.yaml (Kubernetes secrets format)
    local secrets_file="$PROJECT_ROOT/k8s/environments/prod.secrets.yaml"
    if [[ -f "$secrets_file" ]]; then
        log_info "Reading Docker credentials from $secrets_file"
        
        # Extract dockerhub credentials from YAML
        local docker_username docker_password
        docker_username=$(grep -A 5 'dockerhub:' "$secrets_file" | grep 'username:' | head -1 | awk '{print $2}' | tr -d '"' | tr -d "'")
        docker_password=$(grep -A 5 'dockerhub:' "$secrets_file" | grep 'password:' | head -1 | awk '{print $2}' | tr -d '"' | tr -d "'")
        
        if [[ -n "$docker_username" && -n "$docker_password" ]]; then
            log_info "Logging in as: $docker_username"
            if echo "$docker_password" | docker login -u "$docker_username" --password-stdin 2>/dev/null; then
                log_success "Docker login successful"
                return 0
            else
                log_error "Docker login failed with credentials from secrets file"
            fi
        else
            log_warning "Docker credentials not found in $secrets_file"
        fi
    fi
    
    # Fallback to Ansible secrets file
    local ansible_secrets="$PROJECT_ROOT/ansible/group_vars/secrets.yaml"
    if [[ -f "$ansible_secrets" ]]; then
        log_info "Reading Docker credentials from Ansible secrets: $ansible_secrets"
        
        local docker_username docker_password
        docker_username=$(grep 'dockerhub_username:' "$ansible_secrets" | awk '{print $2}' | tr -d '"' | tr -d "'")
        docker_password=$(grep 'dockerhub_password:' "$ansible_secrets" | awk '{print $2}' | tr -d '"' | tr -d "'")
        
        if [[ -n "$docker_username" && -n "$docker_password" ]]; then
            log_info "Logging in as: $docker_username"
            if echo "$docker_password" | docker login -u "$docker_username" --password-stdin 2>/dev/null; then
                log_success "Docker login successful"
                return 0
            else
                log_error "Docker login failed with Ansible credentials"
            fi
        else
            log_warning "Docker credentials not found in Ansible secrets"
        fi
    fi
    
    # If no secrets file found, check environment variables
    if [[ -n "${DOCKER_USERNAME:-}" && -n "${DOCKER_PASSWORD:-}" ]]; then
        log_info "Using Docker credentials from environment variables"
        log_info "Logging in as: $DOCKER_USERNAME"
        if echo "$DOCKER_PASSWORD" | docker login -u "$DOCKER_USERNAME" --password-stdin 2>/dev/null; then
            log_success "Docker login successful"
            return 0
        else
            log_error "Docker login failed with environment credentials"
        fi
    fi
    
    # If we get here, no credentials found
    log_error "No Docker credentials found!"
    log_info "Please either:"
    log_info "  1. Add credentials to: $secrets_file (dockerhub: username: / password:)"
    log_info "  2. Add credentials to: $ansible_secrets (dockerhub_username / dockerhub_password)"
    log_info "  3. Set DOCKER_USERNAME and DOCKER_PASSWORD environment variables"
    log_info "  4. Run 'docker login' manually"
    return 1
}

# Build a single service image
build_service() {
    local service="$1"
    local service_dir="$PROJECT_ROOT/$service"
    local image_name="housescanner-$service"
    local full_image_name="$image_name:$IMAGE_TAG"
    
    # Add registry prefix for production
    if [[ -n "$REGISTRY" ]]; then
        full_image_name="$REGISTRY/$full_image_name"
    fi
    
    log_info "Building $service image: $full_image_name"
    
    # Check if service directory exists
    if [[ ! -d "$service_dir" ]]; then
        log_error "Service directory not found: $service_dir"
        return 1
    fi
    
    # Determine Dockerfile (prefer Kubernetes-friendly builds by default)
    local dockerfile=""

    if [[ -n "${CUSTOM_DOCKERFILE:-}" ]]; then
        dockerfile="$service_dir/$CUSTOM_DOCKERFILE"
        log_info "Using custom Dockerfile override: $CUSTOM_DOCKERFILE"
    elif [[ -f "$service_dir/Dockerfile.k8s.$ENV" ]]; then
        dockerfile="$service_dir/Dockerfile.k8s.$ENV"
        log_info "Using Kubernetes-specific Dockerfile: Dockerfile.k8s.$ENV"
    elif [[ -f "$service_dir/Dockerfile.k8s" ]]; then
        dockerfile="$service_dir/Dockerfile.k8s"
        log_info "Using Kubernetes-specific Dockerfile: Dockerfile.k8s"
    elif [[ -f "$service_dir/Dockerfile.prod" ]]; then
        dockerfile="$service_dir/Dockerfile.prod"
        log_info "Using production Dockerfile: Dockerfile.prod"
    elif [[ "$ENV" == "dev" && "$USE_DEV_DOCKERFILES" == "true" && -f "$service_dir/Dockerfile.dev" ]]; then
        dockerfile="$service_dir/Dockerfile.dev"
        log_info "Using development Dockerfile: Dockerfile.dev"
    elif [[ "$ENV" != "dev" && -f "$service_dir/Dockerfile.$ENV" ]]; then
        dockerfile="$service_dir/Dockerfile.$ENV"
        log_info "Using environment-specific Dockerfile: Dockerfile.$ENV"
    elif [[ "$ENV" == "dev" && "$USE_DEV_DOCKERFILES" == "true" && -f "$service_dir/Dockerfile.$ENV" ]]; then
        dockerfile="$service_dir/Dockerfile.$ENV"
        log_info "Using development Dockerfile: Dockerfile.$ENV"
    elif [[ -f "$service_dir/Dockerfile" ]]; then
        dockerfile="$service_dir/Dockerfile"
        log_info "Using default Dockerfile"
    else
        log_error "No Dockerfile found for $service"
        log_info "Looked for (in order):"
        log_info "  - $service_dir/${CUSTOM_DOCKERFILE:-Dockerfile.k8s.$ENV}"
        log_info "  - $service_dir/Dockerfile.k8s"
        log_info "  - $service_dir/Dockerfile.dev (when USE_DEV_DOCKERFILES=true)"
        log_info "  - $service_dir/Dockerfile.$ENV"
        log_info "  - $service_dir/Dockerfile.prod"
        log_info "  - $service_dir/Dockerfile"
        return 1
    fi
    
    # Build arguments
    local build_args=(
        --file "$dockerfile"
        --tag "$full_image_name"
        --build-arg "NODE_ENV=${ENV}"
        --build-arg "BUILD_ENV=${ENV}"
    )
    
    # Add platform specification for production (EKS nodes are ARM64 now, but support multi-arch)
    if [[ "$ENV" == "prod" ]]; then
        build_args+=(--platform linux/amd64,linux/arm64)
        log_info "Building for platforms: linux/amd64,linux/arm64 (multi-arch for EKS/AWS)"
    fi
    
    # Add environment-specific build args
    if [[ "$ENV" == "dev" ]]; then
        build_args+=(
            --build-arg "ENVIRONMENT=development"
            --build-arg "DEBUG=true"
        )
    else
        build_args+=(
            --build-arg "ENVIRONMENT=production"
            --build-arg "DEBUG=false"
        )
    fi
    
    # Service-specific build arguments
    case "$service" in
        client-pwa)
            # For dev: use localhost URLs for port-forwarding
            # For prod: use actual domain
            if [[ "$ENV" == "dev" ]]; then
                build_args+=(
                    --build-arg "VITE_API_BASE_URL=http://localhost:3000/api/v1"
                    --build-arg "VITE_WS_URL=http://localhost:3000"
                )
            else
                build_args+=(
                    --build-arg "VITE_API_BASE_URL=http://api.housescanner.${ENV}.local/api/v1"
                    --build-arg "VITE_WS_URL=http://api.housescanner.${ENV}.local"
                )
            fi
            ;;
        backend)
            build_args+=(
                --build-arg "PORT=3000"
            )
            ;;
        agents-service)
            build_args+=(
                --build-arg "PORT=8000"
            )
            ;;
    esac
    
    # Show build command (for debugging)
    if [[ "$ENV" == "prod" ]]; then
        log_info "Build command: docker buildx build ${build_args[*]} $service_dir --push"
        
        # Build and push the image using Buildx for multi-arch
        if docker buildx build "${build_args[@]}" "$service_dir" --push; then
            log_success "Built and pushed $service image successfully (multi-arch)"
            return 0
        else
            log_error "Failed to build and push $service image"
            return 1
        fi
    else
        log_info "Build command: docker build ${build_args[*]} $service_dir"
        
        # Build the image for dev
        if docker build "${build_args[@]}" "$service_dir"; then
            log_success "Built $service image successfully"
            
            # Show image info
            local image_size
            image_size=$(docker images --format "table {{.Size}}" --filter "reference=$full_image_name" | tail -n 1)
            log_info "Image size: $image_size"
            
            return 0
        else
            log_error "Failed to build $service image"
            return 1
        fi
    fi
}

# Push image to registry (production only) - Note: For multi-arch builds, this is handled by buildx --push
push_service() {
    local service="$1"
    
    if [[ "$ENV" != "prod" || -z "$REGISTRY" ]]; then
        log_info "Skipping push for $service (not production or no registry configured)"
        return 0
    fi
    
    # For production with multi-arch, buildx already pushed the image during build
    log_info "Image already pushed during buildx build (multi-arch)"
    return 0
}

# Build all services
build_all() {
    log_info "Building all HouseScanner services for environment: $ENV"
    echo "================================================================"
    
    local errors=0
    local built_images=()
    
    for service in $SERVICES; do
        if build_service "$service"; then
            built_images+=("$service")
            
            # Push to registry if in production
            if [[ "$ENV" == "prod" ]]; then
                push_service "$service" || ((errors++))
            fi
        else
            ((errors++))
        fi
        echo "--------------------------------"
    done
    
    echo "================================================================"
    
    if [[ $errors -eq 0 ]]; then
        log_success "All images built successfully!"
        
        log_info "Built images:"
        for service in "${built_images[@]}"; do
            local image_name="housescanner-$service:$IMAGE_TAG"
            if [[ -n "$REGISTRY" ]]; then
                image_name="$REGISTRY/$image_name"
            fi
            echo "  - $image_name"
        done
        
        if [[ "$ENV" == "dev" ]]; then
            log_info "Images are available in minikube Docker environment"
            log_info "Deploy with: make dev-deploy"
        else
            log_info "Images pushed to registry: $REGISTRY"
            log_info "Deploy with: make prod-deploy"
        fi
        
    else
        log_error "Build failed with $errors error(s)"
        exit 1
    fi
}

# Clean up old images
cleanup_images() {
    log_info "Cleaning up old images..."
    
    # Remove dangling images
    local dangling_images
    dangling_images=$(docker images -f "dangling=true" -q || true)
    
    if [[ -n "$dangling_images" ]]; then
        log_info "Removing dangling images..."
        docker rmi $dangling_images || true
        log_success "Removed dangling images"
    else
        log_info "No dangling images to remove"
    fi
    
    # Clean up build cache (keep last 24 hours)
    log_info "Cleaning Docker build cache..."
    docker builder prune --keep-storage 1GB --filter "until=24h" -f || true
}

# Show image information
show_images() {
    log_info "HouseScanner images:"
    
    local filter_pattern="housescanner-"
    if [[ -n "$REGISTRY" ]]; then
        filter_pattern="$REGISTRY/housescanner-"
    fi
    
    docker images --filter "reference=${filter_pattern}*" --format "table {{.Repository}}:{{.Tag}}\t{{.Size}}\t{{.CreatedSince}}"
}

# Validate Docker environment
validate_docker() {
    if ! command -v docker >/dev/null 2>&1; then
        log_error "Docker is not installed"
        exit 1
    fi
    
    if ! docker info >/dev/null 2>&1; then
        log_error "Docker daemon is not running"
        exit 1
    fi
    
    # Check Docker version
    local docker_version
    docker_version=$(docker version --format '{{.Server.Version}}' 2>/dev/null || echo "unknown")
    log_info "Docker version: $docker_version"
}

# Main function
main() {
    case "${1:-build}" in
        build)
            validate_docker
            setup_docker_env
            
            # Login to Docker registry for production builds
            if [[ "$ENV" == "prod" ]]; then
                docker_login || {
                    log_error "Docker authentication failed. Cannot push images."
                    exit 1
                }
            fi
            
            build_all
            ;;
        clean)
            cleanup_images
            ;;
        list)
            show_images
            ;;
        *)
            log_error "Unknown action: $1"
            show_help
            exit 1
            ;;
    esac
}

# Show help
show_help() {
    cat << 'EOF'
HouseScanner Image Build Script

USAGE:
    ./build-images.sh [ENV] [ACTION]

ENVIRONMENTS:
    dev     Build images for development (uses minikube Docker)
    prod    Build images for production (pushes to registry)

ACTIONS:
    build   Build all service images (default)
    clean   Clean up old images and build cache
    list    List HouseScanner images

EXAMPLES:
    ./build-images.sh dev              # Build dev images
    ./build-images.sh prod             # Build and push prod images
    ./build-images.sh dev clean        # Clean up dev images
    ./build-images.sh dev list         # List all images

ENVIRONMENT VARIABLES:
    IMAGE_TAG       Image tag (default: dev/latest)
    REGISTRY        Docker registry (default: ghcr.io/inonelgabsi for prod)

The script automatically detects the environment and builds appropriate images:
- Dev: Uses minikube Docker environment, no registry push
- Prod: Uses local Docker, pushes to configured registry
EOF
}

# Handle arguments
if [[ $# -eq 0 ]]; then
    main build
elif [[ "$1" == "-h" || "$1" == "--help" ]]; then
    show_help
elif [[ "$1" =~ ^(dev|prod)$ ]]; then
    ENV="$1"
    shift
    main "${1:-build}"
else
    main "$1"
fi