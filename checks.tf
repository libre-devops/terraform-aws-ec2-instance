# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They are the place to enforce module-wide consistency.

# The module does nothing without at least one instance.
check "has_instances" {
  assert {
    condition     = length(var.instances) > 0
    error_message = "No instances were supplied, so this module creates nothing."
  }
}

# IMDSv1 answers a plain GET, which is all that a server side request forgery can usually send.
check "instances_use_imdsv2" {
  assert {
    condition     = alltrue([for i in values(var.instances) : i.metadata_options.http_tokens == "required" || i.metadata_options.http_endpoint == "disabled"])
    error_message = "An instance has http_tokens = optional, so its metadata service answers requests without a token (IMDSv1), and the credentials of its role with them."
  }
}

# Encryption cannot be turned on for a volume that exists.
check "volumes_are_encrypted" {
  assert {
    condition = alltrue(flatten([
      for i in values(var.instances) : [i.root_block_device.encrypted, values(i.volumes)[*].encrypted, i.ebs_block_devices[*].encrypted]
    ]))
    error_message = "A volume has encrypted = false, so its data and its snapshots are not encrypted, unless the account has EBS encryption by default. It cannot be changed later without a new volume."
  }
}

# Session Manager needs no public address, and a NAT gateway or an endpoint gives a way out without one.
check "no_public_addresses" {
  assert {
    condition     = alltrue([for i in values(var.instances) : !i.associate_public_ip_address])
    error_message = "An instance has associate_public_ip_address = true, so the internet can reach it wherever its security groups and route table allow. Fine for an instance that is meant to be public."
  }
}

# A key pair never expires, and cannot be taken back from whoever copied the private key.
check "no_ssh_keys" {
  assert {
    condition     = alltrue([for i in values(var.instances) : i.key_name == null])
    error_message = "An instance has a key_name. A key pair does not expire, and whoever has a copy of the private key can use it: Session Manager and EC2 Instance Connect need none."
  }
}

# The profile's role is what lets Systems Manager manage the instance.
check "instances_have_profiles" {
  assert {
    condition     = alltrue([for i in values(var.instances) : i.role.create || i.iam_instance_profile != null])
    error_message = "An instance has role = { create = false } and no iam_instance_profile, so Systems Manager cannot manage it and there is no Session Manager, unless Default Host Management Configuration is on for the account."
  }
}
