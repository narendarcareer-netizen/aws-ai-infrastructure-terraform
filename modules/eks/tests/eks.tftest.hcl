# Unit tests for the EKS module using mocked providers.
# Run with: terraform test (no AWS account or credentials needed).

mock_provider "aws" {}
mock_provider "tls" {}

variables {
  cluster_name       = "test-cluster"
  vpc_id             = "vpc-0123456789abcdef0"
  private_subnet_ids = ["subnet-private-a", "subnet-private-b"]
  public_subnet_ids  = ["subnet-public-a", "subnet-public-b"]
}

run "gpu_node_group_disabled_by_default" {
  command = plan

  assert {
    condition     = length(aws_eks_node_group.gpu) == 0
    error_message = "GPU node group must not be created unless enable_gpu_node_group is true"
  }

  assert {
    condition     = aws_eks_node_group.general.disk_size == 20
    error_message = "general node group should default to a 20 GiB disk"
  }
}

run "gpu_node_group_created_with_taint_when_enabled" {
  command = plan

  variables {
    enable_gpu_node_group = true
  }

  assert {
    condition     = length(aws_eks_node_group.gpu) == 1
    error_message = "GPU node group should be created when enable_gpu_node_group is true"
  }

  assert {
    condition     = one(aws_eks_node_group.gpu[0].taint).key == "nvidia.com/gpu"
    error_message = "GPU node group must be tainted nvidia.com/gpu so CPU workloads stay off it"
  }

  assert {
    condition     = one(aws_eks_node_group.gpu[0].taint).effect == "NO_SCHEDULE"
    error_message = "GPU taint effect should be NO_SCHEDULE"
  }

  assert {
    condition     = aws_eks_node_group.gpu[0].disk_size == 100
    error_message = "GPU node group should default to a 100 GiB disk (LLM images + model cache)"
  }
}

run "disk_sizes_are_configurable" {
  command = plan

  variables {
    enable_gpu_node_group = true
    general_disk_size_gb  = 30
    gpu_disk_size_gb      = 150
  }

  assert {
    condition     = aws_eks_node_group.general.disk_size == 30
    error_message = "general_disk_size_gb should reach the general node group"
  }

  assert {
    condition     = aws_eks_node_group.gpu[0].disk_size == 150
    error_message = "gpu_disk_size_gb should reach the GPU node group"
  }
}

run "capacity_type_defaults_to_on_demand" {
  command = plan

  variables {
    enable_gpu_node_group = true
  }

  assert {
    condition     = aws_eks_node_group.general.capacity_type == "ON_DEMAND"
    error_message = "general node group should default to ON_DEMAND capacity"
  }

  assert {
    condition     = aws_eks_node_group.gpu[0].capacity_type == "ON_DEMAND"
    error_message = "GPU node group should default to ON_DEMAND capacity"
  }
}

run "capacity_type_is_configurable_per_node_group" {
  command = plan

  variables {
    enable_gpu_node_group = true
    general_capacity_type = "SPOT"
    gpu_capacity_type     = "SPOT"
  }

  assert {
    condition     = aws_eks_node_group.general.capacity_type == "SPOT"
    error_message = "general_capacity_type should reach the general node group"
  }

  assert {
    condition     = aws_eks_node_group.gpu[0].capacity_type == "SPOT"
    error_message = "gpu_capacity_type should reach the GPU node group"
  }
}

run "cluster_log_types_default_to_all_five" {
  command = plan

  assert {
    condition     = length(aws_eks_cluster.this.enabled_cluster_log_types) == 5
    error_message = "cluster should log all five control-plane types by default"
  }

  assert {
    condition = alltrue([
      for t in ["api", "audit", "authenticator", "controllerManager", "scheduler"] :
      contains(aws_eks_cluster.this.enabled_cluster_log_types, t)
    ])
    error_message = "default cluster log types should be api, audit, authenticator, controllerManager, scheduler"
  }
}

run "cluster_log_types_are_configurable" {
  command = plan

  variables {
    cluster_log_types = ["api", "audit"]
  }

  assert {
    condition     = length(aws_eks_cluster.this.enabled_cluster_log_types) == 2
    error_message = "cluster_log_types override should reach the cluster"
  }

  assert {
    condition = alltrue([
      for t in ["api", "audit"] :
      contains(aws_eks_cluster.this.enabled_cluster_log_types, t)
    ])
    error_message = "cluster should log only api and audit when configured so"
  }
}

run "secrets_encryption_is_enabled" {
  command = plan

  assert {
    condition     = contains(aws_eks_cluster.this.encryption_config[0].resources, "secrets")
    error_message = "cluster must encrypt Kubernetes secrets with the KMS key"
  }

  assert {
    condition     = aws_kms_key.eks.enable_key_rotation == true
    error_message = "KMS key rotation should be on"
  }
}
