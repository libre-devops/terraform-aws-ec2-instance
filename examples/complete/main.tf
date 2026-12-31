data "aws_partition" "current" {}

# The newest Amazon Linux 2023 image, for the processor of the instance type. A newer image replaces
# the instance at the next apply: give the image a name here to stay on one.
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

  instance_name = "ec2-${var.short}-${var.loc}-${terraform.workspace}-001"
  role_name     = "role-${var.short}-${terraform.workspace}-ec2-complete"
  vpc_name      = "vpc-${var.short}-${var.loc}-${terraform.workspace}-001"

  # AWS refuses a name that begins sg-, so this one begins secgrp-.
  group_name = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-001"

  zone_a = data.aws_availability_zones.available.names[0]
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

# The public subnet is there for the NAT gateway, which is the private subnet's way out.
module "vpc" {
  source  = "libre-devops/vpc/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  vpcs = {
    (local.vpc_name) = {
      cidr_block = var.cidr_block

      subnets = {
        "public-a"  = { cidr_block = cidrsubnet(var.cidr_block, 8, 0), availability_zone = local.zone_a, route_table = "public" }
        "private-a" = { cidr_block = cidrsubnet(var.cidr_block, 8, 10), availability_zone = local.zone_a, route_table = "private" }
      }

      route_tables = {
        public  = { internet_gateway = true }
        private = { nat_gateway = "egress" }
      }

      nat_gateways = { egress = { subnet = "public-a" } }
    }
  }
}

# HTTPS out is all that Session Manager and the package repositories need. Nothing comes in.
module "security_group" {
  source  = "libre-devops/security-group/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  security_groups = {
    (local.group_name) = {
      vpc_id      = module.vpc.ids[local.vpc_name]
      description = "HTTPS out and nothing in"

      egress = {
        https = { cidr_ipv4 = "0.0.0.0/0", port = 443, description = "HTTPS to AWS and the package repositories" }
      }
    }
  }
}

module "iam_role" {
  source  = "libre-devops/iam-role/aws"
  version = "~> 6.0"

  tags = module.tags.tags

  roles = {
    (local.role_name) = {
      description         = "Lets Systems Manager manage ${local.instance_name}."
      trust               = { services = ["ec2.amazonaws.com"] }
      managed_policy_arns = ["arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"]
      instance_profile    = true
    }
  }
}

# Complete call: an instance that Session Manager can reach, with a data volume mounted on /data.
module "ec2_instance" {
  source = "../../"

  region = local.region
  tags   = module.tags.tags

  instances = {
    (local.instance_name) = {
      ami                    = module.ami.ids["AmazonLinux2023"]
      instance_type          = "t4g.nano"
      subnet_id              = module.vpc.subnet_ids["${local.vpc_name}/private-a"]
      availability_zone      = module.vpc.subnet_availability_zones["${local.vpc_name}/private-a"]
      vpc_security_group_ids = [module.security_group.ids[local.group_name]]
      iam_instance_profile   = module.iam_role.instance_profile_names[local.role_name]

      volumes = {
        data = { device_name = "/dev/sdf", size = 10 }
      }

      # The volume is attached once the instance runs, so the script waits for it. It makes a file
      # system only on an empty volume: a new instance finds the files of the one before.
      user_data = <<-EOT
        #!/bin/bash
        set -euo pipefail

        for _ in $(seq 60); do
          [ -e /dev/sdf ] && break
          sleep 5
        done

        blkid /dev/sdf || mkfs -t xfs /dev/sdf

        mkdir -p /data
        echo "UUID=$(blkid -s UUID -o value /dev/sdf) /data xfs defaults,nofail 0 2" >> /etc/fstab
        mount /data
      EOT

      tags = { Role = "app" }
    }
  }

  # The way out and the role's policy have to be there when the instance first starts.
  depends_on = [module.vpc, module.security_group, module.iam_role]
}
