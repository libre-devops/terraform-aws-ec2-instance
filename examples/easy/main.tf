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

  instance_name = "ec2-${var.short}-${var.loc}-${terraform.workspace}-easy"
  vpc_name      = "vpc-${var.short}-${var.loc}-${terraform.workspace}-ec2-easy"

  # AWS refuses a name that begins sg-, so these begin secgrp-.
  group_name      = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-ec2-easy"
  endpoints_group = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-ec2-easy-endpoints"
}

module "tags" {
  source  = "libre-devops/tags/aws"
  version = "~> 6.0"

  environment = "prd"
  cost_centre = "1888/67"
  owner       = "platform@example.com"

  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo

  additional_tags = {
    Application = "terraform-aws-ec2-instance"
    ManagedBy   = "Terraform"
  }
}

# The newest Amazon Linux 2023 image, for the processor of the instance type.
module "ami" {
  source  = "libre-devops/ami-calculator/aws"
  version = "~> 6.0"

  images = {
    "AmazonLinux2023" = { instance_type = "t4g.nano" }
  }
}

# --- The network: one private subnet with no way to the internet ----------------------------------------

module "vpc" {
  source  = "libre-devops/vpc/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  vpcs = {
    (local.vpc_name) = {
      cidr_block = var.cidr_block

      subnets = {
        "private-a" = { cidr_block = cidrsubnet(var.cidr_block, 8, 0), availability_zone = data.aws_availability_zones.available.names[0] }
      }
    }
  }
}

# Nothing comes in to the instance. It reaches the VPC endpoints over HTTPS and nothing else.
module "security_group" {
  source  = "libre-devops/security-group/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  security_groups = {
    (local.group_name) = {
      vpc_id      = module.vpc.ids[local.vpc_name]
      description = "Instance"

      egress = {
        endpoints = { security_group = local.endpoints_group, port = 443, description = "HTTPS to the VPC endpoints" }
      }
    }

    (local.endpoints_group) = {
      vpc_id      = module.vpc.ids[local.vpc_name]
      description = "VPC endpoints"

      ingress = {
        instance = { security_group = local.group_name, port = 443, description = "HTTPS from the instance" }
      }
    }
  }
}

# What Session Manager needs where there is no way to the internet: its API, and the channel that a
# session runs through.
module "vpc_endpoint" {
  source  = "libre-devops/vpc-endpoint/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  vpc_endpoints = {
    for service in ["ssm", "ssmmessages"] : "vpce-${var.short}-${var.loc}-${terraform.workspace}-ec2-easy-${service}" => {
      vpc_id             = module.vpc.ids[local.vpc_name]
      service            = service
      subnet_ids         = [module.vpc.subnet_ids["${local.vpc_name}/private-a"]]
      security_group_ids = [module.security_group.ids[local.endpoints_group]]
    }
  }
}

# --- The instance -------------------------------------------------------------------------------------

# Easy call: an image, a type, a subnet and a security group. The module makes the instance's role and
# its instance profile, and Session Manager reaches it through no open port. The environment comes from
# the Terraform workspace (terraform.workspace), not a variable.
module "ec2_instance" {
  source = "../../"

  region = local.region
  tags   = module.tags.tags

  instances = {
    (local.instance_name) = {
      ami                    = module.ami.ids["AmazonLinux2023"]
      instance_type          = "t4g.nano"
      subnet_id              = module.vpc.subnet_ids["${local.vpc_name}/private-a"]
      vpc_security_group_ids = [module.security_group.ids[local.group_name]]
    }
  }

  # With the way to the endpoints there first, the instance is ready for a session within a minute or two.
  depends_on = [module.security_group, module.vpc_endpoint]
}
