output "cluster_name" {
  description = "EKS cluster name"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint"
  value       = module.eks.cluster_endpoint
}

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "ecr_repository_url" {
  description = "Push the Project 1 image here: docker push <url>:latest"
  value       = aws_ecr_repository.ai_inference.repository_url
}

output "model_bucket_name" {
  description = "S3 bucket for model artifacts"
  value       = aws_s3_bucket.models.bucket
}

output "ai_inference_role_arn" {
  description = "Annotate the ai-inference service account with eks.amazonaws.com/role-arn = this"
  value       = module.iam.ai_inference_role_arn
}

output "kubeconfig_command" {
  description = "Run this to point kubectl at the cluster"
  value       = "aws eks update-kubeconfig --name ${module.eks.cluster_name} --region ${var.region}"
}
