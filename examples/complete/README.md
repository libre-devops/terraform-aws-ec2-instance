<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

**Billed while it exists:** the instance is charged
[by the second](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-instance-lifecycle.html), with a
minimum of a minute, and [its two volumes](https://aws.amazon.com/ebs/pricing/) as well. The
NAT gateway is charged for [each hour it exists and each gigabyte it processes](https://docs.aws.amazon.com/vpc/latest/userguide/nat-gateway-pricing.html),
and its public address by the hour.

An instance that Session Manager can reach, though nothing can come in to it. The environment comes from the
Terraform workspace (`terraform.workspace`), not a variable. Run it with `just e2e complete`, which applies the
stack then always destroys it.

| Part | What it is for |
|------|----------------|
| Private subnet and NAT gateway | A way out with no way in. |
| Security group | HTTPS out, for Systems Manager and the package repositories. |
| Role and instance profile | `AmazonSSMManagedInstanceCore`, which lets Systems Manager manage the instance. |
| Data volume | 10 GiB, attached as `/dev/sdf`. The user data formats it when it is empty and mounts it on `/data`. |

A few minutes after the apply, with the
[Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)
on your computer:

```bash
aws ssm start-session --target "$(terraform output -json ids | jq -r '.[]')"
```

The image is the one [the public parameter](https://docs.aws.amazon.com/linux/al2023/ug/ec2.html) names today. A
newer image replaces the instance at the next apply, and the data volume moves over to the new one: put an
image id in `ami` to stay on one.

The plan warns that the VPC has no flow log, which a test VPC can do without.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
data "aws_partition" "current" {}

# The current Amazon Linux 2023 image for arm64, whose id AWS publishes as a public parameter. A newer
# image replaces the instance at the next apply: put an image id in ami to stay on one.
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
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
      ami                    = data.aws_ssm_parameter.al2023.insecure_value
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.53.0, < 7.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.53.0, < 7.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_ec2_instance"></a> [ec2\_instance](#module\_ec2\_instance) | ../../ | n/a |
| <a name="module_iam_role"></a> [iam\_role](#module\_iam\_role) | libre-devops/iam-role/aws | ~> 6.0 |
| <a name="module_security_group"></a> [security\_group](#module\_security\_group) | libre-devops/security-group/aws | ~> 6.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/aws | ~> 6.0 |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | libre-devops/vpc/aws | ~> 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |
| [aws_ssm_parameter.al2023](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ssm_parameter) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cidr_block"></a> [cidr\_block](#input\_cidr\_block) | IPv4 range of the VPC. | `string` | `"10.0.0.0/16"` | no |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_availability_zones"></a> [availability\_zones](#output\_availability\_zones) | Map of instance name to the Availability Zone it runs in. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of instance name to id, which is what aws ssm start-session takes. |
| <a name="output_private_ips"></a> [private\_ips](#output\_private\_ips) | Map of instance name to its private IPv4 address. |
| <a name="output_volume_ids"></a> [volume\_ids](#output\_volume\_ids) | Map of "<instance>/<volume>" to the id of the data volume. |
<!-- END_TF_DOCS -->
