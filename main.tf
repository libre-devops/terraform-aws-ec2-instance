# EC2 instances keyed by name, each with its data volumes, and with a role and an instance profile unless
# one is brought. An instance takes IMDSv2 only, has encrypted disks, no public address and no SSH key,
# and is reached with Session Manager. Each default can be changed for an instance.

locals {
  # Every data volume, keyed "<instance>/<volume>", with the names it was found by.
  volumes = merge([
    for instance_name, instance in var.instances : {
      for name, volume in instance.volumes : "${instance_name}/${name}" => merge(volume, {
        availability_zone = instance.availability_zone
        instance          = instance_name
        name              = name
      })
    }
  ]...)

  # An instance that brings a network interface made elsewhere takes its groups and addresses from it,
  # and the provider refuses those arguments beside it, defaults included.
  makes_interface = { for name, instance in var.instances : name => instance.primary_network_interface == null }

  # Whether a role is made follows from a switch that the caller writes, and never from whether the name
  # of an instance profile is null.
  roles = { for name, instance in var.instances : name => instance.role if instance.role.create }

  # The instance profile of each instance, made here or brought. Null where there is neither.
  instance_profiles = { for name, instance in var.instances : name => instance.role.create ? aws_iam_instance_profile.this[name].name : instance.iam_instance_profile }

  # The rest of the metadata settings can only be sent while the endpoint is on.
  metadata_on = { for name, instance in var.instances : name => instance.metadata_options.http_endpoint == "enabled" }

  # stop, unless the instance is a Spot Instance: a one-time one cannot be stopped.
  shutdown_behaviors = {
    for name, instance in var.instances : name => instance.instance_initiated_shutdown_behavior != null ? instance.instance_initiated_shutdown_behavior : (try(instance.instance_market_options.market_type, null) == "spot" ? null : "stop")
  }
}

resource "aws_instance" "this" {
  for_each = var.instances

  region = var.region

  ami           = each.value.ami
  instance_type = each.value.instance_type

  subnet_id                   = each.value.subnet_id
  vpc_security_group_ids      = local.makes_interface[each.key] ? each.value.vpc_security_group_ids : null
  associate_public_ip_address = local.makes_interface[each.key] ? each.value.associate_public_ip_address : null
  source_dest_check           = local.makes_interface[each.key] ? each.value.source_dest_check : null
  private_ip                  = each.value.private_ip
  secondary_private_ips       = each.value.secondary_private_ips
  ipv6_address_count          = each.value.ipv6_address_count
  ipv6_addresses              = each.value.ipv6_addresses
  enable_primary_ipv6         = each.value.enable_primary_ipv6

  iam_instance_profile = local.instance_profiles[each.key]
  key_name             = each.value.key_name
  get_password_data    = each.value.get_password_data

  user_data                   = each.value.user_data
  user_data_base64            = each.value.user_data_base64
  user_data_replace_on_change = each.value.user_data_replace_on_change

  availability_zone          = each.value.availability_zone
  tenancy                    = each.value.tenancy
  host_id                    = each.value.host_id
  host_resource_group_arn    = each.value.host_resource_group_arn
  placement_group            = each.value.placement_group
  placement_group_id         = each.value.placement_group_id
  placement_partition_number = each.value.placement_partition_number

  disable_api_stop                     = each.value.disable_api_stop
  disable_api_termination              = each.value.disable_api_termination
  force_destroy                        = each.value.force_destroy
  hibernation                          = each.value.hibernation
  instance_initiated_shutdown_behavior = local.shutdown_behaviors[each.key]

  ebs_optimized = each.value.ebs_optimized
  monitoring    = each.value.monitoring

  metadata_options {
    http_endpoint               = each.value.metadata_options.http_endpoint
    http_protocol_ipv6          = each.value.metadata_options.http_protocol_ipv6
    http_put_response_hop_limit = local.metadata_on[each.key] ? each.value.metadata_options.http_put_response_hop_limit : null
    http_tokens                 = local.metadata_on[each.key] ? each.value.metadata_options.http_tokens : null
    instance_metadata_tags      = local.metadata_on[each.key] ? each.value.metadata_options.instance_metadata_tags : null
  }

  # The tags of this volume are set here and not with volume_tags, which would also take in the data
  # volumes below and never agree with theirs.
  root_block_device {
    delete_on_termination = each.value.root_block_device.delete_on_termination
    encrypted             = each.value.root_block_device.encrypted
    iops                  = each.value.root_block_device.iops
    kms_key_id            = each.value.root_block_device.kms_key_id
    throughput            = each.value.root_block_device.throughput
    volume_size           = each.value.root_block_device.volume_size
    volume_type           = each.value.root_block_device.volume_type
    tags                  = merge(var.tags, { Name = each.key }, each.value.tags, each.value.root_block_device.tags)
  }

  dynamic "ebs_block_device" {
    for_each = each.value.ebs_block_devices

    content {
      delete_on_termination = ebs_block_device.value.delete_on_termination
      device_name           = ebs_block_device.value.device_name
      encrypted             = ebs_block_device.value.encrypted
      iops                  = ebs_block_device.value.iops
      kms_key_id            = ebs_block_device.value.kms_key_id
      snapshot_id           = ebs_block_device.value.snapshot_id
      throughput            = ebs_block_device.value.throughput
      volume_size           = ebs_block_device.value.volume_size
      volume_type           = ebs_block_device.value.volume_type
      tags                  = merge(var.tags, { Name = each.key }, each.value.tags, ebs_block_device.value.tags)
    }
  }

  dynamic "ephemeral_block_device" {
    for_each = each.value.ephemeral_block_devices

    content {
      device_name  = ephemeral_block_device.value.device_name
      no_device    = ephemeral_block_device.value.no_device
      virtual_name = ephemeral_block_device.value.virtual_name
    }
  }

  dynamic "primary_network_interface" {
    for_each = each.value.primary_network_interface == null ? [] : [each.value.primary_network_interface]

    content {
      network_interface_id = primary_network_interface.value.network_interface_id
    }
  }

  dynamic "secondary_network_interface" {
    for_each = each.value.secondary_network_interfaces

    content {
      delete_on_termination    = secondary_network_interface.value.delete_on_termination
      device_index             = secondary_network_interface.value.device_index
      interface_type           = secondary_network_interface.value.interface_type
      network_card_index       = secondary_network_interface.value.network_card_index
      private_ip_address_count = secondary_network_interface.value.private_ip_address_count
      secondary_subnet_id      = secondary_network_interface.value.secondary_subnet_id
    }
  }

  dynamic "private_dns_name_options" {
    for_each = each.value.private_dns_name_options == null ? [] : [each.value.private_dns_name_options]

    content {
      enable_resource_name_dns_a_record    = private_dns_name_options.value.enable_resource_name_dns_a_record
      enable_resource_name_dns_aaaa_record = private_dns_name_options.value.enable_resource_name_dns_aaaa_record
      hostname_type                        = private_dns_name_options.value.hostname_type
    }
  }

  dynamic "cpu_options" {
    for_each = each.value.cpu_options == null ? [] : [each.value.cpu_options]

    content {
      amd_sev_snp           = cpu_options.value.amd_sev_snp
      core_count            = cpu_options.value.core_count
      nested_virtualization = cpu_options.value.nested_virtualization
      threads_per_core      = cpu_options.value.threads_per_core
    }
  }

  dynamic "credit_specification" {
    for_each = each.value.credit_specification == null ? [] : [each.value.credit_specification]

    content {
      cpu_credits = credit_specification.value.cpu_credits
    }
  }

  dynamic "enclave_options" {
    for_each = each.value.enclave_options == null ? [] : [each.value.enclave_options]

    content {
      enabled = enclave_options.value.enabled
    }
  }

  dynamic "maintenance_options" {
    for_each = each.value.maintenance_options == null ? [] : [each.value.maintenance_options]

    content {
      auto_recovery = maintenance_options.value.auto_recovery
    }
  }

  dynamic "capacity_reservation_specification" {
    for_each = each.value.capacity_reservation_specification == null ? [] : [each.value.capacity_reservation_specification]

    content {
      capacity_reservation_preference = capacity_reservation_specification.value.capacity_reservation_preference

      dynamic "capacity_reservation_target" {
        for_each = capacity_reservation_specification.value.capacity_reservation_target == null ? [] : [capacity_reservation_specification.value.capacity_reservation_target]

        content {
          capacity_reservation_id                 = capacity_reservation_target.value.capacity_reservation_id
          capacity_reservation_resource_group_arn = capacity_reservation_target.value.capacity_reservation_resource_group_arn
        }
      }
    }
  }

  dynamic "instance_market_options" {
    for_each = each.value.instance_market_options == null ? [] : [each.value.instance_market_options]

    content {
      market_type = instance_market_options.value.market_type

      dynamic "spot_options" {
        for_each = instance_market_options.value.spot_options == null ? [] : [instance_market_options.value.spot_options]

        content {
          instance_interruption_behavior = spot_options.value.instance_interruption_behavior
          max_price                      = spot_options.value.max_price
          spot_instance_type             = spot_options.value.spot_instance_type
          valid_until                    = spot_options.value.valid_until
        }
      }
    }
  }

  dynamic "launch_template" {
    for_each = each.value.launch_template == null ? [] : [each.value.launch_template]

    content {
      id      = launch_template.value.id
      name    = launch_template.value.name
      version = launch_template.value.version
    }
  }

  tags = merge(var.tags, { Name = each.key }, each.value.tags)

  timeouts {
    create = each.value.timeouts.create
    read   = each.value.timeouts.read
    update = each.value.timeouts.update
    delete = each.value.timeouts.delete
  }

  # SSM Agent calls Systems Manager when the instance first starts. An agent that is refused then waits
  # minutes before it tries again.
  depends_on = [
    aws_iam_role_policy.this,
    aws_iam_role_policy_attachment.this,
  ]
}

# The zone is an input because the one an instance reports is unknown while the instance is being
# replaced, and a volume whose zone is unknown is replaced as well, with its data.
resource "aws_ebs_volume" "this" {
  for_each = local.volumes

  region = var.region

  availability_zone          = each.value.availability_zone
  size                       = each.value.size
  type                       = each.value.type
  iops                       = each.value.iops
  throughput                 = each.value.throughput
  encrypted                  = each.value.encrypted
  kms_key_id                 = each.value.kms_key_id
  snapshot_id                = each.value.snapshot_id
  volume_initialization_rate = each.value.volume_initialization_rate
  multi_attach_enabled       = each.value.multi_attach_enabled
  outpost_arn                = each.value.outpost_arn
  final_snapshot             = each.value.final_snapshot

  tags = merge(var.tags, var.instances[each.value.instance].tags, { Name = "${each.value.instance}-${each.value.name}" }, each.value.tags)

  timeouts {
    create = each.value.timeouts.create
    update = each.value.timeouts.update
    delete = each.value.timeouts.delete
  }
}

resource "aws_volume_attachment" "this" {
  for_each = local.volumes

  region = var.region

  device_name                    = each.value.device_name
  instance_id                    = aws_instance.this[each.value.instance].id
  volume_id                      = aws_ebs_volume.this[each.key].id
  force_detach                   = each.value.force_detach
  skip_destroy                   = each.value.skip_destroy
  stop_instance_before_detaching = each.value.stop_instance_before_detaching

  timeouts {
    create = each.value.attachment_timeouts.create
    delete = each.value.attachment_timeouts.delete
  }
}

# --- The role and its instance profile --------------------------------------------------------------

locals {
  # The names of the inline policies that the module writes itself.
  session_manager_policy_name = "session-manager"
  statements_policy_name      = "policy-statements"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "EC2"
      Effect    = "Allow"
      Action    = ["sts:AssumeRole"]
      Principal = { Service = ["ec2.amazonaws.com"] }
    }]
  })

  # What SSM Agent calls for Session Manager and nothing else. The managed policy
  # AmazonSSMManagedInstanceCore also reads every parameter of the account.
  # https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-create-iam-instance-profile.html
  session_manager_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "SessionManager"
      Effect = "Allow"
      Action = [
        "ssm:UpdateInstanceInformation", "ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel",
        "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel",
      ]
      Resource = ["*"]
    }]
  })

  # policy_statements as one policy. Conditions with the same test share its block, which is how IAM
  # has them.
  statements_policies = {
    for name, role in local.roles : name => jsonencode({
      Version = "2012-10-17"
      Statement = [
        for sid, s in role.policy_statements : merge(
          { Sid = sid, Effect = s.effect },
          { for key, values in { Action = s.actions, NotAction = s.not_actions, Resource = s.resources, NotResource = s.not_resources } : key => values if values != null },
          {
            for conditions in [s.conditions] : "Condition" => {
              for test in distinct([for c in conditions : c.test]) : test => { for c in conditions : c.variable => c.values if c.test == test }
            } if length(conditions) > 0
          }
        )
      ]
    }) if length(role.policy_statements) > 0
  }

  # What goes on the roles, keyed "<instance>/<policy>".
  inline_policies = merge([
    for name, role in local.roles : {
      for policy_name, json in merge(
        { for json in [local.session_manager_policy] : local.session_manager_policy_name => json if role.session_manager },
        { for json in [lookup(local.statements_policies, name, null)] : local.statements_policy_name => json if contains(keys(local.statements_policies), name) },
        role.policies
      ) : "${name}/${policy_name}" => { instance = name, name = policy_name, json = json }
    }
  ]...)

  # Keyed by place in the list, because the ARN of a policy made in the same apply is not known at plan.
  managed_policies = merge([
    for name, role in local.roles : { for i, arn in role.policy_arns : "${name}/${i}" => { instance = name, arn = arn } }
  ]...)
}

# inline_policy and managed_policy_arns are left out: the two resources below hold a role's policies.
# A new name or path makes a new role, which comes before the old one goes so that the instance, which is
# not replaced, can move over to it.
resource "aws_iam_role" "this" {
  for_each = local.roles

  name                  = each.value.name != null ? each.value.name : each.key
  path                  = each.value.path
  description           = each.value.description != null ? each.value.description : "Role of the EC2 instance ${each.key}."
  assume_role_policy    = local.assume_role_policy
  max_session_duration  = each.value.max_session_duration
  permissions_boundary  = each.value.permissions_boundary
  force_detach_policies = each.value.force_detach_policies

  tags = merge(var.tags, each.value.tags)

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_iam_role_policy" "this" {
  for_each = local.inline_policies

  role   = aws_iam_role.this[each.value.instance].id
  name   = each.value.name
  policy = each.value.json

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = local.managed_policies

  role       = aws_iam_role.this[each.value.instance].id
  policy_arn = each.value.arn

  lifecycle {
    create_before_destroy = true
  }
}

# An instance takes its role through this, which has the role's own name and path.
resource "aws_iam_instance_profile" "this" {
  for_each = local.roles

  name = aws_iam_role.this[each.key].name
  path = each.value.path
  role = aws_iam_role.this[each.key].name

  tags = merge(var.tags, each.value.tags)

  lifecycle {
    create_before_destroy = true
  }
}

# --- Who may open a session -------------------------------------------------------------------------

locals {
  # arn:<partition>:ssm:<Region>:<account id> of each instance, taken from the instance's own ARN.
  ssm_arns = { for name, i in aws_instance.this : name => replace(split(":instance/", i.arn)[0], ":ec2:", ":ssm:") }

  # Each instance by its name, and all of them together under a key that no name can have.
  connect_targets = merge({ for name in keys(var.instances) : name => [name] }, { "/" = keys(var.instances) })

  # A session is opened on an instance with a document. SSM-SessionManagerRunShell is the one that a
  # start-session without a document name takes, and no other is allowed here, so there is a shell and no
  # port forwarding.
  # https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-default-session-document.html
  connect_policies = {
    for key, names in local.connect_targets : key => jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "ReachInstances"
          Effect   = "Allow"
          Action   = ["ssm:GetConnectionStatus", "ssm:StartSession"]
          Resource = [for name in names : aws_instance.this[name].arn]
        },
        {
          Sid      = "OpenShell"
          Effect   = "Allow"
          Action   = ["ssm:StartSession"]
          Resource = distinct([for name in names : "${local.ssm_arns[name]}:document/SSM-SessionManagerRunShell"])
        },
        # Session Manager tags a session with the id of whoever started it, so nobody gets into the
        # session of somebody else.
        # https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-restrict-access-examples.html
        {
          Sid       = "UseOwnSessions"
          Effect    = "Allow"
          Action    = ["ssm:ResumeSession", "ssm:TerminateSession", "ssmmessages:OpenDataChannel"]
          Resource  = distinct([for name in names : "${local.ssm_arns[name]}:session/*"])
          Condition = { StringEquals = { "ssm:resourceTag/aws:ssmmessages:session-id" = "$${aws:userid}" } }
        },
      ]
    })
  }
}
