output "ids" {
  description = "Map of instance name to id."
  value       = module.ec2_instance.ids
}

output "private_ips" {
  description = "Map of instance name to its private IPv4 address."
  value       = module.ec2_instance.private_ips
}
