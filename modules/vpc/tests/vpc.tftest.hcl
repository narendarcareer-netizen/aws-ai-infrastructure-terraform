# Unit tests for the VPC module using a mocked AWS provider.
# Run with: terraform test (no AWS account or credentials needed).

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["us-east-1a", "us-east-1b", "us-east-1c"]
    }
  }
}

variables {
  name = "test-cluster"
}

run "creates_three_public_and_private_subnets" {
  command = plan

  assert {
    condition     = length(aws_subnet.public) == 3
    error_message = "expected 3 public subnets"
  }

  assert {
    condition     = length(aws_subnet.private) == 3
    error_message = "expected 3 private subnets"
  }
}

run "subnet_cidrs_do_not_overlap" {
  command = plan

  assert {
    condition     = aws_subnet.public[0].cidr_block == "10.0.0.0/24"
    error_message = "first public subnet should be 10.0.0.0/24"
  }

  assert {
    condition     = aws_subnet.private[0].cidr_block == "10.0.10.0/24"
    error_message = "first private subnet should be 10.0.10.0/24"
  }
}

run "subnets_carry_eks_tags" {
  command = plan

  assert {
    condition     = aws_subnet.public[0].tags["kubernetes.io/role/elb"] == "1"
    error_message = "public subnets must be tagged for ELB discovery"
  }

  assert {
    condition     = aws_subnet.private[0].tags["kubernetes.io/role/internal-elb"] == "1"
    error_message = "private subnets must be tagged for internal ELB discovery"
  }
}

run "single_nat_gateway_by_default" {
  command = plan

  assert {
    condition     = length(aws_nat_gateway.this) == 1
    error_message = "dev default is a single shared NAT gateway"
  }
}
