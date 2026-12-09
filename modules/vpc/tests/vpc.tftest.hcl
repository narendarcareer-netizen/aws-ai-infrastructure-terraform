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

run "per_az_nat_gateways_when_single_disabled" {
  command = plan

  variables {
    single_nat_gateway = false
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 3
    error_message = "production mode should create one NAT gateway per AZ"
  }

  assert {
    condition     = length(aws_eip.nat) == 3
    error_message = "each NAT gateway needs its own Elastic IP"
  }
}

run "two_az_layout" {
  command = plan

  variables {
    az_count = 2
  }

  assert {
    condition     = length(aws_subnet.public) == 2 && length(aws_subnet.private) == 2
    error_message = "az_count=2 should create 2 public and 2 private subnets"
  }

  assert {
    condition     = aws_subnet.private[1].cidr_block == "10.0.11.0/24"
    error_message = "second private subnet should be 10.0.11.0/24"
  }
}

run "flow_log_retention_is_configurable" {
  command = plan

  variables {
    flow_log_retention_days = 90
  }

  assert {
    condition     = aws_cloudwatch_log_group.flow_logs.retention_in_days == 90
    error_message = "flow-log retention should follow flow_log_retention_days"
  }
}

run "flow_log_captures_all_traffic_by_default" {
  command = plan

  assert {
    condition     = aws_flow_log.this.traffic_type == "ALL"
    error_message = "flow logs should capture ALL traffic by default"
  }
}

run "flow_log_traffic_type_is_configurable" {
  command = plan

  variables {
    flow_log_traffic_type = "REJECT"
  }

  assert {
    condition     = aws_flow_log.this.traffic_type == "REJECT"
    error_message = "flow-log traffic type should follow flow_log_traffic_type"
  }
}
