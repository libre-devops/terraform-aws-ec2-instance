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
