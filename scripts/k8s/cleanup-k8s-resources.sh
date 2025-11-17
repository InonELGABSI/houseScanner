#!/bin/bash

# =============================================================================
# Cleanup Kubernetes-created AWS Resources
# =============================================================================
# This script removes AWS resources created by Kubernetes (LoadBalancers, 
# Security Groups, etc.) before running Terraform destroy
#
# Usage: ./cleanup-k8s-resources.sh <cluster-name> <vpc-id>
# Example: ./cleanup-k8s-resources.sh housescanner-prod vpc-0cc0e8cc07b63e120
# =============================================================================

set -e

CLUSTER_NAME="${1}"
VPC_ID="${2}"

if [ -z "$CLUSTER_NAME" ] || [ -z "$VPC_ID" ]; then
    echo "Usage: $0 <cluster-name> <vpc-id>"
    echo "Example: $0 housescanner-prod vpc-0cc0e8cc07b63e120"
    exit 1
fi

echo "🧹 Cleaning up Kubernetes-created AWS resources..."
echo "Cluster: $CLUSTER_NAME"
echo "VPC: $VPC_ID"
echo ""

# =============================================================================
# Step 1: Delete Kubernetes Services (to trigger LB cleanup)
# =============================================================================
echo "📋 Step 1: Deleting Kubernetes LoadBalancer services..."
if kubectl get namespace "${CLUSTER_NAME}" &> /dev/null; then
    echo "Found namespace: ${CLUSTER_NAME}"
    
    # Delete all LoadBalancer services
    SERVICES=$(kubectl get svc -n "${CLUSTER_NAME}" -o json | jq -r '.items[] | select(.spec.type=="LoadBalancer") | .metadata.name')
    
    if [ -n "$SERVICES" ]; then
        echo "Deleting LoadBalancer services:"
        echo "$SERVICES"
        echo "$SERVICES" | xargs -I {} kubectl delete svc {} -n "${CLUSTER_NAME}" --timeout=60s || true
        # Wait for load balancers to be cleaned up only if we deleted services
        echo "⏳ Waiting 30 seconds for load balancers to be removed..."
        sleep 30
    else
        echo "No LoadBalancer services found"
    fi
else
    echo "Namespace ${CLUSTER_NAME} not found or cluster not accessible"
fi

# =============================================================================
# Step 2: Delete AWS Load Balancers
# =============================================================================
echo ""
echo "🔧 Step 2: Deleting AWS Load Balancers created by Kubernetes..."

# Find load balancers with k8s tag or cluster name
LBS=$(aws elbv2 describe-load-balancers --query "LoadBalancers[?contains(LoadBalancerName, 'k8s-') || contains(LoadBalancerName, '${CLUSTER_NAME}')].LoadBalancerArn" --output text)

if [ -n "$LBS" ]; then
    echo "Found load balancers to delete:"
    for lb in $LBS; do
        LB_NAME=$(aws elbv2 describe-load-balancers --load-balancer-arns "$lb" --query 'LoadBalancers[0].LoadBalancerName' --output text)
        echo "  - $LB_NAME ($lb)"
        aws elbv2 delete-load-balancer --load-balancer-arn "$lb" || echo "Failed to delete $lb"
    done
    
    echo "⏳ Waiting 60 seconds for load balancers to be fully removed..."
    sleep 60
else
    echo "No load balancers found"
fi

# =============================================================================
# Step 3: Delete Security Groups
# =============================================================================
echo ""
echo "🔒 Step 3: Deleting Kubernetes-created security groups..."

# Find security groups created by Kubernetes (usually start with k8s-)
SGS=$(aws ec2 describe-security-groups \
    --filters "Name=vpc-id,Values=${VPC_ID}" \
    --query 'SecurityGroups[?GroupName!=`default` && (contains(GroupName, `k8s-`) || contains(Description, `[k8s]`))].GroupId' \
    --output text)

if [ -n "$SGS" ]; then
    echo "Found security groups to delete:"
    for sg in $SGS; do
        SG_NAME=$(aws ec2 describe-security-groups --group-ids "$sg" --query 'SecurityGroups[0].GroupName' --output text)
        echo "  - $SG_NAME ($sg)"
        
        # Revoke all ingress rules first
        aws ec2 describe-security-groups --group-ids "$sg" --query 'SecurityGroups[0].IpPermissions' --output json > /tmp/sg-ingress-$sg.json 2>/dev/null
        if [ -s /tmp/sg-ingress-$sg.json ] && [ "$(cat /tmp/sg-ingress-$sg.json)" != "[]" ]; then
            aws ec2 revoke-security-group-ingress --group-id "$sg" --ip-permissions file:///tmp/sg-ingress-$sg.json 2>/dev/null || true
        fi
        
        # Revoke all egress rules
        aws ec2 describe-security-groups --group-ids "$sg" --query 'SecurityGroups[0].IpPermissionsEgress' --output json > /tmp/sg-egress-$sg.json 2>/dev/null
        if [ -s /tmp/sg-egress-$sg.json ] && [ "$(cat /tmp/sg-egress-$sg.json)" != "[]" ]; then
            aws ec2 revoke-security-group-egress --group-id "$sg" --ip-permissions file:///tmp/sg-egress-$sg.json 2>/dev/null || true
        fi
        
        # Delete the security group
        aws ec2 delete-security-group --group-id "$sg" 2>/dev/null || echo "Failed to delete $sg (may have dependencies)"
        
        # Cleanup temp files
        rm -f /tmp/sg-ingress-$sg.json /tmp/sg-egress-$sg.json
    done
else
    echo "No Kubernetes security groups found"
fi

# =============================================================================
# Step 4: Delete Network Interfaces (if any remain)
# =============================================================================
echo ""
echo "🔌 Step 4: Checking for orphaned network interfaces..."

ENIS=$(aws ec2 describe-network-interfaces \
    --filters "Name=vpc-id,Values=${VPC_ID}" "Name=status,Values=available" \
    --query 'NetworkInterfaces[?contains(Description, `ELB`) || contains(Description, `k8s`)].NetworkInterfaceId' \
    --output text)

if [ -n "$ENIS" ]; then
    echo "Found network interfaces to delete:"
    for eni in $ENIS; do
        echo "  - $eni"
        aws ec2 delete-network-interface --network-interface-id "$eni" 2>/dev/null || echo "Failed to delete $eni"
    done
else
    echo "No orphaned network interfaces found"
fi

# =============================================================================
# Summary
# =============================================================================
echo ""
echo "✅ Cleanup complete!"
echo ""
echo "You can now run: make prod-infra-destroy"
echo ""
