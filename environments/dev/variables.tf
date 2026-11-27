variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "Name for the EKS cluster and the VPC (subnet tags must match the cluster name)"
  type        = string
  default     = "ai-platform-dev"
}

variable "cluster_version" {
  description = "Kubernetes version"
  type        = string
  default     = "1.30"
}

variable "enable_gpu_node_group" {
  description = "Create the GPU node group (Project 3). Off by default — it is the expensive part."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
  default = {
    Project     = "ai-infrastructure-portfolio"
    Environment = "dev"
    ManagedBy   = "terraform"
  }
}
