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
