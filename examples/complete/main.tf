data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

# The role or user Terraform is running as, without the session's name: who may assume the operator
# role below.
data "aws_iam_session_context" "current" {
  arn = data.aws_caller_identity.current.arn
}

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

  instance_name    = "ec2-${var.short}-${var.loc}-${terraform.workspace}-complete"
  role_name        = "role-${var.short}-${var.loc}-${terraform.workspace}-ec2-complete"
  operator_role    = "role-${var.short}-${var.loc}-${terraform.workspace}-ec2-operator"
  settings_name    = "/${var.short}/${terraform.workspace}/ec2/motd"
  vpc_name         = "vpc-${var.short}-${var.loc}-${terraform.workspace}-ec2-complete"
  route_table_name = "rt-${var.short}-${var.loc}-${terraform.workspace}-ec2-complete"

  # AWS refuses a name that begins sg-, so these begin secgrp-.
  group_name      = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-ec2-complete"
  endpoints_group = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-ec2-complete-endpoints"

  s3_endpoint_name = "vpce-${var.short}-${var.loc}-${terraform.workspace}-ec2-complete-s3"

  # The package repositories of Amazon Linux 2023 are a bucket in each Region. dnf does not sign its
  # requests, so the principal is everybody, who can read that bucket and no other.
  # https://repost.aws/knowledge-center/ec2-al1-al2-update-yum-without-internet
  repositories_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "ReadPackages"
      Effect    = "Allow"
      Principal = "*"
      Action    = ["s3:GetObject"]
      Resource  = ["arn:${data.aws_partition.current.partition}:s3:::al2023-repos-${local.region}-de612dc2/*"]
    }]
  })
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

# --- The network: one private subnet with no way to the internet ----------------------------------------

module "vpc" {
  source  = "libre-devops/vpc/aws"
  version = "~> 6.2"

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

# The route table of the subnet, which has no route but the one that the gateway endpoint writes.
module "route_table" {
  source  = "libre-devops/route-table/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  route_tables = {
    (local.route_table_name) = {
      vpc_id              = module.vpc.ids[local.vpc_name]
      subnet_associations = module.vpc.subnet_ids
    }
  }
}

# The way to the package repositories: a gateway endpoint for S3, which has no charge and writes its route into
# the route table of the subnet. It is a call of its own because the instance's security group needs its prefix
# list, and the interface endpoints below need the other security group.
module "s3_endpoint" {
  source  = "libre-devops/vpc-endpoint/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  vpc_endpoints = {
    (local.s3_endpoint_name) = {
      vpc_id            = module.vpc.ids[local.vpc_name]
      vpc_endpoint_type = "Gateway"
      service           = "s3"
      route_table_ids   = [module.route_table.ids[local.route_table_name]]
      policy            = local.repositories_policy
    }
  }
}

# Nothing comes in to the instance. It reaches the VPC endpoints and the addresses of S3, over HTTPS, and
# nothing else.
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
        packages  = { prefix_list_id = module.s3_endpoint.prefix_list_ids[local.s3_endpoint_name], port = 443, description = "HTTPS to the package repositories in S3" }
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

# What Session Manager needs: its API, and the channel that a session runs through.
module "vpc_endpoint" {
  source  = "libre-devops/vpc-endpoint/aws"
  version = "~> 6.1"

  region = local.region
  tags   = module.tags.tags

  presets = {
    session = {
      vpc_id             = module.vpc.ids[local.vpc_name]
      subnet_ids         = [module.vpc.subnet_ids["${local.vpc_name}/private-a"]]
      security_group_ids = [module.security_group.ids[local.endpoints_group]]
      services           = ["session-manager"]
    }
  }
}

# --- The instance -------------------------------------------------------------------------------------

# A setting that the instance reads.
module "ssm_parameter" {
  source  = "libre-devops/ssm-parameter/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  parameters = {
    (local.settings_name) = { type = "String", insecure_value = "Built with terraform-aws-ec2-instance" }
  }
}

# Complete call: an instance with a data volume mounted on /data, and a role that reads one parameter.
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

      # The policy for Session Manager is there already. A policy for the workload is one line.
      role = {
        name        = local.role_name
        description = "Role of ${local.instance_name}."
        policies    = { read-settings = module.ssm_parameter.read_policy_json }
      }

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

  # With the way to the endpoints there first, the instance is ready for a session within a minute or two.
  depends_on = [module.security_group, module.vpc_endpoint]
}

# --- Who may open a session -----------------------------------------------------------------------------

# A person who works on this instance: a role that holds the module's policy for sessions and nothing
# else. Whoever runs this apply may assume it. The self-test does, to show that the policy is enough and
# lets through nothing else.
module "operator_role" {
  source  = "libre-devops/iam-role/aws"
  version = "~> 6.0"

  tags = module.tags.tags

  roles = {
    (local.operator_role) = {
      description     = "Opens a shell on ${local.instance_name}, and nothing else."
      trust           = { aws_principals = [data.aws_iam_session_context.current.issuer_arn] }
      inline_policies = { connect = { json = module.ec2_instance.connect_policy_json } }
    }
  }
}
