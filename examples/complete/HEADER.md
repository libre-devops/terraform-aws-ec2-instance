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

The plan warns that each endpoint is in one Availability Zone and that the VPC has no flow log, which a test
can do without.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
