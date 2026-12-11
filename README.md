# AWS AI Infrastructure with Terraform

Production-shaped AWS infrastructure for AI workloads, in Terraform:
a VPC, an EKS cluster with a general CPU node group and an optional GPU
node group, IRSA-based IAM, an ECR registry, and an S3 bucket for model
artifacts. Project 2 of a 5-project AI Infrastructure portfolio — it
provisions the cluster that Project 1's inference service
(`ai-fastapi-docker-k8s`) runs on, and the GPU nodes Project 3 (vLLM)
will need.

```
                        ┌─────────────────────────────────────────────┐
                        │  VPC 10.0.0.0/16 (3 AZs)                    │
                        │                                             │
  kubectl / CI ───────► │  EKS control plane (AWS-managed)            │
                        │     │                                       │
                        │  ┌──┴───────────────────────────────────┐   │
                        │  │ private subnets (nodes)              │   │
                        │  │  general node group: t3.medium x2    │   │
                        │  │  gpu node group: g5.xlarge (off)     │   │
                        │  └──────────────────────────────────────┘   │
                        │  public subnets: NLB/ALB via subnet tags    │
                        └─────────────────────────────────────────────┘
  pods ──IRSA──► IAM roles ──► S3 model bucket / EBS volumes
  docker push ─► ECR (ai-inference, scan-on-push, keep last 10)
```

## Layout

| Path | What it is |
|---|---|
| `modules/vpc/` | VPC, 3 public + 3 private subnets, NAT, flow logs (configurable traffic type + retention), EKS subnet tags. Has unit tests. |
| `modules/eks/` | EKS cluster, KMS secrets encryption, OIDC provider, CPU + GPU node groups (configurable disk sizes and capacity type), core addons. Has unit tests. |
| `modules/iam/` | IRSA roles: EBS CSI driver, and the `ai-inference` app role (S3 read-only; trusted namespace/SA configurable). Has unit tests. |
| `environments/dev/` | The deployable root: wires the modules together, adds ECR (tag mutability via `ecr_image_tag_mutability`) + the model bucket. Has unit tests. |
| `examples/ai-inference/` | Project 1's service as a workload on this cluster (IRSA service account, NLB) |

## Design decisions worth knowing

- **IRSA over node permissions.** Pods get AWS access through their
  Kubernetes service account (`ai-inference` can read the model bucket
  and nothing else), not by sharing the node's broad permissions.
- **GPU nodes are opt-in and tainted.** `enable_gpu_node_group = false`
  by default because g5 instances dominate the bill. When on, the group
  carries a `nvidia.com/gpu=true:NoSchedule` taint so only GPU workloads
  land there.
- **One NAT gateway in dev.** `single_nat_gateway = true` saves ~$32/mo
  per extra gateway. Flip it for production HA.
- **Acyclic module graph.** Cluster/node IAM roles live in the `eks`
  module (the cluster needs them before its OIDC provider exists); IRSA
  roles live in `iam` (they need that OIDC provider); the EBS CSI addon
  that consumes an IRSA role is created in the environment root.
- **Secrets encrypted, logs on.** KMS encryption for Kubernetes secrets,
  all five control-plane log types, and VPC flow logs (30-day retention).

## Run it

Prerequisites: Terraform >= 1.5, AWS CLI with credentials
(`aws configure`), kubectl.

```bash
cd environments/dev
cp terraform.tfvars.example terraform.tfvars   # adjust region/name if wanted
terraform init
terraform plan
terraform apply        # ~15-20 min for the cluster + node group
```

Then point kubectl at the cluster and deploy Project 1's service:

```bash
$(terraform output -raw kubeconfig_command)
kubectl get nodes

# Build + push the Project 1 image (from that repo):
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin $(terraform output -raw ecr_repository_url | cut -d/ -f1)
docker build -t $(terraform output -raw ecr_repository_url):latest ../ai-fastapi-docker-k8s
docker push $(terraform output -raw ecr_repository_url):latest

# Fill the two placeholders in examples/ai-inference/ai-inference.yaml
# (ECR URL + IRSA role ARN from terraform outputs), then:
kubectl apply -f ../../examples/ai-inference/ai-inference.yaml
kubectl -n ai get svc ai-inference   # NLB hostname appears after a minute
```

Turn the GPU node group on when you start Project 3:
`enable_gpu_node_group = true` in `terraform.tfvars`, then `terraform apply`.

## Cost (rough, us-east-1, on-demand)

| Piece | ~Monthly |
|---|---|
| EKS control plane | $73 |
| 2 x t3.medium nodes | ~$60 |
| 1 NAT gateway | ~$33 + traffic |
| KMS key, logs, ECR, S3 | a few dollars |
| **Dev total (GPU off)** | **~$170/mo while running** |
| 1 x g5.xlarge GPU node (when on) | ~$730/mo — turn it off when idle |

Run `terraform destroy` when you are done experimenting.

## State

Local state by default. For anything shared, use the S3 backend stub in
`environments/dev/versions.tf`: create the bucket + DynamoDB lock table
first, uncomment the backend block, and run `terraform init -migrate-state`.

## Tests

No AWS account needed — the module tests run against mocked providers:

```bash
make test       # terraform test: 25 passed (VPC 9: subnets, CIDRs, tags, NAT, retention, flow-log traffic type; EKS 8: GPU group, taint, disk sizes, capacity type, encryption, cluster log types; IAM 4: IRSA subjects, S3 read-only scope; dev env 4: S3 hardening, ECR settings, addon wiring)
make validate   # terraform init -backend=false + validate
make fmt        # terraform fmt -recursive
```

CI (`.github/workflows/terraform.yml`) runs fmt-check, validate, and the
unit tests on every push.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `terraform apply` fails creating the node group | Service quota for the instance type in the region — request an increase, or pick another type |
| Nodes never join the cluster | Node role policies missing, or the private subnets have no NAT route (check flow logs) |
| LoadBalancer service stuck `<pending>` | Subnet tags missing/mismatched — public subnets need `kubernetes.io/role/elb=1` and the cluster tag must match the cluster name exactly |
| Pods can't read the model bucket | The service account annotation `eks.amazonaws.com/role-arn` must equal `terraform output ai_inference_role_arn`, and the SA must match the IRSA trust (`ai/ai-inference` by default; set `ai_inference_namespace` / `ai_inference_service_account` in the iam module if yours differs) |
| GPU pods stuck `Pending` | GPU node group is off, or the pod lacks the `nvidia.com/gpu` toleration / resource request |

## Verified on this build

- `terraform fmt -check -recursive`: clean.
- `terraform validate` (dev environment, `-backend=false`): **Success**.
- `terraform test` (mocked providers): **25 passed** — VPC module (9):
  subnet counts, CIDR layout, EKS discovery tags, single-NAT default,
  per-AZ NAT mode, `az_count=2` layout, flow-log retention
  (`flow_log_retention_days`, default 30); EKS module (8): GPU node
  group off by default, GPU taint + 100 GiB disk when enabled,
  configurable disk sizes (`general_disk_size_gb` /
  `gpu_disk_size_gb`), configurable capacity type
  (`general_capacity_type` / `gpu_capacity_type`, ON_DEMAND default,
  SPOT allowed), configurable control-plane log types
  (`cluster_log_types`, all five by default, validated subset),
  KMS secrets encryption with key rotation;
  IAM module (4): ai-inference IRSA trust binds the default
  `ai/ai-inference` service account with the `sts.amazonaws.com`
  audience, the trusted subject follows
  `ai_inference_namespace` / `ai_inference_service_account`, the S3
  policy stays read-only (`GetObject` on `bucket/*`, `ListBucket` on
  the bucket), and the EBS CSI role trusts
  `kube-system/ebs-csi-controller-sa` with the AWS-managed driver
  policy attached; dev environment (4): model bucket is versioned +
  AES256-encrypted + fully private, ECR scans on push with a keep-10
  lifecycle policy, tag mutability follows
  `ecr_image_tag_mutability` (default `MUTABLE`), and the EBS CSI
  addon targets this cluster.
- Example workload YAML: parsed and checked (Namespace, ServiceAccount,
  Deployment, Service).
- `terraform plan` / `apply` were **not** run in this environment (no AWS
  account credentials here) — run them from your own machine with the
  commands above.

## What's next (Project 3)

Deploy an LLM on the GPU node group with vLLM — `gpu-llm-inference-vllm`.
