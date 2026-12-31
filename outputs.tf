output "arns" {
  description = "Map of instance name to ARN."
  value       = { for name, i in aws_instance.this : name => i.arn }
}

output "availability_zones" {
  description = "Map of instance name to the Availability Zone it runs in."
  value       = { for name, i in aws_instance.this : name => i.availability_zone }
}

output "ids" {
  description = "Map of instance name to id. This is what aws ssm start-session, a target group and an alarm take."
  value       = { for name, i in aws_instance.this : name => i.id }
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

output "volume_arns" {
  description = "Map of \"<instance>/<volume>\" to the ARN of the data volume."
  value       = { for key, v in aws_ebs_volume.this : key => v.arn }
}

output "volume_ids" {
  description = "Map of \"<instance>/<volume>\" to the id of the data volume."
  value       = { for key, v in aws_ebs_volume.this : key => v.id }
}
