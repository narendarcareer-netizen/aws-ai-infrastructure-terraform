# Unit tests for the IAM (IRSA) module using a mocked AWS provider.
# Run with: terraform test (no AWS account or credentials needed).
#
# The point of these tests is the trust boundary: each role must be
# assumable by exactly one Kubernetes service account, and the app role
# must stay read-only on the model bucket.

mock_provider "aws" {}

variables {
  cluster_name      = "test-cluster"
  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/TEST123"
  # Full https:// URL on purpose: the module strips the scheme because IAM
  # condition keys use the bare host/path.
  oidc_provider_url = "https://oidc.eks.us-east-1.amazonaws.com/id/TEST123"
  model_bucket_arn  = "arn:aws:s3:::test-cluster-models-abc123"
}

run "ai_inference_trust_binds_default_service_account" {
  command = plan

  assert {
    condition     = jsondecode(aws_iam_role.ai_inference.assume_role_policy).Statement[0].Action == "sts:AssumeRoleWithWebIdentity"
    error_message = "ai-inference role must be assumed via web identity (IRSA)"
  }

  assert {
    condition     = jsondecode(aws_iam_role.ai_inference.assume_role_policy).Statement[0].Condition.StringEquals["oidc.eks.us-east-1.amazonaws.com/id/TEST123:sub"] == "system:serviceaccount:ai:ai-inference"
    error_message = "ai-inference role must trust only the ai/ai-inference service account by default"
  }

  assert {
    condition     = jsondecode(aws_iam_role.ai_inference.assume_role_policy).Statement[0].Condition.StringEquals["oidc.eks.us-east-1.amazonaws.com/id/TEST123:aud"] == "sts.amazonaws.com"
    error_message = "ai-inference trust policy must pin the audience to sts.amazonaws.com"
  }

  assert {
    condition     = aws_iam_role.ai_inference.name == "test-cluster-ai-inference"
    error_message = "ai-inference role name should be prefixed with the cluster name"
  }
}

run "ai_inference_subject_is_configurable" {
  command = plan

  variables {
    ai_inference_namespace       = "ml"
    ai_inference_service_account = "inference-api"
  }

  assert {
    condition     = jsondecode(aws_iam_role.ai_inference.assume_role_policy).Statement[0].Condition.StringEquals["oidc.eks.us-east-1.amazonaws.com/id/TEST123:sub"] == "system:serviceaccount:ml:inference-api"
    error_message = "ai_inference_namespace / ai_inference_service_account should reach the trust policy subject"
  }
}

run "ai_inference_s3_policy_is_read_only_and_scoped" {
  command = plan

  assert {
    condition     = length(jsondecode(aws_iam_role_policy.ai_inference_s3.policy).Statement) == 2
    error_message = "ai-inference S3 policy should have exactly two statements (GetObject + ListBucket)"
  }

  assert {
    condition     = contains(jsondecode(aws_iam_role_policy.ai_inference_s3.policy).Statement[0].Action, "s3:GetObject") && length(jsondecode(aws_iam_role_policy.ai_inference_s3.policy).Statement[0].Action) == 1
    error_message = "first statement must allow only s3:GetObject"
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.ai_inference_s3.policy).Statement[0].Resource == "arn:aws:s3:::test-cluster-models-abc123/*"
    error_message = "GetObject must be scoped to objects in the model bucket"
  }

  assert {
    condition     = contains(jsondecode(aws_iam_role_policy.ai_inference_s3.policy).Statement[1].Action, "s3:ListBucket") && length(jsondecode(aws_iam_role_policy.ai_inference_s3.policy).Statement[1].Action) == 1
    error_message = "second statement must allow only s3:ListBucket"
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.ai_inference_s3.policy).Statement[1].Resource == "arn:aws:s3:::test-cluster-models-abc123"
    error_message = "ListBucket must be scoped to the model bucket itself"
  }
}

run "ebs_csi_role_uses_managed_policy_and_kube_system_sa" {
  command = plan

  assert {
    condition     = jsondecode(aws_iam_role.ebs_csi.assume_role_policy).Statement[0].Condition.StringEquals["oidc.eks.us-east-1.amazonaws.com/id/TEST123:sub"] == "system:serviceaccount:kube-system:ebs-csi-controller-sa"
    error_message = "EBS CSI role must trust only the kube-system/ebs-csi-controller-sa service account"
  }

  assert {
    condition     = aws_iam_role_policy_attachment.ebs_csi.policy_arn == "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
    error_message = "EBS CSI role must attach the AWS-managed AmazonEBSCSIDriverPolicy"
  }

  assert {
    condition     = aws_iam_role.ebs_csi.name == "test-cluster-ebs-csi"
    error_message = "EBS CSI role name should be prefixed with the cluster name"
  }
}
