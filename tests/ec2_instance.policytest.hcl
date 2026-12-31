policytest {
  targets = ["ec2_instance.policy.hcl"]
}

# What the module builds when only the required inputs are given.
resource "aws_instance" "module_defaults" {
  attrs = {
    associate_public_ip_address = false
    metadata_options            = [{ http_endpoint = "enabled", http_tokens = "required" }]
    root_block_device           = [{ encrypted = true }]
  }
}

resource "aws_instance" "metadata_service_off" {
  attrs = {
    associate_public_ip_address = false
    metadata_options            = [{ http_endpoint = "disabled", http_tokens = null }]
    root_block_device           = [{ encrypted = true }]
  }
}

resource "aws_instance" "imdsv1_allowed" {
  expect_failure = true
  attrs = {
    associate_public_ip_address = false
    metadata_options            = [{ http_endpoint = "enabled", http_tokens = "optional" }]
    root_block_device           = [{ encrypted = true }]
  }
}

resource "aws_instance" "http_tokens_left_out" {
  expect_failure = true
  attrs = {
    associate_public_ip_address = false
    metadata_options            = [{ http_endpoint = "enabled", http_tokens = null }]
    root_block_device           = [{ encrypted = true }]
  }
}

resource "aws_instance" "no_metadata_options" {
  expect_failure = true
  attrs = {
    associate_public_ip_address = false
    metadata_options            = []
    root_block_device           = [{ encrypted = true }]
  }
}

resource "aws_instance" "root_volume_not_encrypted" {
  expect_failure = true
  attrs = {
    associate_public_ip_address = false
    metadata_options            = [{ http_endpoint = "enabled", http_tokens = "required" }]
    root_block_device           = [{ encrypted = false }]
  }
}

resource "aws_instance" "root_encryption_left_out" {
  expect_failure = true
  attrs = {
    associate_public_ip_address = false
    metadata_options            = [{ http_endpoint = "enabled", http_tokens = "required" }]
    root_block_device           = [{ encrypted = null }]
  }
}

resource "aws_instance" "no_root_block_device" {
  expect_failure = true
  attrs = {
    associate_public_ip_address = false
    metadata_options            = [{ http_endpoint = "enabled", http_tokens = "required" }]
    root_block_device           = []
  }
}

resource "aws_instance" "public_address" {
  expect_failure = true
  attrs = {
    associate_public_ip_address = true
    metadata_options            = [{ http_endpoint = "enabled", http_tokens = "required" }]
    root_block_device           = [{ encrypted = true }]
  }
}

# The subnet decides then, and it may give one.
resource "aws_instance" "public_address_left_out" {
  expect_failure = true
  attrs = {
    associate_public_ip_address = null
    metadata_options            = [{ http_endpoint = "enabled", http_tokens = "required" }]
    root_block_device           = [{ encrypted = true }]
  }
}

# What the module builds for a data volume.
resource "aws_ebs_volume" "module_defaults" {
  attrs = {
    encrypted = true
  }
}

resource "aws_ebs_volume" "not_encrypted" {
  expect_failure = true
  attrs = {
    encrypted = false
  }
}

resource "aws_ebs_volume" "encryption_left_out" {
  expect_failure = true
  attrs = {
    encrypted = null
  }
}
