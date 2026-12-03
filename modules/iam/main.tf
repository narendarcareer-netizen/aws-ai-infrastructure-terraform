# IRSA roles for EKS workloads.
#
# IRSA (IAM Roles for Service Accounts) is the important pattern here: a pod
# gets AWS permissions through its Kubernetes service account, instead of
# every pod on a node sharing the node's permissions. The ai-inference role
# below can read model artifacts from S3 and nothing else.
#
# The cluster and node roles live in the eks module: the cluster needs them
# before its OIDC provider exists, and IRSA needs that OIDC provider — so
# splitting it this way keeps the dependency graph acyclic.

locals {
  # Strip https:// — IAM condition keys use the bare host/path.
  oidc_host = replace(var.oidc_provider_url, "https://", "")
}

# --- IRSA: EBS CSI driver ---------------------------------------------------
# The EBS CSI addon needs to create/attach volumes; give it its own role
# bound to the ebs-csi-controller-sa service account in kube-system.

resource "aws_iam_role" "ebs_csi" {
  name = "${var.cluster_name}-ebs-csi"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRoleWithWebIdentity"
      Effect = "Allow"
      Principal = {
        Federated = var.oidc_provider_arn
      }
      Condition = {
        StringEquals = {
          "${local.oidc_host}:sub" = "system:serviceaccount:kube-system:ebs-csi-controller-sa"
          "${local.oidc_host}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.ebs_csi.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

# --- IRSA: ai-inference app -------------------------------------------------
# The inference pods (Project 1's service) read model artifacts from S3.
# Bound to the ai-inference service account in the ai namespace by default;
# override ai_inference_namespace / ai_inference_service_account if the
# workload runs under a different namespace or service account name.

resource "aws_iam_role" "ai_inference" {
  name = "${var.cluster_name}-ai-inference"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRoleWithWebIdentity"
      Effect = "Allow"
      Principal = {
        Federated = var.oidc_provider_arn
      }
      Condition = {
        StringEquals = {
          "${local.oidc_host}:sub" = "system:serviceaccount:${var.ai_inference_namespace}:${var.ai_inference_service_account}"
          "${local.oidc_host}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "ai_inference_s3" {
  name = "${var.cluster_name}-ai-inference-s3-read"
  role = aws_iam_role.ai_inference.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action   = ["s3:GetObject"]
        Effect   = "Allow"
        Resource = "${var.model_bucket_arn}/*"
      },
      {
        Action   = ["s3:ListBucket"]
        Effect   = "Allow"
        Resource = var.model_bucket_arn
      },
    ]
  })
}
