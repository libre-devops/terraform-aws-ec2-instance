<!--
  Header for the easy example README. Edit this file, then run `just docs`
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

# Easy example

An instance that Session Manager opens a shell on, in a private subnet with no way to the internet. The call
of the module has an image, a type, a subnet and a security group: the module makes the role and the instance
profile. The environment comes from the Terraform workspace (`terraform.workspace`), not a variable. Run
it with `just e2e easy`, which applies the stack then always destroys it.

The rest of the stack is the network to put it in. With no way to the internet, Session Manager needs
[two VPC endpoints](https://docs.aws.amazon.com/systems-manager/latest/userguide/setup-create-vpc.html): `ssm`
for its API, and `ssmmessages` for the channel that a session runs through. The instance's security group lets
nothing in, and lets HTTPS out to the endpoints and to nothing else.

A minute or two after the apply, with the
[Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)
on your computer, run the command that this prints:

```bash
terraform output session_commands
```

**What it costs**, while it exists, in London (`eu-west-2`) in January 2027:

| Item | US dollars an hour |
|------|--------------------|
| [One `t4g.nano`](https://aws.amazon.com/ec2/pricing/on-demand/) | 0.0047 |
| [Two interface endpoints](https://aws.amazon.com/privatelink/pricing/) in one Availability Zone, at 0.011 each | 0.0220 |
| [A `gp3` root volume](https://aws.amazon.com/ebs/pricing/), at 0.0928 a GiB each month, for 8 GiB | 0.0010 |
| **Together** | **0.0277** |

The endpoints also charge 0.01 for each GB that goes through them.

The image is the one [the public parameter](https://docs.aws.amazon.com/linux/al2023/ug/ec2.html) names today. A
newer image replaces the instance at the next apply: give `images` in the `ami` module a name to stay
on one.

The plan warns that each endpoint is in one Availability Zone and that the VPC has no flow log, which a test
can do without.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.71.0, < 7.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.71.0, < 7.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_ami"></a> [ami](#module\_ami) | libre-devops/ami-calculator/aws | ~> 6.0 |
| <a name="module_ec2_instance"></a> [ec2\_instance](#module\_ec2\_instance) | ../../ | n/a |
| <a name="module_security_group"></a> [security\_group](#module\_security\_group) | libre-devops/security-group/aws | ~> 6.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/aws | ~> 6.0 |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | libre-devops/vpc/aws | ~> 6.0 |
| <a name="module_vpc_endpoint"></a> [vpc\_endpoint](#module\_vpc\_endpoint) | libre-devops/vpc-endpoint/aws | ~> 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |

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
| <a name="output_ids"></a> [ids](#output\_ids) | Map of instance name to id. |
| <a name="output_role_names"></a> [role\_names](#output\_role\_names) | Map of instance name to the name of its role. |
| <a name="output_security_group_id"></a> [security\_group\_id](#output\_security\_group\_id) | Id of the instance's security group. |
| <a name="output_session_commands"></a> [session\_commands](#output\_session\_commands) | Map of instance name to the command that opens a shell on it. |
<!-- END_TF_DOCS -->
