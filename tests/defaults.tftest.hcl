# Plan-time tests for the module, on instances that bring their own instance profile.
# What the module makes for an instance is in made_for_an_instance.tftest.hcl. The aws provider is
# mocked, so no credentials and no cloud calls are needed:
#   terraform init -backend=false && terraform test

mock_provider "aws" {
  mock_resource "aws_instance" {
    defaults = {
      arn = "arn:aws:ec2:eu-west-2:111122223333:instance/i-0123456789abcdef0"
      id  = "i-0123456789abcdef0"
    }
    override_during = plan
  }

  mock_resource "aws_ebs_volume" {
    defaults = {
      arn = "arn:aws:ec2:eu-west-2:111122223333:volume/vol-0123456789abcdef0"
      id  = "vol-0123456789abcdef0"
    }
    override_during = plan
  }
}

# Makes its values up at apply, for the runs that need an instance that exists. It touches no cloud
# either.
mock_provider "aws" {
  alias = "applies"

  mock_resource "aws_instance" {
    defaults = {
      public_ip = ""
    }
  }
}

variables {
  instances = {
    "ec2-ldo-euw2-tst-001" = {
      ami                    = "ami-0123456789abcdef0"
      instance_type          = "t4g.nano"
      subnet_id              = "subnet-0123456789abcdef0"
      vpc_security_group_ids = ["sg-0123456789abcdef0"]
      iam_instance_profile   = "role-ldo-tst-web"
      role                   = { create = false }
    }
  }
}

# Required inputs only. A check that warned would fail the run, so this is also the test that there is no
# SSH key, which the mocked provider does not show.
run "secure_by_default" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].metadata_options[0].http_tokens == "required" && aws_instance.this["ec2-ldo-euw2-tst-001"].metadata_options[0].http_endpoint == "enabled" && aws_instance.this["ec2-ldo-euw2-tst-001"].metadata_options[0].http_put_response_hop_limit == 1 && aws_instance.this["ec2-ldo-euw2-tst-001"].metadata_options[0].instance_metadata_tags == "disabled" && aws_instance.this["ec2-ldo-euw2-tst-001"].metadata_options[0].http_protocol_ipv6 == "disabled"
    error_message = "The metadata service should take IMDSv2 only, one hop away, with no tags in it."
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].root_block_device[0].encrypted && aws_instance.this["ec2-ldo-euw2-tst-001"].root_block_device[0].volume_type == "gp3" && aws_instance.this["ec2-ldo-euw2-tst-001"].root_block_device[0].delete_on_termination
    error_message = "The root volume should be encrypted, gp3 and deleted with the instance."
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].associate_public_ip_address == false
    error_message = "The instance should have no public address."
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].monitoring == false && aws_instance.this["ec2-ldo-euw2-tst-001"].disable_api_stop == false && aws_instance.this["ec2-ldo-euw2-tst-001"].disable_api_termination == false && aws_instance.this["ec2-ldo-euw2-tst-001"].source_dest_check == true && aws_instance.this["ec2-ldo-euw2-tst-001"].instance_initiated_shutdown_behavior == "stop" && aws_instance.this["ec2-ldo-euw2-tst-001"].user_data_replace_on_change == false && aws_instance.this["ec2-ldo-euw2-tst-001"].force_destroy == false && aws_instance.this["ec2-ldo-euw2-tst-001"].hibernation == false && aws_instance.this["ec2-ldo-euw2-tst-001"].get_password_data == false
    error_message = "AWS's own defaults should be written out."
  }

  assert {
    condition     = length(aws_ebs_volume.this) == 0 && length(aws_volume_attachment.this) == 0
    error_message = "There should be no data volumes."
  }
}

run "tags" {
  command = plan

  variables {
    tags = { CostCentre = "1888/67" }
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        tags                   = { Role = "web" }
        root_block_device      = { tags = { Disk = "root" } }
        volumes = {
          data = { device_name = "/dev/sdf", size = 10, tags = { Backup = "daily" } }
          logs = { device_name = "/dev/sdg", size = 10, tags = { Name = "logs" } }
        }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].tags == tomap({ CostCentre = "1888/67", Name = "ec2-ldo-euw2-tst-001", Role = "web" })
    error_message = "The instance should have the module's tags, its Name and its own tags."
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].root_block_device[0].tags == tomap({ CostCentre = "1888/67", Disk = "root", Name = "ec2-ldo-euw2-tst-001", Role = "web" })
    error_message = "The root volume should have the instance's tags and its own."
  }

  assert {
    condition     = aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].tags == tomap({ Backup = "daily", CostCentre = "1888/67", Name = "ec2-ldo-euw2-tst-001-data", Role = "web" })
    error_message = "A data volume should be named after its instance and itself."
  }

  assert {
    condition     = aws_ebs_volume.this["ec2-ldo-euw2-tst-001/logs"].tags["Name"] == "logs"
    error_message = "A Name of its own should win."
  }
}

run "data_volumes" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes = {
          data = { device_name = "/dev/sdf", size = 20 }
          logs = { device_name = "/dev/sdg", size = 500, type = "st1" }
        }
      }
    }
  }

  assert {
    condition     = aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].encrypted && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].type == "gp3" && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].size == 20 && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].final_snapshot == false
    error_message = "A data volume should be encrypted and gp3."
  }

  assert {
    condition     = aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].availability_zone == "eu-west-2a" && aws_instance.this["ec2-ldo-euw2-tst-001"].availability_zone == "eu-west-2a"
    error_message = "The volume and the instance should be in the zone given."
  }

  assert {
    condition     = aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].device_name == "/dev/sdf" && aws_volume_attachment.this["ec2-ldo-euw2-tst-001/logs"].device_name == "/dev/sdg"
    error_message = "Each volume should be attached as its device."
  }

  assert {
    condition     = aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].stop_instance_before_detaching == true && aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].force_detach == false && aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].skip_destroy == false
    error_message = "The instance should be stopped before a volume is detached."
  }

  assert {
    condition     = aws_ebs_volume.this["ec2-ldo-euw2-tst-001/logs"].type == "st1" && length(aws_ebs_volume.this) == 2
    error_message = "Each volume should take its own settings."
  }
}

run "volumes_of_two_instances" {
  command = plan

  variables {
    region = "eu-west-1"
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 20 } }
      }
      "ec2-ldo-euw2-tst-002" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2b"
        volumes                = { data = { device_name = "/dev/sdf", size = 30 } }
      }
    }
  }

  assert {
    condition     = aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].size == 20 && aws_ebs_volume.this["ec2-ldo-euw2-tst-002/data"].size == 30 && aws_ebs_volume.this["ec2-ldo-euw2-tst-002/data"].availability_zone == "eu-west-2b"
    error_message = "Two instances may each have a volume of the same name and device, in their own zones."
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].region == "eu-west-1" && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].region == "eu-west-1" && aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].region == "eu-west-1"
    error_message = "Everything should be made in the region given."
  }
}

run "volume_settings" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes = {
          data = {
            device_name                    = "/dev/sdf"
            snapshot_id                    = "snap-0123456789abcdef0"
            volume_initialization_rate     = 200
            iops                           = 4000
            throughput                     = 500
            kms_key_id                     = "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"
            final_snapshot                 = true
            outpost_arn                    = "arn:aws:outposts:eu-west-2:111122223333:outpost/op-1234567890abcdef0"
            force_detach                   = true
            skip_destroy                   = true
            stop_instance_before_detaching = false
            timeouts                       = { create = "6m", update = "7m", delete = "8m" }
            attachment_timeouts            = { create = "9m", delete = "11m" }
          }
          shared = { device_name = "/dev/sdg", size = 100, type = "io2", iops = 1000, multi_attach_enabled = true }
        }
      }
    }
  }

  assert {
    condition     = aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].snapshot_id == "snap-0123456789abcdef0" && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].volume_initialization_rate == 200 && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].iops == 4000 && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].throughput == 500 && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].kms_key_id == "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab" && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].final_snapshot && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].outpost_arn == "arn:aws:outposts:eu-west-2:111122223333:outpost/op-1234567890abcdef0"
    error_message = "The volume's settings should pass through."
  }

  assert {
    condition     = aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].force_detach && aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].skip_destroy && !aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].stop_instance_before_detaching
    error_message = "The attachment's settings should pass through."
  }

  assert {
    condition     = aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].timeouts.create == "6m" && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].timeouts.update == "7m" && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].timeouts.delete == "8m" && aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].timeouts.create == "9m" && aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].timeouts.delete == "11m"
    error_message = "The timeouts of a volume and its attachment should pass through."
  }

  assert {
    condition     = aws_ebs_volume.this["ec2-ldo-euw2-tst-001/shared"].multi_attach_enabled && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/shared"].type == "io2" && aws_ebs_volume.this["ec2-ldo-euw2-tst-001/shared"].iops == 1000
    error_message = "Multi-attach should pass through."
  }
}

run "root_volume_settings" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        root_block_device      = { volume_size = 100, volume_type = "io2", iops = 5000, kms_key_id = "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab", delete_on_termination = false }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].root_block_device[0].volume_size == 100 && aws_instance.this["ec2-ldo-euw2-tst-001"].root_block_device[0].volume_type == "io2" && aws_instance.this["ec2-ldo-euw2-tst-001"].root_block_device[0].iops == 5000 && aws_instance.this["ec2-ldo-euw2-tst-001"].root_block_device[0].kms_key_id == "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab" && !aws_instance.this["ec2-ldo-euw2-tst-001"].root_block_device[0].delete_on_termination
    error_message = "The root volume's settings should pass through."
  }
}

run "root_volume_throughput" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        root_block_device      = { throughput = 250 }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].root_block_device[0].throughput == 250
    error_message = "throughput should pass through."
  }
}

run "ebs_and_ephemeral_block_devices" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        ebs_block_devices = [
          { device_name = "/dev/sdf", volume_size = 20, throughput = 250, iops = 3000 },
          { device_name = "/dev/sdg", snapshot_id = "snap-0123456789abcdef0", kms_key_id = "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab", volume_type = "gp2", delete_on_termination = false, tags = { Disk = "old" } },
        ]
        ephemeral_block_devices = [{ device_name = "/dev/sdb", virtual_name = "ephemeral0" }, { device_name = "/dev/sdc", no_device = true }]
      }
    }
  }

  assert {
    condition     = one([for d in aws_instance.this["ec2-ldo-euw2-tst-001"].ebs_block_device : d if d.device_name == "/dev/sdf"]).encrypted && one([for d in aws_instance.this["ec2-ldo-euw2-tst-001"].ebs_block_device : d if d.device_name == "/dev/sdf"]).volume_type == "gp3" && one([for d in aws_instance.this["ec2-ldo-euw2-tst-001"].ebs_block_device : d if d.device_name == "/dev/sdf"]).delete_on_termination && one([for d in aws_instance.this["ec2-ldo-euw2-tst-001"].ebs_block_device : d if d.device_name == "/dev/sdf"]).throughput == 250
    error_message = "A volume made with the instance should be encrypted, gp3 and deleted with it."
  }

  assert {
    condition     = one([for d in aws_instance.this["ec2-ldo-euw2-tst-001"].ebs_block_device : d if d.device_name == "/dev/sdg"]).kms_key_id == "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab" && one([for d in aws_instance.this["ec2-ldo-euw2-tst-001"].ebs_block_device : d if d.device_name == "/dev/sdg"]).volume_type == "gp2" && !one([for d in aws_instance.this["ec2-ldo-euw2-tst-001"].ebs_block_device : d if d.device_name == "/dev/sdg"]).delete_on_termination && one([for d in aws_instance.this["ec2-ldo-euw2-tst-001"].ebs_block_device : d if d.device_name == "/dev/sdg"]).tags == tomap({ Disk = "old", Name = "ec2-ldo-euw2-tst-001" })
    error_message = "Its settings should pass through."
  }

  assert {
    condition     = one([for d in aws_instance.this["ec2-ldo-euw2-tst-001"].ephemeral_block_device : d if d.device_name == "/dev/sdb"]).virtual_name == "ephemeral0" && one([for d in aws_instance.this["ec2-ldo-euw2-tst-001"].ephemeral_block_device : d if d.device_name == "/dev/sdc"]).no_device
    error_message = "Instance store volumes should pass through."
  }
}

run "network_settings" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                          = "ami-0123456789abcdef0"
        instance_type                = "t4g.nano"
        subnet_id                    = "subnet-0123456789abcdef0"
        vpc_security_group_ids       = ["sg-0123456789abcdef0"]
        iam_instance_profile         = "role-ldo-tst-web"
        role                         = { create = false }
        source_dest_check            = false
        private_ip                   = "10.0.0.10"
        secondary_private_ips        = ["10.0.0.11"]
        ipv6_address_count           = 1
        enable_primary_ipv6          = true
        private_dns_name_options     = { hostname_type = "resource-name", enable_resource_name_dns_a_record = true, enable_resource_name_dns_aaaa_record = true }
        secondary_network_interfaces = [{ network_card_index = 1, secondary_subnet_id = "ss-0123456789abcdef0", device_index = 1, interface_type = "secondary", private_ip_address_count = 1, delete_on_termination = true }]
      }
    }
  }

  assert {
    condition     = !aws_instance.this["ec2-ldo-euw2-tst-001"].source_dest_check && aws_instance.this["ec2-ldo-euw2-tst-001"].private_ip == "10.0.0.10" && aws_instance.this["ec2-ldo-euw2-tst-001"].secondary_private_ips == toset(["10.0.0.11"]) && aws_instance.this["ec2-ldo-euw2-tst-001"].ipv6_address_count == 1 && aws_instance.this["ec2-ldo-euw2-tst-001"].enable_primary_ipv6
    error_message = "The addresses should pass through."
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].private_dns_name_options[0].hostname_type == "resource-name" && aws_instance.this["ec2-ldo-euw2-tst-001"].private_dns_name_options[0].enable_resource_name_dns_a_record && aws_instance.this["ec2-ldo-euw2-tst-001"].private_dns_name_options[0].enable_resource_name_dns_aaaa_record
    error_message = "The private DNS settings should pass through."
  }

  assert {
    condition     = one(aws_instance.this["ec2-ldo-euw2-tst-001"].secondary_network_interface).secondary_subnet_id == "ss-0123456789abcdef0" && one(aws_instance.this["ec2-ldo-euw2-tst-001"].secondary_network_interface).network_card_index == 1
    error_message = "A secondary network interface should pass through."
  }
}

run "ipv6_addresses" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        ipv6_addresses         = ["2001:db8::10"]
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].ipv6_addresses == tolist(["2001:db8::10"])
    error_message = "ipv6_addresses should pass through."
  }
}

run "network_interface_made_elsewhere" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                       = "ami-0123456789abcdef0"
        instance_type             = "t4g.nano"
        iam_instance_profile      = "role-ldo-tst-web"
        role                      = { create = false }
        primary_network_interface = { network_interface_id = "eni-0123456789abcdef0" }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].primary_network_interface[0].network_interface_id == "eni-0123456789abcdef0"
    error_message = "The instance should use the network interface given, with none of the arguments the provider refuses beside it."
  }
}

run "metadata_settings" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        metadata_options       = { http_put_response_hop_limit = 2, http_protocol_ipv6 = "enabled", instance_metadata_tags = "enabled" }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].metadata_options[0].http_put_response_hop_limit == 2 && aws_instance.this["ec2-ldo-euw2-tst-001"].metadata_options[0].http_protocol_ipv6 == "enabled" && aws_instance.this["ec2-ldo-euw2-tst-001"].metadata_options[0].instance_metadata_tags == "enabled" && aws_instance.this["ec2-ldo-euw2-tst-001"].metadata_options[0].http_tokens == "required"
    error_message = "The metadata settings should pass through, and IMDSv2 should stay required."
  }
}

run "metadata_service_off" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        metadata_options       = { http_endpoint = "disabled", http_tokens = "optional" }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].metadata_options[0].http_endpoint == "disabled"
    error_message = "The metadata service should be off, and http_tokens should not matter then."
  }
}

run "user_data" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                         = "ami-0123456789abcdef0"
        instance_type               = "t4g.nano"
        subnet_id                   = "subnet-0123456789abcdef0"
        vpc_security_group_ids      = ["sg-0123456789abcdef0"]
        iam_instance_profile        = "role-ldo-tst-web"
        role                        = { create = false }
        user_data                   = "#!/bin/bash"
        user_data_replace_on_change = true
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].user_data == "#!/bin/bash" && aws_instance.this["ec2-ldo-euw2-tst-001"].user_data_replace_on_change
    error_message = "User data should pass through."
  }
}

run "user_data_base64" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        user_data_base64       = "IyEvYmluL2Jhc2g="
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].user_data_base64 == "IyEvYmluL2Jhc2g="
    error_message = "Encoded user data should pass through."
  }
}

run "instance_settings" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                                  = "ami-0123456789abcdef0"
        instance_type                        = "t4g.nano"
        subnet_id                            = "subnet-0123456789abcdef0"
        vpc_security_group_ids               = ["sg-0123456789abcdef0"]
        iam_instance_profile                 = "role-ldo-tst-web"
        role                                 = { create = false }
        disable_api_stop                     = true
        disable_api_termination              = true
        force_destroy                        = true
        hibernation                          = true
        instance_initiated_shutdown_behavior = "terminate"
        ebs_optimized                        = true
        monitoring                           = true
        get_password_data                    = true
        cpu_options                          = { core_count = 2, threads_per_core = 1, amd_sev_snp = "enabled", nested_virtualization = "disabled" }
        credit_specification                 = { cpu_credits = "standard" }
        enclave_options                      = { enabled = true }
        maintenance_options                  = { auto_recovery = "disabled" }
        timeouts                             = { create = "5m", read = "6m", update = "7m", delete = "8m" }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].disable_api_stop && aws_instance.this["ec2-ldo-euw2-tst-001"].disable_api_termination && aws_instance.this["ec2-ldo-euw2-tst-001"].force_destroy && aws_instance.this["ec2-ldo-euw2-tst-001"].hibernation && aws_instance.this["ec2-ldo-euw2-tst-001"].instance_initiated_shutdown_behavior == "terminate" && aws_instance.this["ec2-ldo-euw2-tst-001"].ebs_optimized && aws_instance.this["ec2-ldo-euw2-tst-001"].monitoring && aws_instance.this["ec2-ldo-euw2-tst-001"].get_password_data
    error_message = "The instance's settings should pass through."
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].cpu_options[0].core_count == 2 && aws_instance.this["ec2-ldo-euw2-tst-001"].cpu_options[0].threads_per_core == 1 && aws_instance.this["ec2-ldo-euw2-tst-001"].cpu_options[0].amd_sev_snp == "enabled" && aws_instance.this["ec2-ldo-euw2-tst-001"].cpu_options[0].nested_virtualization == "disabled"
    error_message = "The CPU options should pass through."
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].credit_specification[0].cpu_credits == "standard" && aws_instance.this["ec2-ldo-euw2-tst-001"].enclave_options[0].enabled && aws_instance.this["ec2-ldo-euw2-tst-001"].maintenance_options[0].auto_recovery == "disabled"
    error_message = "Credits, enclaves and recovery should pass through."
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].timeouts.create == "5m" && aws_instance.this["ec2-ldo-euw2-tst-001"].timeouts.read == "6m" && aws_instance.this["ec2-ldo-euw2-tst-001"].timeouts.update == "7m" && aws_instance.this["ec2-ldo-euw2-tst-001"].timeouts.delete == "8m"
    error_message = "The timeouts should pass through."
  }
}

run "placement" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                        = "ami-0123456789abcdef0"
        instance_type              = "t4g.nano"
        subnet_id                  = "subnet-0123456789abcdef0"
        vpc_security_group_ids     = ["sg-0123456789abcdef0"]
        iam_instance_profile       = "role-ldo-tst-web"
        role                       = { create = false }
        availability_zone          = "eu-west-2a"
        tenancy                    = "host"
        host_id                    = "h-0123456789abcdef0"
        placement_group            = "pg-ldo-tst"
        placement_partition_number = 2
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].availability_zone == "eu-west-2a" && aws_instance.this["ec2-ldo-euw2-tst-001"].tenancy == "host" && aws_instance.this["ec2-ldo-euw2-tst-001"].host_id == "h-0123456789abcdef0" && aws_instance.this["ec2-ldo-euw2-tst-001"].placement_group == "pg-ldo-tst" && aws_instance.this["ec2-ldo-euw2-tst-001"].placement_partition_number == 2
    error_message = "The placement should pass through."
  }
}

run "placement_group_by_id" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        placement_group_id     = "pg-0123456789abcdef0"
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].placement_group_id == "pg-0123456789abcdef0"
    error_message = "placement_group_id should pass through."
  }
}

run "host_resource_group" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                     = "ami-0123456789abcdef0"
        instance_type           = "t4g.nano"
        subnet_id               = "subnet-0123456789abcdef0"
        vpc_security_group_ids  = ["sg-0123456789abcdef0"]
        iam_instance_profile    = "role-ldo-tst-web"
        role                    = { create = false }
        tenancy                 = "host"
        host_resource_group_arn = "arn:aws:resource-groups:eu-west-2:111122223333:group/hosts"
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].host_resource_group_arn == "arn:aws:resource-groups:eu-west-2:111122223333:group/hosts"
    error_message = "host_resource_group_arn should pass through."
  }
}

run "capacity_reservation" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                                = "ami-0123456789abcdef0"
        instance_type                      = "t4g.nano"
        subnet_id                          = "subnet-0123456789abcdef0"
        vpc_security_group_ids             = ["sg-0123456789abcdef0"]
        iam_instance_profile               = "role-ldo-tst-web"
        role                               = { create = false }
        capacity_reservation_specification = { capacity_reservation_target = { capacity_reservation_id = "cr-0123456789abcdef0" } }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].capacity_reservation_specification[0].capacity_reservation_target[0].capacity_reservation_id == "cr-0123456789abcdef0"
    error_message = "The capacity reservation should pass through."
  }
}

run "capacity_reservation_preference" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                                = "ami-0123456789abcdef0"
        instance_type                      = "t4g.nano"
        subnet_id                          = "subnet-0123456789abcdef0"
        vpc_security_group_ids             = ["sg-0123456789abcdef0"]
        iam_instance_profile               = "role-ldo-tst-web"
        role                               = { create = false }
        capacity_reservation_specification = { capacity_reservation_preference = "none" }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].capacity_reservation_specification[0].capacity_reservation_preference == "none"
    error_message = "The preference should pass through."
  }
}

run "launch_template" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        launch_template        = { id = "lt-0123456789abcdef0", version = "3" }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].launch_template[0].id == "lt-0123456789abcdef0" && aws_instance.this["ec2-ldo-euw2-tst-001"].launch_template[0].version == "3"
    error_message = "The launch template should pass through."
  }
}

run "spot_instance" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                     = "ami-0123456789abcdef0"
        instance_type           = "t4g.nano"
        subnet_id               = "subnet-0123456789abcdef0"
        vpc_security_group_ids  = ["sg-0123456789abcdef0"]
        iam_instance_profile    = "role-ldo-tst-web"
        role                    = { create = false }
        availability_zone       = "eu-west-2a"
        instance_market_options = { spot_options = { max_price = "0.01" } }
        volumes                 = { data = { device_name = "/dev/sdf", size = 10, stop_instance_before_detaching = false } }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].instance_market_options[0].market_type == "spot" && aws_instance.this["ec2-ldo-euw2-tst-001"].instance_market_options[0].spot_options[0].max_price == "0.01"
    error_message = "A Spot Instance should be asked for, with its price."
  }
}

run "persistent_spot_instance" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                                  = "ami-0123456789abcdef0"
        instance_type                        = "t4g.nano"
        subnet_id                            = "subnet-0123456789abcdef0"
        vpc_security_group_ids               = ["sg-0123456789abcdef0"]
        iam_instance_profile                 = "role-ldo-tst-web"
        role                                 = { create = false }
        instance_market_options              = { spot_options = { spot_instance_type = "persistent", instance_interruption_behavior = "stop", valid_until = "2030-01-01T00:00:00Z" } }
        instance_initiated_shutdown_behavior = "terminate"
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].instance_market_options[0].spot_options[0].spot_instance_type == "persistent" && aws_instance.this["ec2-ldo-euw2-tst-001"].instance_market_options[0].spot_options[0].instance_interruption_behavior == "stop" && aws_instance.this["ec2-ldo-euw2-tst-001"].instance_market_options[0].spot_options[0].valid_until == "2030-01-01T00:00:00Z" && aws_instance.this["ec2-ldo-euw2-tst-001"].instance_initiated_shutdown_behavior == "terminate"
    error_message = "The Spot settings should pass through, and a shutdown behaviour that was asked for with them."
  }
}

# An apply against the mock, because most of the outputs are known only then.
run "outputs" {
  command = apply

  providers = { aws = aws.applies }

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        private_ip             = "10.0.0.10"
        volumes                = { data = { device_name = "/dev/sdf", size = 10 } }
      }
    }
  }

  assert {
    condition     = output.ids["ec2-ldo-euw2-tst-001"] == aws_instance.this["ec2-ldo-euw2-tst-001"].id && output.arns["ec2-ldo-euw2-tst-001"] == aws_instance.this["ec2-ldo-euw2-tst-001"].arn && output.availability_zones["ec2-ldo-euw2-tst-001"] == "eu-west-2a" && output.primary_network_interface_ids["ec2-ldo-euw2-tst-001"] == aws_instance.this["ec2-ldo-euw2-tst-001"].primary_network_interface_id && output.private_dns_names["ec2-ldo-euw2-tst-001"] == aws_instance.this["ec2-ldo-euw2-tst-001"].private_dns && output.private_ips["ec2-ldo-euw2-tst-001"] == "10.0.0.10"
    error_message = "The outputs about instances should be keyed by name."
  }

  assert {
    condition     = output.public_ips["ec2-ldo-euw2-tst-001"] == null
    error_message = "An instance with no public address should give null."
  }

  assert {
    condition     = output.volume_ids["ec2-ldo-euw2-tst-001/data"] == aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].id && output.volume_arns["ec2-ldo-euw2-tst-001/data"] == aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].arn && aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].volume_id == aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].id && aws_volume_attachment.this["ec2-ldo-euw2-tst-001/data"].instance_id == aws_instance.this["ec2-ldo-euw2-tst-001"].id
    error_message = "The outputs about volumes should be keyed by instance and volume, and the volume attached to its instance."
  }

  assert {
    condition     = output.instances["ec2-ldo-euw2-tst-001"].instance_type == "t4g.nano"
    error_message = "The instances output should hold the instance."
  }
}

# A new image makes a new instance. Its data volume has to know its zone meanwhile: with an unknown
# one the provider would replace the volume too.
run "a_replaced_instance_keeps_its_data_volume" {
  command = plan

  providers = { aws = aws.applies }

  plan_options {
    replace = [aws_instance.this["ec2-ldo-euw2-tst-001"]]
  }

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0fedcba9876543210"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        private_ip             = "10.0.0.10"
        volumes                = { data = { device_name = "/dev/sdf", size = 10 } }
      }
    }
  }

  assert {
    condition     = aws_ebs_volume.this["ec2-ldo-euw2-tst-001/data"].availability_zone == "eu-west-2a" && output.volume_ids["ec2-ldo-euw2-tst-001/data"] == run.outputs.volume_ids["ec2-ldo-euw2-tst-001/data"]
    error_message = "The data volume should stay in its zone and be the same volume when its instance is replaced."
  }
}

run "warns_without_instances" {
  command = plan

  variables {
    instances = {}
  }

  expect_failures = [check.has_instances]
}

run "warns_when_imdsv1_is_allowed" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        metadata_options       = { http_tokens = "optional" }
      }
    }
  }

  expect_failures = [check.instances_use_imdsv2]
}

run "warns_when_the_root_volume_is_not_encrypted" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        root_block_device      = { encrypted = false }
      }
    }
  }

  expect_failures = [check.volumes_are_encrypted]
}

run "warns_when_a_data_volume_is_not_encrypted" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 10, encrypted = false } }
      }
    }
  }

  expect_failures = [check.volumes_are_encrypted]
}

run "warns_when_a_block_device_is_not_encrypted" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        ebs_block_devices      = [{ device_name = "/dev/sdf", volume_size = 10, encrypted = false }]
      }
    }
  }

  expect_failures = [check.volumes_are_encrypted]
}

run "warns_about_a_public_address" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                         = "ami-0123456789abcdef0"
        instance_type               = "t4g.nano"
        subnet_id                   = "subnet-0123456789abcdef0"
        vpc_security_group_ids      = ["sg-0123456789abcdef0"]
        iam_instance_profile        = "role-ldo-tst-web"
        role                        = { create = false }
        associate_public_ip_address = true
      }
    }
  }

  expect_failures = [check.no_public_addresses]

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].associate_public_ip_address
    error_message = "A public address that was asked for should be given."
  }
}

run "warns_about_an_ssh_key" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        key_name               = "kp-ldo-tst"
      }
    }
  }

  expect_failures = [check.no_ssh_keys]

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].key_name == "kp-ldo-tst"
    error_message = "A key pair that was asked for should be given."
  }
}

run "warns_without_an_instance_profile" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { create = false }
      }
    }
  }

  expect_failures = [check.instances_have_profiles]
}

run "refuses_a_name_with_a_slash" {
  command = plan

  variables {
    instances = {
      "ec2/web" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_empty_name" {
  command = plan

  variables {
    instances = {
      "" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_long_name" {
  command = plan

  variables {
    instances = {
      "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_ami_that_is_not_an_id" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "resolve:ssm:/aws/service/ami"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_instance_type_without_a_size" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_subnet_that_is_not_an_id" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "private-a"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_security_group_that_is_not_an_id" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["web"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_no_subnet" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_no_security_group" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                  = "ami-0123456789abcdef0"
        instance_type        = "t4g.nano"
        subnet_id            = "subnet-0123456789abcdef0"
        iam_instance_profile = "role-ldo-tst-web"
        role                 = { create = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_subnet_beside_a_network_interface" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                       = "ami-0123456789abcdef0"
        instance_type             = "t4g.nano"
        subnet_id                 = "subnet-0123456789abcdef0"
        iam_instance_profile      = "role-ldo-tst-web"
        role                      = { create = false }
        primary_network_interface = { network_interface_id = "eni-0123456789abcdef0" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_security_groups_beside_a_network_interface" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                       = "ami-0123456789abcdef0"
        instance_type             = "t4g.nano"
        vpc_security_group_ids    = ["sg-0123456789abcdef0"]
        iam_instance_profile      = "role-ldo-tst-web"
        role                      = { create = false }
        primary_network_interface = { network_interface_id = "eni-0123456789abcdef0" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_instance_profile_arn" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "arn:aws:iam::111122223333:instance-profile/role-ldo-tst-web"
        role                   = { create = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_unknown_http_endpoint" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        metadata_options       = { http_endpoint = "on" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_unknown_http_tokens" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        metadata_options       = { http_tokens = "always" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_unknown_instance_metadata_tags" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        metadata_options       = { instance_metadata_tags = "on" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_hop_limit_of_0" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        metadata_options       = { http_put_response_hop_limit = 0 }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_hop_limit_over_64" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        metadata_options       = { http_put_response_hop_limit = 65 }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_user_data_twice" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        user_data              = "#!/bin/bash"
        user_data_base64       = "IyEvYmluL2Jhc2g="
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_unknown_tenancy" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        tenancy                = "shared"
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_unknown_shutdown_behavior" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                                  = "ami-0123456789abcdef0"
        instance_type                        = "t4g.nano"
        subnet_id                            = "subnet-0123456789abcdef0"
        vpc_security_group_ids               = ["sg-0123456789abcdef0"]
        iam_instance_profile                 = "role-ldo-tst-web"
        role                                 = { create = false }
        instance_initiated_shutdown_behavior = "hibernate"
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_placement_group_by_name_and_id" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        placement_group        = "pg-ldo-tst"
        placement_group_id     = "pg-0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_launch_template_by_id_and_name" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        launch_template        = { id = "lt-0123456789abcdef0", name = "lt-ldo-tst" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_hibernation_without_encryption" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        hibernation            = true
        root_block_device      = { encrypted = false }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_root_volume_that_cannot_boot" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        root_block_device      = { volume_type = "st1", volume_size = 125 }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_unknown_volume_type" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 10, type = "ssd" } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_size_too_small_for_its_type" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 100, type = "st1" } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_size_too_large_for_its_type" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        root_block_device      = { volume_type = "gp2", volume_size = 16385 }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_iops_on_gp2" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        root_block_device      = { volume_type = "gp2", iops = 3000 }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_io2_without_iops" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 10, type = "io2" } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_too_few_iops" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 10, iops = 2999 } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_throughput_on_io2" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 10, type = "io2", iops = 1000, throughput = 500 } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_too_much_throughput" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        root_block_device      = { throughput = 2001 }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_kms_key_alias" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        root_block_device      = { kms_key_id = "alias/ldo" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_kms_key_without_encryption" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        root_block_device      = { encrypted = false, kms_key_id = "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_volume_name_with_a_slash" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { "data/one" = { device_name = "/dev/sdf", size = 10 } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_long_volume_name" {
  command = plan

  variables {
    instances = {
      "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 10 } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_volume_without_a_device_name" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "", size = 10 } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_the_root_device_name" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/xvda", size = 10 } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_two_volumes_on_one_device" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes = {
          data = { device_name = "/dev/sdf", size = 10 }
          logs = { device_name = "/dev/sdf", size = 10 }
        }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_volumes_beside_ebs_block_devices" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 10 } }
        ebs_block_devices      = [{ device_name = "/dev/sdg", volume_size = 10 }]
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_volumes_without_a_zone" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        volumes                = { data = { device_name = "/dev/sdf", size = 10 } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_zone_id" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "euw2-az1"
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_volume_without_a_size" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf" } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_initialization_rate_without_a_snapshot" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 10, volume_initialization_rate = 200 } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_multi_attach_on_gp3" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false }
        availability_zone      = "eu-west-2a"
        volumes                = { data = { device_name = "/dev/sdf", size = 10, multi_attach_enabled = true } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_termination_protection_on_a_spot_instance" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                     = "ami-0123456789abcdef0"
        instance_type           = "t4g.nano"
        subnet_id               = "subnet-0123456789abcdef0"
        vpc_security_group_ids  = ["sg-0123456789abcdef0"]
        iam_instance_profile    = "role-ldo-tst-web"
        role                    = { create = false }
        disable_api_termination = true
        instance_market_options = {}
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_persistent_spot_request_that_terminates" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                     = "ami-0123456789abcdef0"
        instance_type           = "t4g.nano"
        subnet_id               = "subnet-0123456789abcdef0"
        vpc_security_group_ids  = ["sg-0123456789abcdef0"]
        iam_instance_profile    = "role-ldo-tst-web"
        role                    = { create = false }
        instance_market_options = { spot_options = { spot_instance_type = "persistent" } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_end_to_a_one_time_spot_request" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                     = "ami-0123456789abcdef0"
        instance_type           = "t4g.nano"
        subnet_id               = "subnet-0123456789abcdef0"
        vpc_security_group_ids  = ["sg-0123456789abcdef0"]
        iam_instance_profile    = "role-ldo-tst-web"
        role                    = { create = false }
        instance_market_options = { spot_options = { valid_until = "2030-01-01T00:00:00Z" } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_stop_of_a_one_time_spot_instance" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                     = "ami-0123456789abcdef0"
        instance_type           = "t4g.nano"
        subnet_id               = "subnet-0123456789abcdef0"
        vpc_security_group_ids  = ["sg-0123456789abcdef0"]
        iam_instance_profile    = "role-ldo-tst-web"
        role                    = { create = false }
        availability_zone       = "eu-west-2a"
        instance_market_options = {}
        volumes                 = { data = { device_name = "/dev/sdf", size = 10 } }
      }
    }
  }

  expect_failures = [var.instances]
}
