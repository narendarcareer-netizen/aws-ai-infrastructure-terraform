output "ebs_csi_role_arn" {
  description = "ARN of the IRSA role for the EBS CSI driver"
  value       = aws_iam_role.ebs_csi.arn
}

output "ai_inference_role_arn" {
  description = "ARN of the IRSA role for the ai-inference service account (annotate the SA with this)"
  value       = aws_iam_role.ai_inference.arn
}
