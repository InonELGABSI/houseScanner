#!/bin/bash

# =============================================================================
# Production Prerequisites Validation Script
# =============================================================================
# This script validates all prerequisites before running 'make prod-all'
# Run this BEFORE deploying to catch configuration issues early

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

ERRORS=0
WARNINGS=0

log_success() {
    echo -e "${GREEN}✓${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
    ((WARNINGS++))
}

log_error() {
    echo -e "${RED}✗${NC} $1"
    ((ERRORS++))
}

log_info() {
    echo -e "${BLUE}ℹ${NC} $1"
}

echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}  Production Prerequisites Validation${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo ""

# =============================================================================
# 1. Check Required Tools
# =============================================================================

echo -e "${YELLOW}[1/7]${NC} Checking required tools..."

# AWS CLI
if command -v aws >/dev/null 2>&1; then
    AWS_VERSION=$(aws --version 2>&1 | cut -d' ' -f1)
    log_success "AWS CLI installed: $AWS_VERSION"
else
    log_error "AWS CLI not found. Install: brew install awscli"
fi

# Terraform
if command -v terraform >/dev/null 2>&1; then
    TERRAFORM_VERSION=$(terraform version | head -1)
    log_success "Terraform installed: $TERRAFORM_VERSION"
else
    log_error "Terraform not found. Install: brew install terraform"
fi

# kubectl
if command -v kubectl >/dev/null 2>&1; then
    KUBECTL_VERSION=$(kubectl version --client --short 2>/dev/null || kubectl version --client 2>&1 | head -1)
    log_success "kubectl installed: $KUBECTL_VERSION"
else
    log_error "kubectl not found. Install: brew install kubectl"
fi

# Helm
if command -v helm >/dev/null 2>&1; then
    HELM_VERSION=$(helm version --short)
    log_success "Helm installed: $HELM_VERSION"
else
    log_error "Helm not found. Install: brew install helm"
fi

# Docker
if command -v docker >/dev/null 2>&1; then
    if docker info >/dev/null 2>&1; then
        DOCKER_VERSION=$(docker version --format '{{.Server.Version}}' 2>/dev/null)
        log_success "Docker running: v$DOCKER_VERSION"
    else
        log_error "Docker daemon not running. Start Docker Desktop."
    fi
else
    log_error "Docker not found. Install Docker Desktop."
fi

# Docker Buildx
if docker buildx version >/dev/null 2>&1; then
    BUILDX_VERSION=$(docker buildx version | cut -d' ' -f2)
    log_success "Docker Buildx available: $BUILDX_VERSION"
else
    log_error "Docker Buildx not available. Update Docker Desktop."
fi

echo ""

# =============================================================================
# 2. Check AWS Configuration
# =============================================================================

echo -e "${YELLOW}[2/7]${NC} Checking AWS configuration..."

if command -v aws >/dev/null 2>&1; then
    # Check credentials
    if aws sts get-caller-identity >/dev/null 2>&1; then
        AWS_ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
        AWS_USER=$(aws sts get-caller-identity --query Arn --output text)
        log_success "AWS credentials configured"
        log_info "  Account: $AWS_ACCOUNT"
        log_info "  User: $AWS_USER"
    else
        log_error "AWS credentials not configured. Run: aws configure"
    fi
    
    # Check region
    AWS_REGION=$(aws configure get region 2>/dev/null || echo "")
    if [ -n "$AWS_REGION" ]; then
        log_success "AWS region set: $AWS_REGION"
    else
        log_warning "AWS region not set. Default will be used."
    fi
else
    log_error "Cannot check AWS configuration - AWS CLI not installed"
fi

echo ""

# =============================================================================
# 3. Check Terraform Configuration
# =============================================================================

echo -e "${YELLOW}[3/7]${NC} Checking Terraform configuration..."

TERRAFORM_DIR="$PROJECT_ROOT/k8s/terraform/environments/prod"

if [ -d "$TERRAFORM_DIR" ]; then
    cd "$TERRAFORM_DIR"
    
    # Check tfvars file
    if [ -f "terraform.tfvars" ]; then
        log_success "terraform.tfvars exists"
        
        # Check S3 bucket name
        S3_BUCKET=$(grep 's3_bucket_name' terraform.tfvars | cut -d'=' -f2 | tr -d ' "')
        if [ -n "$S3_BUCKET" ]; then
            log_success "S3 bucket name configured: $S3_BUCKET"
            
            # Check if bucket name looks unique
            if [[ "$S3_BUCKET" == *"housescanner-images"* ]]; then
                log_info "  Bucket follows naming convention"
            fi
        else
            log_error "S3 bucket name not set in terraform.tfvars"
        fi
        
        # Check other critical values
        if grep -q 'cluster_name.*=.*"housescanner-prod"' terraform.tfvars; then
            log_success "Cluster name configured: housescanner-prod"
        else
            log_warning "Cluster name may not be set correctly"
        fi
        
    else
        log_error "terraform.tfvars not found. Copy from terraform.tfvars.template"
    fi
    
    # Validate Terraform
    if command -v terraform >/dev/null 2>&1; then
        if terraform init -backend=false >/dev/null 2>&1; then
            if terraform validate >/dev/null 2>&1; then
                log_success "Terraform configuration valid"
            else
                log_error "Terraform validation failed. Run: cd $TERRAFORM_DIR && terraform validate"
            fi
        else
            log_warning "Terraform init failed (backend check). This is OK if not initialized yet."
        fi
    fi
    
    cd "$PROJECT_ROOT"
else
    log_error "Terraform directory not found: $TERRAFORM_DIR"
fi

echo ""

# =============================================================================
# 4. Check Kubernetes Configuration Files
# =============================================================================

echo -e "${YELLOW}[4/7]${NC} Checking Kubernetes configuration..."

# Check prod.yaml
PROD_YAML="$PROJECT_ROOT/k8s/environments/prod.yaml"
if [ -f "$PROD_YAML" ]; then
    log_success "prod.yaml exists"
    
    # Check critical fields
    if grep -q 'environment: prod' "$PROD_YAML"; then
        log_success "Environment set to prod"
    else
        log_warning "Environment may not be set to prod"
    fi
    
    if grep -q 'mode: managed' "$PROD_YAML"; then
        log_success "Infrastructure mode set to managed (uses AWS services)"
    else
        log_warning "Infrastructure mode may not be set to managed"
    fi
else
    log_error "prod.yaml not found: $PROD_YAML"
fi

# Check prod.secrets.yaml
SECRETS_FILE="$PROJECT_ROOT/k8s/environments/prod.secrets.yaml"
if [ -f "$SECRETS_FILE" ]; then
    log_success "prod.secrets.yaml exists"
    
    # Check for CHANGEME placeholders (excluding comments)
    if grep -v '^#' "$SECRETS_FILE" | grep -q 'CHANGEME'; then
        log_error "Found CHANGEME placeholders in prod.secrets.yaml - replace with actual secrets!"
    else
        log_success "No CHANGEME placeholders found"
    fi
    
    # Check critical secrets are present
    log_info "Checking critical secrets..."
    
    # Database password
    if grep -A 3 '^database:' "$SECRETS_FILE" | grep 'password:' | grep -qE ':\s*".+"'; then
        log_success "  ✓ Database password configured"
    else
        log_warning "  ⚠ Database password may be empty (will be auto-filled by Terraform)"
    fi
    
    # JWT secrets
    if grep -A 10 '^app:' "$SECRETS_FILE" | grep 'jwtSecret:' | grep -qE ':\s*".{32,}"'; then
        log_success "  ✓ JWT secrets configured"
    else
        log_error "  ✗ JWT secrets not configured or too short"
    fi
    
    # OpenAI API key
    if grep -A 20 '^external:' "$SECRETS_FILE" | grep -A 5 'openai:' | grep 'apiKey:' | grep -qE ':\s*"sk-.+"'; then
        log_success "  ✓ OpenAI API key configured"
    else
        log_error "  ✗ OpenAI API key not configured"
    fi
    
    # Docker Hub credentials
    if grep -A 5 '^dockerhub:' "$SECRETS_FILE" | grep 'username:' | grep -qE ':\s*".+"'; then
        log_success "  ✓ Docker Hub username configured"
    else
        log_error "  ✗ Docker Hub username not configured"
    fi
    
    if grep -A 5 '^dockerhub:' "$SECRETS_FILE" | grep 'password:' | grep -qE ':\s*"(dckr_pat_|.{20,})"'; then
        log_success "  ✓ Docker Hub password/token configured"
    else
        log_error "  ✗ Docker Hub password/token not configured"
    fi
    
else
    log_error "prod.secrets.yaml not found. Create from template!"
fi

echo ""

# =============================================================================
# 5. Check Docker Registry Access
# =============================================================================

echo -e "${YELLOW}[5/7]${NC} Checking Docker registry access..."

if [ -f "$SECRETS_FILE" ]; then
    DOCKER_USER=$(grep -A 5 'dockerhub:' "$SECRETS_FILE" | grep 'username:' | head -1 | awk '{print $2}' | tr -d '"' | tr -d "'")
    DOCKER_PASS=$(grep -A 5 'dockerhub:' "$SECRETS_FILE" | grep 'password:' | head -1 | awk '{print $2}' | tr -d '"' | tr -d "'")
    
    if [ -n "$DOCKER_USER" ] && [ -n "$DOCKER_PASS" ]; then
        log_success "Docker Hub credentials found in secrets"
        log_info "  Username: $DOCKER_USER"
        
        # Test login
        if echo "$DOCKER_PASS" | docker login -u "$DOCKER_USER" --password-stdin >/dev/null 2>&1; then
            log_success "Docker Hub login successful"
        else
            log_error "Docker Hub login failed. Check credentials in prod.secrets.yaml"
        fi
    else
        log_error "Docker Hub credentials not found in prod.secrets.yaml"
    fi
else
    log_error "Cannot check Docker credentials - secrets file missing"
fi

echo ""

# =============================================================================
# 6. Check Database Schema File
# =============================================================================

echo -e "${YELLOW}[6/7]${NC} Checking database schema..."

DB_DUMP="$PROJECT_ROOT/backend/prisma/house_scanner_dump.sql"
if [ -f "$DB_DUMP" ]; then
    FILE_SIZE=$(wc -c < "$DB_DUMP" | tr -d ' ')
    log_success "Database dump file exists (${FILE_SIZE} bytes)"
    
    if [ "$FILE_SIZE" -gt 1000 ]; then
        log_success "Database dump appears to have content"
    else
        log_warning "Database dump file is very small - may be empty"
    fi
else
    log_error "Database dump file not found: $DB_DUMP"
fi

echo ""

# =============================================================================
# 7. Check Cost Awareness
# =============================================================================

echo -e "${YELLOW}[7/7]${NC} Cost estimate..."

echo ""
log_info "Estimated AWS costs for production deployment:"
echo "  • EKS Control Plane: ~\$72/month (fixed)"
echo "  • EC2 Nodes (t4g.medium x1): ~\$25/month"
echo "  • RDS (db.t3.micro): ~\$15/month"
echo "  • ElastiCache (cache.t3.micro): ~\$12/month"
echo "  • NAT Gateway: ~\$32/month"
echo "  • Application Load Balancer: ~\$20/month"
echo "  • Data transfer: variable"
echo "  ${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo "  ${YELLOW}Total: ~\$150-200/month${NC}"
echo ""

# =============================================================================
# Summary
# =============================================================================

echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}  Validation Summary${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo ""

if [ $ERRORS -eq 0 ] && [ $WARNINGS -eq 0 ]; then
    echo -e "${GREEN}✓ All checks passed!${NC}"
    echo ""
    echo -e "${GREEN}You're ready to deploy with:${NC}"
    echo "  make prod-all"
    echo ""
    exit 0
elif [ $ERRORS -eq 0 ]; then
    echo -e "${YELLOW}⚠ Validation completed with $WARNINGS warning(s)${NC}"
    echo ""
    echo -e "${YELLOW}You can proceed, but review warnings above.${NC}"
    echo "  make prod-all"
    echo ""
    exit 0
else
    echo -e "${RED}✗ Validation failed with $ERRORS error(s) and $WARNINGS warning(s)${NC}"
    echo ""
    echo -e "${RED}Fix the errors above before deploying!${NC}"
    echo ""
    echo "Common fixes:"
    echo "  • Install missing tools: brew install terraform kubectl helm awscli"
    echo "  • Configure AWS: aws configure"
    echo "  • Create secrets: cp k8s/environments/prod.secrets.yaml.template k8s/environments/prod.secrets.yaml"
    echo "  • Login to Docker: docker login"
    echo ""
    exit 1
fi
