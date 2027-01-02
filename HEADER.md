<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform AWS EC2 Instance

EC2 instances keyed by name, each with its role and its data volumes: reached with Session Manager and through no open port, with no public address and no SSH key unless you ask.

[![CI](https://github.com/libre-devops/terraform-aws-ec2-instance/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-aws-ec2-instance/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-aws-ec2-instance?sort=semver&label=release)](https://github.com/libre-devops/terraform-aws-ec2-instance/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-aws-ec2-instance)](./LICENSE)

---

## Overview

The key of the `instances` map is the instance's name, which becomes its `Name` tag. An instance needs an
image, a type, a subnet and a security group. The module makes its role and its instance profile, and
[Session Manager](#getting-onto-an-instance) opens a shell on it. Each instance is built with these defaults:

| Setting | Default | Why |
|---------|---------|-----|
| `role.create` | true | A role of the instance's own, which [holds only what it is given](#role). Set it to false to bring an instance profile in `iam_instance_profile`. |
| `role.session_manager` | true | The five actions that Session Manager needs. Set it to false where the [whole account](#getting-onto-an-instance) has that already. |
| `metadata_options.http_tokens` | `required` | [IMDSv2](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/configuring-instance-metadata-service.html) only. A plain GET, which is what a server side request forgery sends, gets nothing. |
| `metadata_options.http_put_response_hop_limit` | 1 | A container on the instance cannot get the instance's credentials. [2 lets it](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/instancedata-data-retrieval.html). |
| `metadata_options.instance_metadata_tags` | `disabled` | [The instance's tags](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/work-with-tags-in-IMDS.html) are not readable from the instance. |
| `root_block_device`, `volumes` | encrypted, `gp3` | With the AWS managed key [`aws/ebs`](https://docs.aws.amazon.com/ebs/latest/userguide/how-ebs-encryption-works.html) unless `kms_key_id` gives another. The root volume is deleted with the instance. |
| `associate_public_ip_address` | false | Whatever the subnet says. Session Manager needs no public address. |
| `key_name` | none | Session Manager needs no key either. |
| `monitoring` | false | [Detailed monitoring](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/manage-detailed-monitoring.html) is charged. |
| `disable_api_termination`, `disable_api_stop` | false | The protections are there to turn on. |
| `ami`, `instance_type` | required | There is no default image and no default size. |
| `vpc_security_group_ids` | required | Without one AWS attaches the [default group of the VPC](https://docs.aws.amazon.com/vpc/latest/userguide/default-security-group.html), which its instances share. |

Each default can be changed for an instance. The module warns at plan when an instance answers IMDSv1, has a
volume that is not encrypted, a public address or an SSH key, or has no instance profile.

The outputs are maps. Those about an instance are keyed by its name (`ids`, `arns`, `private_ips`,
`role_arns`, `role_names`, `instance_profile_names`), and those about a data volume by
`"<instance>/<volume>"` (`volume_ids`, `volume_arns`). `session_commands` has the command that opens a shell
on each instance, and `connect_policy_json` the policy of whoever may use it. `instances` holds the full
resources.

### Upgrading from 6.0.1

An instance that has an `iam_instance_profile` needs one more line, and then plans as before:

```hcl
    (local.instance_name) = {
      iam_instance_profile = module.iam_role.instance_profile_names[local.role_name]
      role                 = { create = false }
      # The rest stays as it is.
    }
```

Without it the plan stops with an error that names the instance and the line. Two kinds of instance get no
error, and get a role for Session Manager unless they have `role = { create = false }`:

- one that had no instance profile;
- one that takes its instance profile from a `launch_template`, which the module's own then wins over.

To take up the module's role instead, take `iam_instance_profile` out and put the workload's policies in
[`role`](#role). An instance that exists is changed where it runs, and not replaced: an
[instance profile](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/attach-iam-role.html) can be attached
to a running or a stopped instance. It has to be running when one instance profile takes the place of another.

### Getting onto an instance

[Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html) opens a
shell with no inbound rule, no bastion and no SSH key. The output `session_commands` has the command:

```bash
aws ssm start-session --region eu-west-2 --target <instance id>
```

Your computer needs the
[Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html).
The instance [needs](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-prerequisites.html):

- **SSM Agent**, which [Amazon Linux 2023 and some other images have](https://docs.aws.amazon.com/systems-manager/latest/userguide/ami-preinstalled-agent.html).
- **Permission**, which its role has. The
  [five actions](https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-create-iam-instance-profile.html)
  do for Session Manager. The managed policy
  [`AmazonSSMManagedInstanceCore`](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AmazonSSMManagedInstanceCore.html)
  is for the rest of Systems Manager, such as State Manager, Patch Manager and Inventory, and also reads
  every parameter in the account's Parameter Store: give it in `role.policy_arns` when you use them.
- **A way out over HTTPS**. In a private subnet that is an
  [interface endpoint](https://github.com/libre-devops/terraform-aws-vpc-endpoint) for
  [`ssm` and one for `ssmmessages`](https://docs.aws.amazon.com/systems-manager/latest/userguide/setup-create-vpc.html),
  as in the [easy example](./examples/easy). SSM Agent older than 3.3.40.0 needs
  [`ec2messages`](https://docs.aws.amazon.com/systems-manager/latest/userguide/systems-manager-setting-up-messageAPIs.html)
  as well.
- **A security group** that lets HTTPS out to those endpoints. It needs no rule in, because SSM Agent opens
  every connection itself. [terraform-aws-security-group](https://github.com/libre-devops/terraform-aws-security-group)
  makes both groups in one call:

```hcl
  security_groups = {
    (local.group_name) = {
      vpc_id      = module.vpc.ids[local.vpc_name]
      description = "Instance"
      egress      = { endpoints = { security_group = local.endpoints_group, port = 443, description = "HTTPS to the VPC endpoints" } }
    }
    (local.endpoints_group) = {
      vpc_id      = module.vpc.ids[local.vpc_name]
      description = "VPC endpoints"
      ingress     = { instance = { security_group = local.group_name, port = 443, description = "HTTPS from the instance" } }
    }
  }
```

DNS and the metadata service need no rule:
[security groups do not filter them](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html).

An agent that finds no way out when the instance starts [tries again after five minutes](https://github.com/aws/amazon-ssm-agent/blob/mainline/agent/hibernation/hibernation.go).
`depends_on` with the security groups and the endpoints on the module call saves that wait.

**Who may open a session.** `connect_policy_json` is an IAM policy for the people who work on these
instances, and `connect_policy_json_by_instance` has one for each. It allows a shell on the instances of
this module and on no other, and lets nobody into
[somebody else's session](https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-restrict-access-examples.html).
It allows [no other session document](https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-specify-session-document.html),
so no port forwarding and no SSH:
[terraform-aws-ssm-session](https://github.com/libre-devops/terraform-aws-ssm-session) has those. The list of
instances in the console takes
[more permissions](https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-restrict-access-quickstart.html).

```hcl
module "operators" {
  source  = "libre-devops/iam-role/aws"
  version = "~> 6.0"

  roles = {
    "role-ldo-prd-operator" = {
      trust           = { aws_principals = [local.sign_in_role_arn] }
      inline_policies = { connect = { json = module.ec2_instance.connect_policy_json } }
    }
  }
}
```

Where the account encrypts sessions with a KMS key of its own, the instance's role
[needs `kms:Decrypt`](https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-create-iam-instance-profile.html)
with that key and the person `kms:GenerateDataKey`. Where it keeps session logs, the role needs to write to
the bucket or log group. Both go in `role.policy_statements`.

**For the whole account.**
[Default Host Management Configuration](https://docs.aws.amazon.com/systems-manager/latest/userguide/fleet-manager-default-host-management-configuration.html)
lets Systems Manager manage every instance of an account and Region that takes IMDSv2, with no instance
profile. `ssm.default_host_management` in
[terraform-aws-account-baseline](https://github.com/libre-devops/terraform-aws-account-baseline) turns it on.
The agent tries the instance's own role first, so in such an account set
`role = { session_manager = false }`: the role is then for the workload alone, and the account's
configuration does the rest. It can take up to 30 minutes to reach an instance.

### Role

The role trusts `ec2.amazonaws.com` and has the policy for Session Manager. What the workload calls goes in
`role`. Some modules have the policy ready as an output, and `role.policies` takes it:

```hcl
      role = {
        policies = {
          read-uploads  = module.s3.read_policy_json_by_bucket[local.bucket_name]
          read-settings = module.ssm_parameter.read_policy_json_by_parameter[local.parameter_name]
        }
        policy_statements = {
          ReadOrders = { actions = ["dynamodb:GetItem", "dynamodb:Query"], resources = [local.orders_table_arn] }
        }
        policy_arns = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"]
      }
```

The role and its instance profile are named after the instance. IAM has
[one set of names for the whole account](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html),
whatever the Region, and takes 64 characters without spaces there. So an instance of the same name in a
second Region needs a `role.name`, and so does one with a longer name. Whoever runs the apply needs
permission to make roles, and to
[pass them to EC2](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_use_switch-role-ec2.html).

With an instance profile of your own, the output `session_manager_policy_json` is the policy for Session
Manager and `assume_role_policy_json` the trust policy.

`role = { create = false }` on an instance that has the module's role deletes the role, and the instance goes
on naming an instance profile that is no longer there. Give it another in `iam_instance_profile`, or
[detach the old one](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/attach-iam-role.html).

### Data volumes

`volumes` makes `aws_ebs_volume` and `aws_volume_attachment` resources, so a volume can grow, move to another
type or outlive its instance without the instance being replaced. A new image makes a new instance, and the
data volumes move over to it. After a volume grows,
[extend its file system](https://docs.aws.amazon.com/ebs/latest/userguide/recognize-expanded-volume-linux.html).

They are made in the instance's Availability Zone, so an instance with `volumes` also needs its
`availability_zone`: the one of its subnet.

The instance is stopped before a volume is detached, so that
[nothing it is still writing](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-detaching-volume.html) is
lost, and it is not started again. With `stop_instance_before_detaching = false` it keeps running, and you
unmount the volume first. `disable_api_stop = true` blocks that stop: turn it off in an apply of its own
before a volume goes or the instance is replaced.

`ebs_block_devices` makes volumes together with the instance. The provider then
[takes every other volume for drift](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/instance#ebs-ephemeral-and-root-block-devices),
so the module refuses both on one instance.

On Nitro types a volume shows up [as `/dev/nvme1n1` or the like](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/device_naming.html),
in no fixed order, so mount by the file system's UUID. Amazon Linux also links the name you gave to it. The
[size, IOPS and throughput](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-volume-types.html) that each
type takes are checked at plan.

### What replaces or stops an instance

| Change | What happens |
|--------|--------------|
| `ami`, `subnet_id`, `key_name`, `associate_public_ip_address` | A new instance. A parameter that always gives the newest image does this whenever AWS publishes one. |
| `instance_type` | Stopped and started again. A new instance when the processor architecture changes. |
| `user_data` | Stopped and started again, and [the new script does not run](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/user-data.html), because user data runs on the first boot. `user_data_replace_on_change = true` makes a new instance. |

A public address given at launch [changes at every stop](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/using-instance-addressing.html).
For an Elastic IP set `associate_public_ip_address = true` as well: with false the provider replaces the
instance that has one.

User data is clear text in the state and anything on the instance can read it. Keep secrets in
[Secrets Manager](https://github.com/libre-devops/terraform-aws-secrets-manager-secret) and let the role read them.

### Tags

The module's tags and the instance's go on the instance, its root volume and its data volumes. The role and the
instance profile take the module's tags and those in `role.tags`. The provider
tags the root volume just after it is made, and only its own `default_tags` go with the request itself. Where
an organisation policy refuses untagged volumes, put the tags it asks for there.

### Spot Instances

`instance_market_options = {}` asks for a [Spot Instance](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/using-spot-instances.html),
which AWS can take back. The account needs the service-linked role
[`AWSServiceRoleForEC2Spot`](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/service-linked-roles-spot-instance-requests.html)
first. Only a `persistent` one can be stopped, so the volumes of any other need
`stop_instance_before_detaching = false`.

### Cost

An instance is billed [for each second it runs](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-instance-lifecycle.html),
with a minimum of a minute, and its volumes for as long as they exist,
[stopped or not](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/how-ec2-instance-stop-start-works.html).
Public IPv4 addresses are charged as well.

## Azure equivalent

| Azure | AWS | Notes |
|-------|-----|-------|
| Virtual machine | EC2 instance | [terraform-azurerm-windows-vm](https://github.com/libre-devops/terraform-azurerm-windows-vm) is the one for Windows. |
| VM size | Instance type | `instance_type`. |
| Marketplace image reference (publisher, offer, SKU) | Amazon Machine Image id | `ami`, from [terraform-aws-ami-calculator](https://github.com/libre-devops/terraform-aws-ami-calculator), the twin of the OS SKU calculators. |
| Managed disk (OS and data) | EBS volume (root and data) | `root_block_device` and `volumes`. |
| Azure Disk Encryption, encryption at host | EBS encryption with a KMS key | On by default. A key of your own comes from [terraform-aws-kms-key](https://github.com/libre-devops/terraform-aws-kms-key). |
| Custom data, VM extension (custom script) | User data | `user_data`, on the first boot only. |
| System-assigned managed identity | The role and instance profile that the module makes | `role`, on by default. |
| User-assigned managed identity | An instance profile that you bring | `iam_instance_profile`, from [terraform-aws-iam-role](https://github.com/libre-devops/terraform-aws-iam-role). |
| Azure Bastion, Microsoft Entra ID SSH login | Session Manager | `session_commands`. No bastion to deploy. |
| Virtual Machine Administrator Login role | IAM policy for Session Manager | `connect_policy_json`. |
| Private endpoint | Interface VPC endpoint | [terraform-aws-vpc-endpoint](https://github.com/libre-devops/terraform-aws-vpc-endpoint). |
| Network interface and NSG | Network interface and security groups | `vpc_security_group_ids`, from [terraform-aws-security-group](https://github.com/libre-devops/terraform-aws-security-group). |
| Azure Instance Metadata Service | Instance Metadata Service (IMDSv2) | `metadata_options`. |
| Spot virtual machine | Spot Instance | `instance_market_options`. |
| Availability zone, availability set | Availability Zone, placement group | The subnet decides the zone. A placement group is taken by reference. |
| Azure Update Manager | Systems Manager Patch Manager | Not in this module. |
| Virtual machine scale set | Auto Scaling group | Not in this module. |
| Boot diagnostics | [Console output and screenshot](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/troubleshoot-unreachable-instance.html) | Always there, nothing to turn on. |

Libre DevOps Azure module: [terraform-azurerm-linux-vm](https://github.com/libre-devops/terraform-azurerm-linux-vm).

## Usage

```hcl
module "ec2_instance" {
  source  = "libre-devops/ec2-instance/aws"
  version = "~> 6.1"

  tags = module.tags.tags

  instances = {
    (local.instance_name) = {
      ami                    = module.ami.ids["AmazonLinux2023"]
      instance_type          = "t4g.small"
      subnet_id              = module.vpc.subnet_ids["${local.vpc_name}/private-a"]
      vpc_security_group_ids = [module.security_group.ids[local.group_name]]
    }
  }
}
```

`terraform output session_commands` then has the command that opens a shell on it, and
`role = { policies = { ... } }` gives it what the workload needs.

The image's id comes from [terraform-aws-ami-calculator](https://github.com/libre-devops/terraform-aws-ami-calculator),
which finds the newest image of an operating system by its short name. A newer image replaces the instance
at the next apply. To stay on one image, pin it there with `name`.

## Examples

- [`examples/easy`](./examples/easy) - one instance in a private subnet with no way to the internet, and the
  two VPC endpoints through which Session Manager reaches it.
- [`examples/minimal`](./examples/minimal) - the smallest call for an instance that brings its own instance
  profile.
- [`examples/complete`](./examples/complete) - a data volume that user data formats and mounts, a role that
  reads a parameter, a way to the package repositories, and a role for a person who may open a session.

All three are billed while they exist. Each README has what an hour costs.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `imdsv2_required` | `aws_instance` | Set `http_tokens` to `required`, so that the metadata service answers IMDSv2 requests only. |
| `root_volume_encrypted` | `aws_instance` | Set `encrypted` to true in `root_block_device`. |
| `no_public_address` | `aws_instance` | Set `associate_public_ip_address` to false. |
| `volume_encrypted` | `aws_ebs_volume` | Set `encrypted` to true. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-aws` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy
recipes mirror the action; `just e2e` applies an example then always destroys it, defaulting to
`easy`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
