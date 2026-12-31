output "availability_zones" {
  description = "Map of instance name to the Availability Zone it runs in."
  value       = module.ec2_instance.availability_zones
}

output "ids" {
  description = "Map of instance name to id, which is what aws ssm start-session takes."
  value       = module.ec2_instance.ids
}

output "private_ips" {
  description = "Map of instance name to its private IPv4 address."
  value       = module.ec2_instance.private_ips
}

output "volume_ids" {
  description = "Map of \"<instance>/<volume>\" to the id of the data volume."
  value       = module.ec2_instance.volume_ids
}
