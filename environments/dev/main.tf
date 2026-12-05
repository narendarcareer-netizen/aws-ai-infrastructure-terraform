# Dev environment: VPC -> EKS -> IRSA -> addons, plus the two supporting
# pieces the platform needs: an ECR repo for the inference image and an S3
# bucket for model artifacts.

module "vpc" {
  source = "../../modules/vpc"

  name               = var.cluster_name
  single_nat_gateway = true # dev: one NAT gateway (~$32/mo saved vs per-AZ)
  tags               = var.tags
}

module "eks" {
  source = "../../modules/eks"

  cluster_name          = var.cluster_name
  cluster_version       = var.cluster_version
  vpc_id                = module.vpc.vpc_id
  private_subnet_ids    = module.vpc.private_subnet_ids
  public_subnet_ids     = module.vpc.public_subnet_ids
  enable_gpu_node_group = var.enable_gpu_node_group
  tags                  = var.tags
}

# Model artifacts bucket. Versioned + encrypted + private; the inference
# pods read from it via IRSA (see the iam module).
resource "aws_s3_bucket" "models" {
  bucket_prefix = "${var.cluster_name}-models-"

  tags = var.tags
}

resource "aws_s3_bucket_versioning" "models" {
  bucket = aws_s3_bucket.models.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "models" {
  bucket = aws_s3_bucket.models.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "models" {
  bucket = aws_s3_bucket.models.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

module "iam" {
  source = "../../modules/iam"

  cluster_name      = var.cluster_name
  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_provider_url = module.eks.oidc_provider_url
  model_bucket_arn  = aws_s3_bucket.models.arn
  tags              = var.tags
}

# Created here (not in the eks module) because it consumes the IRSA role:
# cluster -> OIDC provider -> IRSA role -> addon.
resource "aws_eks_addon" "ebs_csi" {
  cluster_name             = module.eks.cluster_name
  addon_name               = "aws-ebs-csi-driver"
  service_account_role_arn = module.iam.ebs_csi_role_arn
}

# Container registry for the Project 1 inference image.
resource "aws_ecr_repository" "ai_inference" {
  name                 = "ai-inference"
  image_tag_mutability = var.ecr_image_tag_mutability

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = var.tags
}

resource "aws_ecr_lifecycle_policy" "ai_inference" {
  repository = aws_ecr_repository.ai_inference.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
