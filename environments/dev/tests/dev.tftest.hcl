# Unit tests for the dev environment composition using mocked providers.
# Run with: terraform test (no AWS account or credentials needed).
#
# The module tests cover VPC/EKS/IAM internals; these cover what the
# environment itself owns: the model-artifacts bucket hardening, the
# ECR repository settings, and the module wiring (EBS CSI addon ->
# IAM module role).

mock_provider "aws" {
  # The VPC module slices this list to az_count (3) — a bare mock
  # returns too few names and the plan fails before any assertion.
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["us-east-1a", "us-east-1b", "us-east-1c"]
    }
  }
}
mock_provider "tls" {}

variables {
  cluster_name = "test-cluster"
}

run "model_bucket_is_versioned_encrypted_and_private" {
  command = plan

  assert {
    condition     = aws_s3_bucket_versioning.models.versioning_configuration[0].status == "Enabled"
    error_message = "model bucket must keep versioning enabled (model artifacts are overwritten, never lost)"
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.models.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256"
    error_message = "model bucket must default to AES256 server-side encryption"
  }

  assert {
    condition = (
      aws_s3_bucket_public_access_block.models.block_public_acls &&
      aws_s3_bucket_public_access_block.models.block_public_policy &&
      aws_s3_bucket_public_access_block.models.ignore_public_acls &&
      aws_s3_bucket_public_access_block.models.restrict_public_buckets
    )
    error_message = "model bucket must block every form of public access"
  }
}

run "ecr_scans_on_push_and_defaults_mutable" {
  command = plan

  assert {
    condition     = aws_ecr_repository.ai_inference.image_tag_mutability == "MUTABLE"
    error_message = "ECR tags default to MUTABLE in dev (easy re-push while iterating)"
  }

  assert {
    condition     = aws_ecr_repository.ai_inference.image_scanning_configuration[0].scan_on_push == true
    error_message = "ECR must scan images on push"
  }

  assert {
    condition     = jsondecode(aws_ecr_lifecycle_policy.ai_inference.policy).rules[0].selection.countNumber == 10
    error_message = "ECR lifecycle policy must keep only the last 10 images"
  }
}

run "ecr_immutable_tags_when_requested" {
  command = plan

  variables {
    ecr_image_tag_mutability = "IMMUTABLE"
  }

  assert {
    condition     = aws_ecr_repository.ai_inference.image_tag_mutability == "IMMUTABLE"
    error_message = "ecr_image_tag_mutability=IMMUTABLE must reach the repository (SHA-tagged CI deploys must not be overwritable)"
  }
}

run "ebs_csi_addon_uses_iam_module_role" {
  command = plan

  assert {
    condition     = aws_eks_addon.ebs_csi.addon_name == "aws-ebs-csi-driver"
    error_message = "the EBS CSI addon must be installed for persistent volumes"
  }

  # Note: service_account_role_arn = module.iam.ebs_csi_role_arn is
  # wired in main.tf but not value-asserted here — a computed ARN is
  # unknown at plan, and a mocked apply fails the provider's ARN
  # format validation on mock-generated values. The role itself (trust
  # policy + EBS CSI managed policy) is pinned by the IAM module tests.

  assert {
    condition     = aws_eks_addon.ebs_csi.cluster_name == module.eks.cluster_name
    error_message = "EBS CSI addon must target the cluster this environment creates"
  }
}
