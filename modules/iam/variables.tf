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

variable "ai_inference_namespace" {
  description = "Kubernetes namespace of the ai-inference service account the IRSA role trusts"
  type        = string
  default     = "ai"

  validation {
    # Kubernetes namespaces are DNS labels: lowercase alphanumerics and '-'.
    condition     = can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", var.ai_inference_namespace))
    error_message = "ai_inference_namespace must be a valid Kubernetes namespace (lowercase DNS label)."
  }
}

variable "ai_inference_service_account" {
  description = "Kubernetes service account name the ai-inference IRSA role trusts"
  type        = string
  default     = "ai-inference"

  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", var.ai_inference_service_account))
    error_message = "ai_inference_service_account must be a valid Kubernetes service account name (lowercase DNS label)."
  }
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
  default     = {}
}
