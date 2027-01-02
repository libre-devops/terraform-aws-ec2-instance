output "ids" {
  description = "Map of instance name to id."
  value       = module.ec2_instance.ids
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
