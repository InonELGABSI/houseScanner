#!/bin/bash
# =============================================================================
# Load Database Schema to Production RDS
# =============================================================================
# This script loads the database schema from the SQL dump to the production RDS instance.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${YELLOW}Loading database schema to production RDS...${NC}"

# Get RDS endpoint from Terraform
cd "$PROJECT_ROOT/k8s/terraform/environments/prod"
RDS_ENDPOINT=$(terraform output -raw rds_address 2>/dev/null)

if [ -z "$RDS_ENDPOINT" ]; then
    echo -e "${RED}Error: Could not get RDS endpoint from Terraform${NC}"
    exit 1
fi

echo -e "${GREEN}RDS Endpoint: ${RDS_ENDPOINT}${NC}"

# Get database password from secrets file
SECRETS_FILE="$PROJECT_ROOT/k8s/environments/prod.secrets.yaml"
if [ ! -f "$SECRETS_FILE" ]; then
    echo -e "${RED}Error: Secrets file not found: ${SECRETS_FILE}${NC}"
    exit 1
fi

# Extract password from nested YAML structure (database: -> password:)
DB_PASSWORD=$(grep -A 5 'database:' "$SECRETS_FILE" | grep 'password:' | head -1 | awk '{print $2}' | tr -d '"' | tr -d "'")

if [ -z "$DB_PASSWORD" ]; then
    echo -e "${RED}Error: Could not extract database password from secrets file${NC}"
    exit 1
fi

# Database dump file
DUMP_FILE="$PROJECT_ROOT/backend/prisma/house_scanner_dump.sql"
if [ ! -f "$DUMP_FILE" ]; then
    echo -e "${RED}Error: Database dump file not found: ${DUMP_FILE}${NC}"
    exit 1
fi

echo -e "${YELLOW}Loading database from: ${DUMP_FILE}${NC}"

# If Terraform created RDS and generated credentials, prefer those
TERRAFORM_DIR="$PROJECT_ROOT/k8s/terraform/environments/prod"
if [ -d "$TERRAFORM_DIR" ] && command -v terraform >/dev/null 2>&1; then
    TF_RDS_PASSWORD=$(cd "$TERRAFORM_DIR" && terraform output -raw rds_password 2>/dev/null || echo "")
    TF_RDS_USERNAME=$(cd "$TERRAFORM_DIR" && terraform output -raw rds_username 2>/dev/null || echo "housescanner_admin")
    TF_RDS_DBNAME=$(cd "$TERRAFORM_DIR" && terraform output -raw rds_database_name 2>/dev/null || echo "house_scanner")
    if [ -n "$TF_RDS_PASSWORD" ]; then
        DB_PASSWORD="$TF_RDS_PASSWORD"
    fi
    if [ -n "$TF_RDS_USERNAME" ]; then
        DB_USER="$TF_RDS_USERNAME"
    else
        DB_USER="housescanner_admin"
    fi

    if [ -n "$TF_RDS_DBNAME" ]; then
        DB_NAME="$TF_RDS_DBNAME"
    else
        DB_NAME="house_scanner"
    fi
else
    DB_USER="housescanner_admin"
fi

export PGPASSWORD="$DB_PASSWORD"
echo -e "${YELLOW}Attempting direct connection to RDS from this host...${NC}"
    if psql "host=$RDS_ENDPOINT user=$DB_USER dbname=$DB_NAME sslmode=require" -c '\q' >/dev/null 2>&1; then
       echo -e "${GREEN}Direct connection to RDS succeeded. Loading dump...${NC}"
       psql "host=$RDS_ENDPOINT user=$DB_USER dbname=$DB_NAME sslmode=require" \
           -f "$DUMP_FILE" \
           --set ON_ERROR_STOP=on
       echo -e "${GREEN}✅ Database schema loaded successfully (direct).${NC}"
else
    echo -e "${YELLOW}Direct connection failed (likely private RDS). Falling back to in-cluster load...${NC}"

    # Ensure kubectl can access cluster
    if ! kubectl version --client >/dev/null 2>&1; then
        echo -e "${RED}kubectl not available or not configured. Cannot run in-cluster load.${NC}"
        exit 1
    fi

    POD_NAME="psql-loader-$$"
    echo -e "${YELLOW}Creating temporary pod: ${POD_NAME}${NC}"
    kubectl run "$POD_NAME" --image=postgres:15-alpine --restart=Never -- sleep 3600 >/dev/null

    # Wait for pod to be ready
    kubectl wait --for=condition=ready pod/$POD_NAME --timeout=120s >/dev/null 2>&1 || true

    echo -e "${YELLOW}Copying dump to pod...${NC}"
    kubectl cp "$DUMP_FILE" default/$POD_NAME:/tmp/house_scanner_dump.sql

    echo -e "${YELLOW}Running psql inside pod...${NC}"
    # Pre-create roles referenced in the dump to avoid "role ... does not exist" errors.
    # Extract candidate role names from OWNER TO / CREATE ROLE patterns in the dump file.
    ROLES=$(grep -Eo 'OWNER TO \"?[A-Za-z0-9_]+' "$DUMP_FILE" | sed 's/OWNER TO //; s/\"//g' | sort -u || true)
    if [ -n "$ROLES" ]; then
        echo "Detected roles in dump: $ROLES"
        for ROLE in $ROLES; do
            # skip PUBLIC and empty
            if [ -z "$ROLE" ] || [ "$ROLE" = "PUBLIC" ]; then
                continue
            fi
            echo "Creating role $ROLE (if not exists) on RDS..."
            kubectl exec -i $POD_NAME -- /bin/sh -c "export PGPASSWORD='$DB_PASSWORD' && psql \"host=$RDS_ENDPOINT user=$DB_USER dbname=$DB_NAME sslmode=require\" -c \"DO \\\$\$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '$ROLE') THEN CREATE ROLE \"$ROLE\" LOGIN PASSWORD 'changeme'; END IF; END \\\$\$;\" || true"
        done
    fi

    kubectl exec -i $POD_NAME -- /bin/sh -c "export PGPASSWORD='$DB_PASSWORD' && psql \"host=$RDS_ENDPOINT user=$DB_USER dbname=$DB_NAME sslmode=require\" -f /tmp/house_scanner_dump.sql --set ON_ERROR_STOP=on"
    EXIT_CODE=$?

    echo -e "${YELLOW}Cleaning up temporary pod...${NC}"
    kubectl delete pod/$POD_NAME --ignore-not-found=true >/dev/null 2>&1 || true

    if [ "$EXIT_CODE" -ne 0 ]; then
        echo -e "${RED}Failed to load database from in-cluster pod (exit $EXIT_CODE).${NC}"
        exit $EXIT_CODE
    fi

    echo -e "${GREEN}✅ Database schema loaded successfully (in-cluster).${NC}"
fi
