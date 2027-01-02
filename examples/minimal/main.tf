# The newest Amazon Linux 2023 image, for the processor of the instance type.
module "ami" {
  source  = "libre-devops/ami-calculator/aws"
  version = "~> 6.0"

  images = {
    "AmazonLinux2023" = { instance_type = "t4g.nano" }
  }
}

# The zones of the region that every account has: Local Zones, which are opted in to, are left out.
data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  region = lookup(var.regions, var.loc, "eu-west-2")

  role_name = "role-${var.short}-${terraform.workspace}-ec2-minimal"
  vpc_name  = "vpc-${var.short}-${var.loc}-${terraform.workspace}-ec2-minimal"

  # AWS refuses a name that begins sg-, so this one begins secgrp-.
  group_name = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-ec2-minimal"
}

# One private subnet with no way in or out.
module "vpc" {
  source  = "libre-devops/vpc/aws"
  version = "~> 6.2"

  vpcs = {
    (local.vpc_name) = {
      cidr_block = var.cidr_block

      subnets = {
        "private-a" = { cidr_block = cidrsubnet(var.cidr_block, 8, 0), availability_zone = data.aws_availability_zones.available.names[0] }
      }
    }
  }
}

# A group with no rules lets nothing in and nothing out.
module "security_group" {
  source  = "libre-devops/security-group/aws"
  version = "~> 6.0"

  security_groups = {
    (local.group_name) = {
      vpc_id      = module.vpc.ids[local.vpc_name]
      description = "Nothing in and nothing out"
    }
  }
}

# The instance profile has the name of its role.
module "iam_role" {
  source  = "libre-devops/iam-role/aws"
  version = "~> 6.0"

  roles = {
    (local.role_name) = {
      description      = "Lets Session Manager reach the instance of the minimal example."
      trust            = { services = ["ec2.amazonaws.com"] }
      inline_policies  = { session-manager = { json = module.ec2_instance.session_manager_policy_json } }
      instance_profile = true
    }
  }
}

# Minimal call: an instance that brings its own instance profile. The environment comes from the
# Terraform workspace (terraform.workspace), not a variable.
module "ec2_instance" {
  source = "../../"

  instances = {
    "ec2-${var.short}-${var.loc}-${terraform.workspace}-minimal" = {
      ami                    = module.ami.ids["AmazonLinux2023"]
      instance_type          = "t4g.nano"
      subnet_id              = module.vpc.subnet_ids["${local.vpc_name}/private-a"]
      vpc_security_group_ids = [module.security_group.ids[local.group_name]]

      iam_instance_profile = module.iam_role.instance_profile_names[local.role_name]
      role                 = { create = false }
    }
  }
}
