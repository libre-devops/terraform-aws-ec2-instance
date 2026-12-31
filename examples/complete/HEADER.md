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
