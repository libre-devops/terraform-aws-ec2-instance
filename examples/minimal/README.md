<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

The smallest call for an instance that brings its own instance profile: one `t4g.nano` with Amazon Linux 2023.
`role = { create = false }` says that the module makes no role. The environment comes from the Terraform
workspace (`terraform.workspace`), not a variable. Run it with `just e2e minimal`, which applies the stack
then always destroys it.

The role has the output `session_manager_policy_json`, which is what Session Manager needs. The VPC has no way
in or out and the security group has no rules, so nobody can open a session yet: the
[easy example](../easy) has the two VPC endpoints for that, and the rule that reaches them.

**What it costs**, while it exists, in London (`eu-west-2`) in January 2027:

| Item | US dollars an hour |
|------|--------------------|
| [One `t4g.nano`](https://aws.amazon.com/ec2/pricing/on-demand/) | 0.0047 |
| [A `gp3` root volume](https://aws.amazon.com/ebs/pricing/), at 0.0928 a GiB each month, for 8 GiB | 0.0010 |
| **Together** | **0.0057** |

The image is the one [the public parameter](https://docs.aws.amazon.com/linux/al2023/ug/ec2.html) names today. A
newer image replaces the instance at the next apply: give `images` in the `ami` module a name to stay
on one.

The plan warns that the VPC has no flow log, which a test VPC can do without.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
  version = "~> 6.0"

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
| <a name="module_ami"></a> [ami](#module\_ami) | libre-devops/ami-calculator/aws | ~> 6.0 |
| <a name="module_ec2_instance"></a> [ec2\_instance](#module\_ec2\_instance) | ../../ | n/a |
| <a name="module_iam_role"></a> [iam\_role](#module\_iam\_role) | libre-devops/iam-role/aws | ~> 6.0 |
| <a name="module_security_group"></a> [security\_group](#module\_security\_group) | libre-devops/security-group/aws | ~> 6.0 |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | libre-devops/vpc/aws | ~> 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cidr_block"></a> [cidr\_block](#input\_cidr\_block) | IPv4 range of the VPC. | `string` | `"10.0.0.0/16"` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of instance name to id. |
| <a name="output_instance_profile_names"></a> [instance\_profile\_names](#output\_instance\_profile\_names) | Map of instance name to the name of the instance profile that it brought. |
| <a name="output_private_ips"></a> [private\_ips](#output\_private\_ips) | Map of instance name to its private IPv4 address. |
<!-- END_TF_DOCS -->
