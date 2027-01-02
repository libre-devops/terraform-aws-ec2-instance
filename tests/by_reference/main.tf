# A caller of the module whose references are not known until apply: a subnet, a security group, an
# instance profile, a network interface, a managed policy, a queue and a key are made in the
# same run. The provider is declared here so that the mocked one is passed down.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.53.0, < 7.0.0"
    }
  }
}

resource "aws_vpc" "this" {
  cidr_block = "10.0.0.0/16"
}

resource "aws_subnet" "this" {
  vpc_id     = aws_vpc.this.id
  cidr_block = "10.0.1.0/24"
}

resource "aws_security_group" "this" {
  name        = "ldo-euw2-tst-shared"
  description = "Brought by the caller"
  vpc_id      = aws_vpc.this.id
}

resource "aws_network_interface" "this" {
  subnet_id       = aws_subnet.this.id
  security_groups = [aws_security_group.this.id]
}

resource "aws_iam_role" "this" {
  name               = "role-ldo-tst-shared"
  assume_role_policy = module.ec2_instance.assume_role_policy_json
}

resource "aws_iam_role_policy" "this" {
  name   = "session-manager"
  role   = aws_iam_role.this.name
  policy = module.ec2_instance.session_manager_policy_json
}

# A name that AWS makes up, so that it is not known at plan either.
resource "aws_iam_instance_profile" "this" {
  name_prefix = "profile-ldo-tst-"
  role        = aws_iam_role.this.name
}

resource "aws_iam_policy" "this" {
  name   = "policy-ldo-tst-shared"
  policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Action = "ec2:DescribeTags", Resource = "*" }] })
}

resource "aws_sqs_queue" "this" {
  name                    = "sqs-ldo-euw2-tst-work"
  sqs_managed_sse_enabled = true
}

resource "aws_kms_key" "this" {
  description         = "The key of the volumes."
  enable_key_rotation = true
}

# Who may open a session, made from the module's own outputs. Whether there is a policy has to be known
# at plan: libre-devops/iam-role/aws asks the same.
resource "aws_iam_role" "caller" {
  name               = "role-ldo-tst-caller"
  assume_role_policy = module.ec2_instance.assume_role_policy_json
}

resource "aws_iam_role_policy" "caller" {
  for_each = { for name, json in module.ec2_instance.connect_policy_json_by_instance : name => json if json != null }

  name   = each.key
  role   = aws_iam_role.caller.name
  policy = each.value
}

module "ec2_instance" {
  source = "../../"

  instances = {
    # Brings everything.
    brings = {
      ami                    = "ami-0123456789abcdef0"
      instance_type          = "t4g.nano"
      subnet_id              = aws_subnet.this.id
      vpc_security_group_ids = [aws_security_group.this.id]
      iam_instance_profile   = aws_iam_instance_profile.this.name
      role                   = { create = false }
    }

    # Brings a network interface, which has its security groups.
    interface = {
      ami                       = "ami-0123456789abcdef0"
      instance_type             = "t4g.nano"
      primary_network_interface = { network_interface_id = aws_network_interface.this.id }
    }

    # Brings nothing, and refers to everything.
    makes = {
      ami                    = "ami-0123456789abcdef0"
      instance_type          = "t4g.nano"
      subnet_id              = aws_subnet.this.id
      vpc_security_group_ids = [aws_security_group.this.id]
      root_block_device      = { kms_key_id = aws_kms_key.this.arn }

      role = {
        policy_arns = [aws_iam_policy.this.arn]
        policies = {
          read-queue = jsonencode({
            Version   = "2012-10-17"
            Statement = [{ Sid = "ReadQueue", Effect = "Allow", Action = "sqs:ReceiveMessage", Resource = aws_sqs_queue.this.arn }]
          })
        }
        policy_statements = {
          SendBack = { actions = ["sqs:SendMessage"], resources = [aws_sqs_queue.this.arn] }
        }
      }
    }
  }
}

output "caller_policy_names" {
  description = "The names of the policies that the caller's role was given."
  value       = keys(aws_iam_role_policy.caller)
}

output "instances" {
  description = "The module's instances output."
  value       = module.ec2_instance.instances
}

output "role_names" {
  description = "The module's role_names output."
  value       = module.ec2_instance.role_names
}
