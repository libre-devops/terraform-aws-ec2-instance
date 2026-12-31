# The secure defaults of this module's EC2 instances. In an HCP Terraform or Terraform Enterprise policy set they check
# every aws_instance and aws_ebs_volume in a plan, whichever module or resource block it comes from.
policy {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.53.0, < 7.0.0"
    }
  }
}

resource_policy "aws_instance" "imdsv2_required" {
  enforcement_level = "advisory"

  enforce {
    # With the endpoint off there is nothing to ask. With no metadata_options the image or the account decides.
    condition     = core::anytrue([for options in attrs.metadata_options : options.http_tokens == "required" || options.http_endpoint == "disabled"])
    error_message = "Set http_tokens to required in metadata_options, so that the metadata service answers IMDSv2 requests only."
  }
}

resource_policy "aws_instance" "root_volume_encrypted" {
  enforcement_level = "advisory"

  enforce {
    condition     = core::anytrue([for volume in attrs.root_block_device : volume.encrypted == true])
    error_message = "Set encrypted to true in root_block_device, so that the root volume and its snapshots are encrypted. Ignore this where the account has EBS encryption by default."
  }
}

resource_policy "aws_instance" "no_public_address" {
  enforcement_level = "advisory"

  enforce {
    # Left out, the subnet decides.
    condition     = attrs.associate_public_ip_address == false
    error_message = "Set associate_public_ip_address to false, so that the instance has no public address. Ignore this for an instance that is meant to be public, or whose network interface is made elsewhere."
  }
}

resource_policy "aws_ebs_volume" "volume_encrypted" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.encrypted == true
    error_message = "Set encrypted to true, so that the volume and its snapshots are encrypted. Ignore this where the account has EBS encryption by default."
  }
}
