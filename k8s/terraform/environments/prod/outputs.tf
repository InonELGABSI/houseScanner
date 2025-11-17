# VPC Outputs
output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs"
  value       = module.vpc.private_subnet_ids
}

output "public_subnet_ids" {
  description = "Public subnet IDs"
  value       = module.vpc.public_subnet_ids
}

# EKS Outputs
output "eks_cluster_id" {
  description = "EKS cluster ID"
  value       = module.eks.cluster_id
}

output "eks_cluster_endpoint" {
  description = "EKS cluster endpoint"
  value       = module.eks.cluster_endpoint
}

output "eks_cluster_name" {
  description = "EKS cluster name"
  value       = var.cluster_name
}

output "eks_oidc_provider_arn" {
  description = "ARN of the OIDC provider"
  value       = module.eks.oidc_provider_arn
}

output "eks_s3_access_role_arn" {
  description = "ARN of the IAM role for S3 access"
  value       = module.eks.s3_access_role_arn
}

output "eks_lb_controller_role_arn" {
  description = "ARN of the IAM role for AWS Load Balancer Controller"
  value       = module.eks_addons.alb_controller_role_arn
}

output "ebs_csi_driver_role_arn" {
  description = "ARN of the IAM role for EBS CSI driver"
  value       = module.eks_addons.ebs_csi_driver_role_arn
}

output "storage_class_name" {
  description = "Default storage class for persistent volumes"
  value       = module.eks_addons.storage_class_name
}

# RDS Outputs
output "rds_endpoint" {
  description = "RDS endpoint"
  value       = module.rds.db_endpoint
}

output "rds_address" {
  description = "RDS address"
  value       = module.rds.db_address
}

output "rds_port" {
  description = "RDS port"
  value       = module.rds.db_port
}

output "rds_database_name" {
  description = "RDS database name"
  value       = module.rds.db_name
}

output "rds_username" {
  description = "RDS username"
  value       = module.rds.db_username
  sensitive   = true
}

output "rds_password" {
  description = "RDS password"
  value       = module.rds.db_password
  sensitive   = true
}

# ElastiCache Outputs
output "redis_endpoint" {
  description = "Redis primary endpoint"
  value       = module.elasticache.primary_endpoint
}

output "redis_port" {
  description = "Redis port"
  value       = module.elasticache.port
}

output "redis_auth_token" {
  description = "Redis auth token"
  value       = module.elasticache.auth_token
  sensitive   = true
}

# S3 Outputs
output "s3_bucket_name" {
  description = "S3 bucket name"
  value       = module.s3.bucket_name
}

output "s3_bucket_arn" {
  description = "S3 bucket ARN"
  value       = module.s3.bucket_arn
}

# Kubeconfig Command
output "configure_kubectl" {
  description = "Command to configure kubectl"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${var.cluster_name}"
}

# Summary
output "deployment_summary" {
  description = "Deployment summary"
  value = {
    region           = var.aws_region
    cluster_name     = var.cluster_name
    vpc_id           = module.vpc.vpc_id
    rds_endpoint     = module.rds.db_endpoint
    redis_endpoint   = module.elasticache.primary_endpoint
    s3_bucket        = module.s3.bucket_name
    configure_kubectl = "aws eks update-kubeconfig --region ${var.aws_region} --name ${var.cluster_name}"
  }
}
