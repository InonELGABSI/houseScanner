#!/bin/bash

# =============================================================================
# Finish AWS Cleanup - Deletes remaining EKS resources after node group deletion
# =============================================================================

REGION="eu-central-1"
CLUSTER_NAME="housescanner-prod"

echo "🧹 Finishing AWS cleanup for $CLUSTER_NAME..."
echo ""

# Wait for node group to be deleted
echo "⏳ Step 1: Waiting for node group to be deleted..."
while aws eks describe-nodegroup --cluster-name $CLUSTER_NAME --nodegroup-name housescanner-prod-node-group --region $REGION 2>/dev/null | grep -q .; do
    echo "  Node group still deleting... $(date +%H:%M:%S)"
    sleep 30
done
echo "✅ Node group deleted!"

# Delete EKS cluster
echo ""
echo "🗑️  Step 2: Deleting EKS cluster..."
aws eks delete-cluster --name $CLUSTER_NAME --region $REGION 2>/dev/null && echo "✅ Cluster deletion initiated" || echo "⚠️  Already deleted"

# Wait for cluster to be deleted
echo ""
echo "⏳ Step 3: Waiting for cluster to be deleted..."
while aws eks describe-cluster --name $CLUSTER_NAME --region $REGION 2>/dev/null | grep -q .; do
    echo "  Cluster still deleting... $(date +%H:%M:%S)"
    sleep 30
done
echo "✅ Cluster deleted!"

# Final terraform cleanup
echo ""
echo "🔥 Step 4: Running final Terraform destroy..."
cd "$(dirname "$0")/../../k8s/terraform/environments/prod"
terraform destroy -auto-approve

echo ""
echo "✅ All AWS resources cleaned up!"
echo ""
echo "📊 Verify in AWS Console:"
echo "  - EKS: https://console.aws.amazon.com/eks/home?region=$REGION"
echo "  - RDS: https://console.aws.amazon.com/rds/home?region=$REGION"
echo "  - ElastiCache: https://console.aws.amazon.com/elasticache/home?region=$REGION"
echo "  - VPC: https://console.aws.amazon.com/vpc/home?region=$REGION"
echo "  - Billing: https://console.aws.amazon.com/billing/home"
