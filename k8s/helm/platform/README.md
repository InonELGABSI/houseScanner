# Platform Setup Guide - AWS EKS Addons

After Terraform provisions the infrastructure, install platform addons.

## Prerequisites

```bash
# Configure kubectl
aws eks update-kubeconfig --region eu-central-1 --name housescanner-prod

# Verify connection
kubectl get nodes

# Add EKS Helm repo
helm repo add eks https://aws.github.io/eks-charts
helm repo update
```

## 1. AWS Load Balancer Controller

**Purpose:** Provisions ALB/NLB from Kubernetes Ingress/Service objects

```bash
# Get IAM role ARN from Terraform
cd k8s/terraform/environments/prod
ALB_ROLE_ARN=$(terraform output -raw eks_lb_controller_role_arn)

# Install via Helm
helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system \
  -f ../../helm/platform/alb-controller-values.yaml \
  --set clusterName=housescanner-prod \
  --set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"=$ALB_ROLE_ARN \
  --wait

# Verify
kubectl get deployment -n kube-system aws-load-balancer-controller
```

## 2. Storage is Ready

EBS CSI driver and StorageClass are installed by Terraform.

```bash
# Verify
kubectl get storageclass
# Should see: ebs-gp3 (default)

kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-ebs-csi-driver
```

## 3. Optional: ExternalDNS

**Purpose:** Automatically create Route53 records for Ingress

```bash
# Add external-dns Helm repo
helm repo add external-dns https://kubernetes-sigs.github.io/external-dns/

# Create IAM policy and role (manual or Terraform)
# Then install:
helm upgrade --install external-dns external-dns/external-dns \
  -n kube-system \
  --set provider=aws \
  --set policy=sync \
  --set registry=txt \
  --set txtOwnerId=housescanner-prod \
  --set domainFilters[0]=housescanner.com \
  --set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"=<EXTERNAL_DNS_ROLE_ARN>
```

## 4. Optional: cert-manager

**Purpose:** Automate TLS certificate issuance

```bash
# Install cert-manager
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.13.3/cert-manager.yaml

# Create Let's Encrypt issuer
kubectl apply -f - <<EOF
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod
spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: admin@housescanner.com
    privateKeySecretRef:
      name: letsencrypt-prod
    solvers:
    - http01:
        ingress:
          class: alb
EOF
```

## 5. Platform Ready

Now you can deploy applications with:
- **Ingress** → ALB provisioned automatically
- **PVC** → EBS volumes provisioned automatically
- **DNS** → Route53 records created automatically (if ExternalDNS enabled)
- **TLS** → Certificates issued automatically (if cert-manager enabled)

## Verification Checklist

```bash
# EBS CSI Driver
kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-ebs-csi-driver

# ALB Controller
kubectl get deployment -n kube-system aws-load-balancer-controller

# Storage Class
kubectl get storageclass ebs-gp3

# ExternalDNS (if installed)
kubectl get pods -n kube-system -l app.kubernetes.io/name=external-dns

# cert-manager (if installed)
kubectl get pods -n cert-manager
```

## Next Steps

Deploy your application:
```bash
cd k8s
make prod-deploy
```

The Ingress will automatically:
1. Create an ALB
2. Create Route53 records (if ExternalDNS enabled)
3. Issue TLS certificates (if cert-manager enabled)
