output "arns" {
  description = "Map of instance name to ARN."
  value       = { for name, i in aws_instance.this : name => i.arn }
}

output "assume_role_policy_json" {
  description = "Trust policy, as JSON, of an instance's role: ec2.amazonaws.com may assume it. It is the same for every instance. For a role of your own."
  value       = local.assume_role_policy
}

output "availability_zones" {
  description = "Map of instance name to the Availability Zone it runs in."
  value       = { for name, i in aws_instance.this : name => i.availability_zone }
}

output "connect_policy_json" {
  description = "IAM policy, as JSON, that lets its holder open a Session Manager shell on every instance of this module, and on no other. Null without instances. It names the account."
  value       = length(var.instances) == 0 ? null : local.connect_policies["/"]
}

output "connect_policy_json_by_instance" {
  description = "Map of instance name to an IAM policy, as JSON, that lets its holder open a Session Manager shell on that instance only."
  value       = { for name in keys(var.instances) : name => local.connect_policies[name] }
}

output "ids" {
  description = "Map of instance name to id. This is what aws ssm start-session, a target group and an alarm take."
  value       = { for name, i in aws_instance.this : name => i.id }
}

output "instance_profile_names" {
  description = "Map of instance name to the name of its instance profile, made here or brought. Null for an instance without one."
  value       = local.instance_profiles
}

# Without network_interface, which is deprecated and would warn at every plan.
output "instances" {
  description = "Map of instance name to the full aws_instance resource, without the deprecated network_interface."
  value       = { for name, i in aws_instance.this : name => { for argument, value in i : argument => value if argument != "network_interface" } }
}

output "primary_network_interface_ids" {
  description = "Map of instance name to the id of its primary network interface."
  value       = { for name, i in aws_instance.this : name => i.primary_network_interface_id }
}

output "private_dns_names" {
  description = "Map of instance name to its private DNS name, which resolves inside the VPC."
  value       = { for name, i in aws_instance.this : name => i.private_dns }
}

output "private_ips" {
  description = "Map of instance name to its primary private IPv4 address."
  value       = { for name, i in aws_instance.this : name => i.private_ip }
}

output "public_ips" {
  description = "Map of instance name to its public IPv4 address, null for an instance without one."
  value       = { for name, i in aws_instance.this : name => i.public_ip == "" ? null : i.public_ip }
}

output "role_arns" {
  description = "Map of instance name to the ARN of the role that the module made for it. The policy of a bucket or a key takes this."
  value       = { for name, role in aws_iam_role.this : name => role.arn }
}

output "role_names" {
  description = "Map of instance name to the name of the role that the module made for it."
  value       = { for name, role in aws_iam_role.this : name => role.name }
}

output "session_commands" {
  description = "Map of instance name to the command that opens a shell on it with Session Manager. It needs the AWS CLI and its Session Manager plugin."
  value       = { for name, i in aws_instance.this : name => "aws ssm start-session --region ${i.region} --target ${i.id}" }
}

output "session_manager_policy_json" {
  description = "IAM policy, as JSON, with what SSM Agent needs for Session Manager. A role that the module makes has it already. For a role of your own."
  value       = local.session_manager_policy
}

output "volume_arns" {
  description = "Map of \"<instance>/<volume>\" to the ARN of the data volume."
  value       = { for key, v in aws_ebs_volume.this : key => v.arn }
}

output "volume_ids" {
  description = "Map of \"<instance>/<volume>\" to the id of the data volume."
  value       = { for key, v in aws_ebs_volume.this : key => v.id }
}
