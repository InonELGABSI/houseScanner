locals {
  common_tags = merge(
    {
      Project     = "HouseScanner"
      Environment = "production"
      ManagedBy   = "Terraform"
      Region      = var.aws_region
    },
    var.additional_tags
  )
}

# VPC Module
module "vpc" {
  source = "../../modules/vpc"

  name_prefix          = var.name_prefix
  vpc_cidr             = var.vpc_cidr
  cluster_name         = var.cluster_name
  region               = var.aws_region
  enable_nat_gateway   = var.enable_nat_gateway
  single_nat_gateway   = var.single_nat_gateway
  enable_vpc_endpoints = var.enable_vpc_endpoints

  tags = local.common_tags
}

# EKS Module
module "eks" {
  source = "../../modules/eks"

  name_prefix         = var.name_prefix
  cluster_name        = var.cluster_name
  kubernetes_version  = var.kubernetes_version
  vpc_id              = module.vpc.vpc_id
  private_subnet_ids  = module.vpc.private_subnet_ids
  public_subnet_ids   = module.vpc.public_subnet_ids
  node_instance_types = var.node_instance_types
  node_desired_size   = var.node_desired_size
  node_min_size       = var.node_min_size
  node_max_size       = var.node_max_size
  s3_bucket_name      = var.s3_bucket_name

  tags = local.common_tags

  depends_on = [module.vpc]
}

# EKS Platform Addons (CSI drivers, ALB controller IAM)
module "eks_addons" {
  source = "../../modules/eks-addons"

  name_prefix        = var.name_prefix
  cluster_name       = var.cluster_name
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_provider_url  = module.eks.oidc_provider_url

  tags = local.common_tags

  depends_on = [module.eks]
}

# RDS Module
module "rds" {
  source = "../../modules/rds"

  name_prefix             = var.name_prefix
  vpc_id                  = module.vpc.vpc_id
  subnet_ids              = module.vpc.private_subnet_ids
  # Allow access from both EKS control plane and the shared cluster security group (includes nodes)
  allowed_security_groups = [
    module.eks.cluster_security_group_id,
    module.eks.cluster_shared_security_group_id
  ]
  instance_class          = var.db_instance_class
  allocated_storage       = var.db_allocated_storage
  multi_az                = var.db_multi_az
  master_password         = var.db_master_password
  deletion_protection     = false
  skip_final_snapshot     = true

  tags = local.common_tags

  depends_on = [module.vpc, module.eks]
}

# ElastiCache Module
module "elasticache" {
  source = "../../modules/elasticache"

  name_prefix             = var.name_prefix
  vpc_id                  = module.vpc.vpc_id
  subnet_ids              = module.vpc.private_subnet_ids
  # Allow access from both EKS control plane and the shared cluster security group (includes nodes)
  allowed_security_groups = [
    module.eks.cluster_security_group_id,
    module.eks.cluster_shared_security_group_id
  ]
  node_type               = var.redis_node_type
  num_cache_nodes         = var.redis_num_cache_nodes
  auth_token              = var.redis_auth_token

  tags = local.common_tags

  depends_on = [module.vpc, module.eks]
}

# S3 Module
module "s3" {
  source = "../../modules/s3"

  bucket_name       = var.s3_bucket_name
  allowed_role_arns = [module.eks.s3_access_role_arn]

  tags = local.common_tags

  depends_on = [module.eks]
}
