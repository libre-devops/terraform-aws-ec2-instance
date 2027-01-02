output "availability_zones" {
  description = "Map of instance name to the Availability Zone it runs in."
  value       = module.ec2_instance.availability_zones
}

output "ids" {
  description = "Map of instance name to id."
  value       = module.ec2_instance.ids
}

output "operator_role_name" {
  description = "Name of the role that may open a shell on the instance and do nothing else."
  value       = module.operator_role.names[local.operator_role]
}

output "parameter_name" {
  description = "Name of the parameter that the instance's role may read."
  value       = local.settings_name
}

output "private_ips" {
  description = "Map of instance name to its private IPv4 address."
  value       = module.ec2_instance.private_ips
}

output "role_names" {
  description = "Map of instance name to the name of its role."
  value       = module.ec2_instance.role_names
}

output "security_group_id" {
  description = "Id of the instance's security group."
  value       = module.security_group.ids[local.group_name]
}

output "session_commands" {
  description = "Map of instance name to the command that opens a shell on it."
  value       = module.ec2_instance.session_commands
}

output "volume_ids" {
  description = "Map of \"<instance>/<volume>\" to the id of the data volume."
  value       = module.ec2_instance.volume_ids
}
