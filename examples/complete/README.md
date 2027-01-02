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

An instance with a data volume, a role that reads a setting, and a person who may open a session on it, in a
private subnet with no way to the internet. The environment comes from the Terraform workspace
(`terraform.workspace`), not a variable. Run it with `just e2e complete`, which applies the stack then always
destroys it.

| Part | What it is for |
|------|----------------|
| `role` | The module's policy for Session Manager, and the policy that `ssm_parameter` has ready for reading the parameter. |
| Security group | Nothing in. HTTPS out to the VPC endpoints, and to the addresses of S3, where the [package repositories](https://repost.aws/knowledge-center/ec2-al1-al2-update-yum-without-internet) of Amazon Linux 2023 are. |
| Data volume | 10 GiB, attached as `/dev/sdf`. The user data formats it when it is empty and mounts it on `/data`. |
| VPC endpoints | [`ssm` and `ssmmessages`](https://docs.aws.amazon.com/systems-manager/latest/userguide/setup-create-vpc.html) for Session Manager. The S3 endpoint lets through the package repositories and nothing else. |
| Operator role | `connect_policy_json` and nothing else: a shell on this instance. Whoever applied the stack may assume it. |

A minute or two after the apply, with the
[Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)
on your computer, run the command that this prints:

```bash
terraform output session_commands
```

In that shell the AWS CLI reads the parameter, with the instance's role:

```bash
aws ssm get-parameter --region eu-west-2 --name /ldo/default/ec2/motd --query Parameter.Value --output text
```

**What it costs**, while it exists, in London (`eu-west-2`) in January 2027:

| Item | US dollars an hour |
|------|--------------------|
| [One `t4g.nano`](https://aws.amazon.com/ec2/pricing/on-demand/) | 0.0047 |
| [Two interface endpoints](https://aws.amazon.com/privatelink/pricing/) in one Availability Zone, at 0.011 each | 0.0220 |
| [Two `gp3` volumes](https://aws.amazon.com/ebs/pricing/), at 0.0928 a GiB each month, for 18 GiB | 0.0023 |
| **Together** | **0.0290** |

The interface endpoints also charge 0.01 for each GB that goes through them. The S3 endpoint
[is free](https://docs.aws.amazon.com/vpc/latest/privatelink/gateway-endpoints.html), and so is a standard
parameter.

The image is the one [the public parameter](https://docs.aws.amazon.com/linux/al2023/ug/ec2.html) names today. A
newer image replaces the instance at the next apply, and the data volume moves over to the new one:
give `images` in the `ami` module a name to stay on one.

The plan warns that each endpoint is in one Availability Zone, which a test can do without.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
| <a name="module_operator_role"></a> [operator\_role](#module\_operator\_role) | libre-devops/iam-role/aws | ~> 6.0 |
| <a name="module_route_table"></a> [route\_table](#module\_route\_table) | libre-devops/route-table/aws | ~> 6.0 |
| <a name="module_s3_endpoint"></a> [s3\_endpoint](#module\_s3\_endpoint) | libre-devops/vpc-endpoint/aws | ~> 6.0 |
| <a name="module_security_group"></a> [security\_group](#module\_security\_group) | libre-devops/security-group/aws | ~> 6.0 |
| <a name="module_ssm_parameter"></a> [ssm\_parameter](#module\_ssm\_parameter) | libre-devops/ssm-parameter/aws | ~> 6.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/aws | ~> 6.0 |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | libre-devops/vpc/aws | ~> 6.2 |
| <a name="module_vpc_endpoint"></a> [vpc\_endpoint](#module\_vpc\_endpoint) | libre-devops/vpc-endpoint/aws | ~> 6.1 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_iam_session_context.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_session_context) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |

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
| <a name="output_ids"></a> [ids](#output\_ids) | Map of instance name to id. |
| <a name="output_operator_role_name"></a> [operator\_role\_name](#output\_operator\_role\_name) | Name of the role that may open a shell on the instance and do nothing else. |
| <a name="output_parameter_name"></a> [parameter\_name](#output\_parameter\_name) | Name of the parameter that the instance's role may read. |
| <a name="output_private_ips"></a> [private\_ips](#output\_private\_ips) | Map of instance name to its private IPv4 address. |
| <a name="output_role_names"></a> [role\_names](#output\_role\_names) | Map of instance name to the name of its role. |
| <a name="output_security_group_id"></a> [security\_group\_id](#output\_security\_group\_id) | Id of the instance's security group. |
| <a name="output_session_commands"></a> [session\_commands](#output\_session\_commands) | Map of instance name to the command that opens a shell on it. |
| <a name="output_volume_ids"></a> [volume\_ids](#output\_volume\_ids) | Map of "<instance>/<volume>" to the id of the data volume. |
<!-- END_TF_DOCS -->
