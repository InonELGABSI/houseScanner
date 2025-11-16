# Infrastructure Teardown Issues & Solutions

## Why Destroy Failed

### Root Causes

1. **Kubernetes Creates Resources Outside Terraform**
   - When you deploy apps with `LoadBalancer` type services, Kubernetes AWS Load Balancer Controller provisions AWS resources
   - These resources are NOT tracked in Terraform state
   - Created resources:
     - Network Load Balancers (NLBs)
     - Security Groups (tagged with `k8s-`)
     - Network Interfaces (ENIs)
     - Target Groups

2. **Dependency Chain Blocks Deletion**
   ```
   Load Balancers
     └─> Network Interfaces (ENIs)
           └─> Subnets
                 └─> VPC
   ```
   - Terraform tries to delete VPC
   - VPC deletion fails because subnets have ENIs
   - ENIs can't be deleted because Load Balancers are using them
   - Load Balancers aren't in Terraform state

3. **RDS Deletion Protection**
   - RDS instances created with `deletion_protection = true` (common in production)
   - Terraform cannot delete protected databases
   - Must manually disable protection first

## Solutions Implemented

### 1. Automated Cleanup Script
**Location:** `scripts/k8s/cleanup-k8s-resources.sh`

**What it does:**
- Deletes Kubernetes LoadBalancer services (triggers AWS cleanup)
- Removes orphaned AWS Load Balancers
- Deletes Kubernetes-created security groups
- Cleans up orphaned network interfaces

**Usage:**
```bash
./scripts/k8s/cleanup-k8s-resources.sh housescanner-prod vpc-0cc0e8cc07b63e120
```

### 2. Enhanced Makefile Target
**Updated:** `make prod-infra-destroy`

**Now performs:**
1. Cleanup of Kubernetes resources (via script)
2. Terraform destroy (clean state)

### 3. Manual RDS Protection Handling
**If needed:**
```bash
aws rds modify-db-instance \
  --db-instance-identifier housescanner-prod-postgres \
  --no-deletion-protection \
  --apply-immediately
```

## Prevention Best Practices

### 1. Use Ingress Instead of LoadBalancer Services

**Bad (creates AWS LB per service):**
```yaml
apiVersion: v1
kind: Service
metadata:
  name: backend
spec:
  type: LoadBalancer  # ❌ Creates AWS NLB
  ports:
    - port: 3000
```

**Good (single ALB for all services):**
```yaml
apiVersion: v1
kind: Service
metadata:
  name: backend
spec:
  type: ClusterIP  # ✅ Internal only
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: main-ingress
  annotations:
    alb.ingress.kubernetes.io/scheme: internet-facing
spec:
  ingressClassName: alb
  rules:
    - host: api.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: backend
                port:
                  number: 3000
```

**Benefits:**
- Single Application Load Balancer for all services
- All managed through Ingress resource
- Easier to track and destroy
- Cost-effective

### 2. Tag Resources Properly

In Terraform, ensure consistent tagging:
```hcl
tags = merge(local.common_tags, {
  "kubernetes.io/cluster/${var.cluster_name}" = "owned"
})
```

### 3. Use Helm Pre-Delete Hooks

Add to your Helm charts:
```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: pre-delete-cleanup
  annotations:
    helm.sh/hook: pre-delete
    helm.sh/hook-weight: "-5"
    helm.sh/hook-delete-policy: hook-succeeded
---
apiVersion: batch/v1
kind: Job
metadata:
  name: cleanup-loadbalancers
  annotations:
    helm.sh/hook: pre-delete
    helm.sh/hook-weight: "-5"
spec:
  template:
    spec:
      serviceAccountName: pre-delete-cleanup
      containers:
      - name: kubectl
        image: bitnami/kubectl:latest
        command:
        - /bin/sh
        - -c
        - |
          # Delete all LoadBalancer services
          kubectl get svc -l app.kubernetes.io/instance={{ .Release.Name }} \
            -o name | xargs -r kubectl delete
      restartPolicy: OnFailure
```

### 4. Terraform Lifecycle Rules

For critical resources:
```hcl
resource "aws_db_instance" "main" {
  # ...
  deletion_protection = var.environment == "prod" ? false : false
  skip_final_snapshot = var.environment == "prod" ? false : true
  
  lifecycle {
    prevent_destroy = false  # Allow Terraform destroy
  }
}
```

## Recommended Destroy Workflow

### Clean Teardown Process

1. **Delete Helm Releases First**
   ```bash
   helm uninstall housescanner -n housescanner-prod --wait
   ```

2. **Verify Kubernetes Cleanup**
   ```bash
   kubectl get svc -n housescanner-prod -o wide
   # Should show no LoadBalancer services
   ```

3. **Run Cleanup Script**
   ```bash
   ./scripts/k8s/cleanup-k8s-resources.sh housescanner-prod $(cd k8s/terraform/environments/prod && terraform output -raw vpc_id)
   ```

4. **Destroy Infrastructure**
   ```bash
   make prod-infra-destroy
   ```

### Quick Teardown (Using Updated Makefile)

```bash
# Now handles everything automatically
make prod-infra-destroy
```

## Cost Considerations

### Resources That Incur Costs Even When "Deleted"

1. **Elastic IPs** - $0.005/hour if not attached
2. **EBS Snapshots** - Created by final snapshot
3. **S3 Bucket Contents** - Billed per GB stored
4. **CloudWatch Logs** - Retained logs

### Complete Cleanup Checklist

```bash
# 1. Delete EBS snapshots
aws ec2 describe-snapshots \
  --owner-ids self \
  --filters "Name=tag:Project,Values=HouseScanner" \
  --query 'Snapshots[*].SnapshotId' --output text | \
  xargs -n1 aws ec2 delete-snapshot --snapshot-id

# 2. Empty and delete S3 buckets
aws s3 rm s3://housescanner-images-eu-20251019 --recursive
aws s3 rb s3://housescanner-images-eu-20251019

# 3. Delete CloudWatch log groups
aws logs describe-log-groups \
  --log-group-name-prefix /aws/eks/housescanner \
  --query 'logGroups[*].logGroupName' --output text | \
  xargs -n1 aws logs delete-log-group --log-group-name

# 4. Release Elastic IPs
aws ec2 describe-addresses \
  --filters "Name=tag:Project,Values=HouseScanner" \
  --query 'Addresses[*].AllocationId' --output text | \
  xargs -n1 aws ec2 release-address --allocation-id
```

## Summary

**Issues:**
- Kubernetes creates AWS resources outside Terraform
- Dependency chains block VPC deletion
- RDS deletion protection prevents cleanup

**Solutions:**
- Automated cleanup script
- Enhanced Makefile targets
- Use Ingress instead of LoadBalancer services
- Proper resource tagging
- Helm pre-delete hooks

**Result:**
Clean, automated teardown process that handles all edge cases.
