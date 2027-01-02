output "ids" {
  description = "Map of instance name to id."
  value       = module.ec2_instance.ids
}

output "instance_profile_names" {
  description = "Map of instance name to the name of the instance profile that it brought."
  value       = module.ec2_instance.instance_profile_names
}

output "private_ips" {
  description = "Map of instance name to its private IPv4 address."
  value       = module.ec2_instance.private_ips
}
