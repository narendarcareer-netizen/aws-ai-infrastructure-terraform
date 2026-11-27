variable "cluster_name" {
  description = "EKS cluster name, used as a prefix for role names"
  type        = string
}

variable "oidc_provider_arn" {
  description = "ARN of the EKS cluster OIDC provider (for IRSA trust policies)"
  type        = string
}

variable "oidc_provider_url" {
  description = "URL of the EKS cluster OIDC provider, without https:// (for IRSA trust policies)"
  type        = string
}

variable "model_bucket_arn" {
  description = "ARN of the S3 bucket holding model artifacts; the ai-inference app role gets read access"
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
  default     = {}
}
