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

**Billed while it exists:** the instance is charged
[by the second](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-instance-lifecycle.html), with a
minimum of a minute, and [its root volume](https://aws.amazon.com/ebs/pricing/) as well. Nothing else in it is.

The smallest useful call to this module: one `t4g.nano` with Amazon Linux 2023, in a private subnet with no
way in or out. The VPC and the security group are there to put it in. The environment comes from the Terraform
workspace (`terraform.workspace`), not a variable. Run it with `just e2e minimal`, which applies the stack then
always destroys it.

The image is the one [the public parameter](https://docs.aws.amazon.com/linux/al2023/ug/ec2.html) names today. A
newer image replaces the instance at the next apply: put an image id in `ami` to stay on one.

The plan warns that the instance has no instance profile, so there is no Session Manager, which the
[complete example](../complete) has, and that the VPC has no flow log, which a test VPC can do without.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
