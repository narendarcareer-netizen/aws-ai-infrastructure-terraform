variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version for the EKS control plane"
  type        = string
  default     = "1.30"

  validation {
    condition     = can(regex("^1\\.[0-9]+$", var.cluster_version))
    error_message = "cluster_version must look like 1.30."
  }
}

variable "cluster_log_types" {
  description = "EKS control-plane log types sent to CloudWatch. All five by default; trim to e.g. [\"api\", \"audit\"] to cut log volume and cost in a dev cluster."
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  validation {
    condition = length(var.cluster_log_types) > 0 && alltrue([
      for t in var.cluster_log_types :
      contains(["api", "audit", "authenticator", "controllerManager", "scheduler"], t)
    ])
    error_message = "cluster_log_types must be a non-empty list drawn from api, audit, authenticator, controllerManager, scheduler."
  }
}

variable "vpc_id" {
  description = "ID of the VPC the cluster runs in"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for the control plane ENIs and nodes"
  type        = list(string)
}

variable "public_subnet_ids" {
  description = "Public subnet IDs (also attached to the cluster so ELBs can be placed)"
  type        = list(string)
}

variable "endpoint_public_access" {
  description = "Expose the Kubernetes API publicly. Convenient for a portfolio/dev cluster; restrict with public_access_cidrs or turn off for production."
  type        = bool
  default     = true
}

variable "public_access_cidrs" {
  description = "CIDRs allowed to reach the public API endpoint"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "general_instance_types" {
  description = "Instance types for the general (CPU) node group"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "general_desired_size" {
  description = "Desired node count for the general node group"
  type        = number
  default     = 2
}

variable "general_min_size" {
  description = "Minimum node count for the general node group"
  type        = number
  default     = 1
}

variable "general_max_size" {
  description = "Maximum node count for the general node group"
  type        = number
  default     = 3
}

variable "general_capacity_type" {
  description = "Capacity type for the general node group. SPOT cuts cost ~60-70% for fault-tolerant CPU workloads; ON_DEMAND for anything that must stay up."
  type        = string
  default     = "ON_DEMAND"

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.general_capacity_type)
    error_message = "general_capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "general_disk_size_gb" {
  description = "Root volume size (GiB) for general node group nodes"
  type        = number
  default     = 20

  validation {
    condition     = var.general_disk_size_gb >= 20
    error_message = "EKS managed node groups require a disk size of at least 20 GiB."
  }
}

variable "enable_gpu_node_group" {
  description = "Create the GPU node group for LLM inference (Project 3). Off by default: g5 instances are the expensive part of this stack."
  type        = bool
  default     = false
}

variable "gpu_instance_types" {
  description = "Instance types for the GPU node group (g5 = NVIDIA A10G)"
  type        = list(string)
  default     = ["g5.xlarge"]
}

variable "gpu_desired_size" {
  description = "Desired node count for the GPU node group"
  type        = number
  default     = 1
}

variable "gpu_max_size" {
  description = "Maximum node count for the GPU node group"
  type        = number
  default     = 2
}

variable "gpu_capacity_type" {
  description = "Capacity type for the GPU node group. SPOT g5 instances are much cheaper for batch inference, but can be reclaimed — keep ON_DEMAND for latency-sensitive serving."
  type        = string
  default     = "ON_DEMAND"

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.gpu_capacity_type)
    error_message = "gpu_capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "gpu_disk_size_gb" {
  description = "Root volume size (GiB) for GPU node group nodes. Larger than the general default: LLM serving images and model caches are big."
  type        = number
  default     = 100

  validation {
    condition     = var.gpu_disk_size_gb >= 20
    error_message = "EKS managed node groups require a disk size of at least 20 GiB."
  }
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
  default     = {}
}
