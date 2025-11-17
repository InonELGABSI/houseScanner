#!/bin/bash
# Migration helper: Apply Terraform outputs to prod.yaml and prod.secrets.yaml

set -e

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TERRAFORM_DIR="$PROJECT_ROOT/k8s/terraform/environments/prod"
PROD_YAML="$PROJECT_ROOT/k8s/environments/prod.yaml"
PROD_SECRETS="$PROJECT_ROOT/k8s/environments/prod.secrets.yaml"

echo "🔄 Migrating Terraform outputs to Kubernetes configuration..."

# Check if Terraform has been applied
if [ ! -f "$TERRAFORM_DIR/terraform.tfstate" ]; then
    echo "❌ Error: Terraform state not found. Run 'terraform apply' first."
    exit 1
fi

cd "$TERRAFORM_DIR"

# Extract values
RDS_ADDRESS=$(terraform output -raw rds_address 2>/dev/null || echo "")
RDS_PASSWORD=$(terraform output -raw rds_password 2>/dev/null || echo "")
REDIS_ENDPOINT=$(terraform output -raw redis_endpoint 2>/dev/null || echo "")
REDIS_TOKEN=$(terraform output -raw redis_auth_token 2>/dev/null || echo "")
S3_BUCKET=$(terraform output -raw s3_bucket_name 2>/dev/null || echo "")
IAM_ROLE=$(terraform output -raw eks_s3_access_role_arn 2>/dev/null || echo "")
AWS_REGION=$(terraform output -raw deployment_summary 2>/dev/null | grep -o '"region":"[^"]*"' | cut -d'"' -f4 || echo "eu-central-1")

cd - > /dev/null

echo ""
echo "📋 Terraform Outputs:"
echo "  RDS Endpoint:  $RDS_ADDRESS"
echo "  Redis Endpoint: $REDIS_ENDPOINT"
echo "  S3 Bucket:     $S3_BUCKET"
echo "  IAM Role:      $IAM_ROLE"
echo "  Region:        $AWS_REGION"
echo ""

# Update prod.yaml
echo "📝 Updating $PROD_YAML..."

if [ -n "$IAM_ROLE" ]; then
    sed -i.bak "s|eks.amazonaws.com/role-arn: \".*\"|eks.amazonaws.com/role-arn: \"$IAM_ROLE\"|" "$PROD_YAML"
fi

if [ -n "$RDS_ADDRESS" ]; then
    sed -i.bak "s|host: \"\"  # SET THIS: Terraform output -raw rds_address|host: \"$RDS_ADDRESS\"|" "$PROD_YAML"
fi

if [ -n "$REDIS_ENDPOINT" ]; then
    sed -i.bak "s|host: \"\"  # SET THIS: Terraform output -raw redis_endpoint|host: \"$REDIS_ENDPOINT\"|" "$PROD_YAML"
fi

# Update prod.secrets.yaml if it exists
if [ -f "$PROD_SECRETS" ]; then
    echo "📝 Updating $PROD_SECRETS..."
    
    if [ -n "$RDS_PASSWORD" ]; then
        # Update the database password field - use awk for precise replacement
        awk -v pwd="$RDS_PASSWORD" '
            /^database:/ { in_db=1 }
            /^redis:/ { in_db=0 }
            in_db && /^  password:/ { 
                print "  password: \"" pwd "\""
                next 
            }
            { print }
        ' "$PROD_SECRETS" > "$PROD_SECRETS.tmp" && mv "$PROD_SECRETS.tmp" "$PROD_SECRETS"
    fi
    
    if [ -n "$REDIS_TOKEN" ]; then
        # Update the redis password field
        awk -v pwd="$REDIS_TOKEN" '
            /^redis:/ { in_redis=1 }
            /^aws:/ { in_redis=0 }
            in_redis && /^  password:/ { 
                print "  password: \"" pwd "\""
                next 
            }
            { print }
        ' "$PROD_SECRETS" > "$PROD_SECRETS.tmp" && mv "$PROD_SECRETS.tmp" "$PROD_SECRETS"
    fi
else
    echo "⚠️  $PROD_SECRETS not found. Create it from template first."
fi

# Clean up backup files
rm -f "$PROD_YAML.bak" "$PROD_SECRETS.bak"

echo ""
echo "✅ Migration complete!"
echo ""
echo "Next steps:"
echo "1. Review updated files: $PROD_YAML"
if [ -f "$PROD_SECRETS" ]; then
    echo "2. Add remaining secrets to: $PROD_SECRETS"
    echo "   - OpenAI API key"
    echo "   - JWT secrets (run: openssl rand -base64 64)"
fi
echo "3. Build and push images: make prod-build"
echo "4. Deploy to Kubernetes: make prod-deploy"
