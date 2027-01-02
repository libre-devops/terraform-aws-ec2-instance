variable "instances" {
  description = <<-EOT
    EC2 instances to create, keyed by name. The name is the Name tag of the instance, 1 to 255
    characters. ami, instance_type, subnet_id and vpc_security_group_ids are what an instance needs:
    there is no default image and no default size. Its role and its instance profile are made here, and
    Session Manager reaches it through no open port.

    Secure defaults, each of which can be changed for an instance:
    - IMDSv2 only: metadata_options has http_tokens = required, a http_put_response_hop_limit of 1,
      which keeps a container on the instance away from the instance's credentials (2 lets it reach
      them), and instance_metadata_tags = disabled. http_endpoint = disabled turns the metadata
      service off.
    - encrypted disks: the root volume and every other volume have encrypted = true, with the AWS
      managed key aws/ebs unless kms_key_id gives the ARN of another.
    - no public address: associate_public_ip_address = false, whatever the subnet says. Set it to
      true as well for an instance that gets an Elastic IP: that is a public address, and the
      provider would replace the instance to be rid of it.
    - no SSH key: key_name is unset. Session Manager needs none.
    - a role of its own: role.create = true makes a role that EC2 can assume and the instance profile
      that holds it, with what Session Manager needs (role.session_manager = true) and nothing else.

    AWS's own defaults, written out: monitoring, disable_api_stop, disable_api_termination,
    hibernation, force_destroy, get_password_data and user_data_replace_on_change are false,
    source_dest_check is true and instance_initiated_shutdown_behavior is stop (left to AWS for a
    Spot Instance). force_destroy = true, once applied, lets Terraform destroy an instance
    that has either protection on.

    ROLE: the role trusts ec2.amazonaws.com. Add to it with:
    - policies, a map of name to a policy document as JSON, each an inline policy of the role. This is
      where a ready policy from another module goes.
    - policy_statements, keyed by Sid, each with actions or not_actions, resources or not_resources,
      effect (Allow unless set) and conditions.
    - policy_arns, a list of managed policies. Add new ones at the end: they are kept by their place.
    name is the name of the role and of its instance profile, and is the instance's unless set. IAM
    takes 1 to 64 letters, digits and the characters + = , . @ _ and - there, and has one set of names
    for the whole account, whatever the Region. To change path, change name with it: the new role is
    made before the old one is deleted. session_manager = false leaves out the policy for Session
    Manager, for an account where Default Host Management Configuration does that part.
    Set create = false to bring an instance profile of your own in iam_instance_profile, by its name and
    not its ARN. The output session_manager_policy_json has what its role needs for Session Manager.

    REPLACED OR STOPPED: a change of ami, subnet_id, key_name or a root or ebs_block_devices setting
    that AWS cannot change in place makes a new instance. A change of instance_type or user_data
    stops the instance and starts it again. User data runs on the first boot only, so
    user_data_replace_on_change = true makes a new instance for each change of it. It is stored as
    clear text in the state, and anything on the instance can read it: no secrets.

    VOLUMES: volumes makes data volumes, keyed by a name of your own, each with a device_name
    (/dev/sdf to /dev/sdp are free on most images), a size in GiB or a snapshot_id, and optionally
    a type (gp3), iops, throughput, kms_key_id, volume_initialization_rate, multi_attach_enabled
    and outpost_arn. They need the instance's availability_zone, which is the zone of its subnet.
    final_snapshot = true keeps a snapshot when a volume is destroyed. Before a volume is detached
    the instance is stopped, so that nothing is lost, and it is not started again:
    stop_instance_before_detaching = false detaches it from a running instance, where you unmount
    it first.

    root_block_device sets the root volume: volume_size (that of the image when unset), volume_type
    (gp3), iops, throughput, kms_key_id and delete_on_termination (true). ebs_block_devices takes
    volumes made with the instance, which cannot be changed without replacing it, and cannot be
    used together with volumes. ephemeral_block_devices maps instance store volumes.

    NETWORK: subnet_id, or primary_network_interface for a network interface made elsewhere, which
    then brings the addresses and the security groups. private_ip, secondary_private_ips,
    ipv6_address_count and ipv6_addresses ask for addresses. enable_primary_ipv6 is applied to an
    instance that exists, so a new instance takes it at the second apply.
    secondary_network_interfaces attach the instance to secondary subnets.

    PLACEMENT AND PURCHASE: tenancy, host_id, host_resource_group_arn, placement_group (or
    placement_group_id), placement_partition_number, capacity_reservation_specification and
    instance_market_options, whose market_type is spot unless you say otherwise.

    launch_template takes what this module does not set from a template (id or name, and version).
    What the module sets, its defaults included, wins over the template, and so does the role it makes.

    tags are added to the module's tags, on the instance and on its volumes. timeouts and
    attachment_timeouts set the timeouts; each key left unset uses the provider's default.
  EOT
  type = map(object({
    ami           = string
    instance_type = string

    subnet_id                   = optional(string)
    vpc_security_group_ids      = optional(list(string), [])
    associate_public_ip_address = optional(bool, false)
    source_dest_check           = optional(bool, true)
    private_ip                  = optional(string)
    secondary_private_ips       = optional(set(string))
    ipv6_address_count          = optional(number)
    ipv6_addresses              = optional(list(string))
    enable_primary_ipv6         = optional(bool)
    primary_network_interface = optional(object({
      network_interface_id = string
    }))
    secondary_network_interfaces = optional(list(object({
      network_card_index       = number
      secondary_subnet_id      = string
      delete_on_termination    = optional(bool)
      device_index             = optional(number)
      interface_type           = optional(string)
      private_ip_address_count = optional(number)
    })), [])
    private_dns_name_options = optional(object({
      enable_resource_name_dns_a_record    = optional(bool)
      enable_resource_name_dns_aaaa_record = optional(bool)
      hostname_type                        = optional(string)
    }))

    iam_instance_profile = optional(string)
    role = optional(object({
      create                = optional(bool, true)
      session_manager       = optional(bool, true)
      name                  = optional(string)
      path                  = optional(string, "/")
      description           = optional(string)
      permissions_boundary  = optional(string)
      max_session_duration  = optional(number, 3600)
      force_detach_policies = optional(bool, true)
      policy_arns           = optional(list(string), [])
      policies              = optional(map(string), {})
      policy_statements = optional(map(object({
        effect        = optional(string, "Allow")
        actions       = optional(list(string))
        not_actions   = optional(list(string))
        resources     = optional(list(string))
        not_resources = optional(list(string))
        conditions = optional(list(object({
          test     = string
          variable = string
          values   = list(string)
        })), [])
      })), {})
      tags = optional(map(string), {})
    }), {})

    key_name          = optional(string)
    get_password_data = optional(bool, false)
    metadata_options = optional(object({
      http_endpoint               = optional(string, "enabled")
      http_protocol_ipv6          = optional(string, "disabled")
      http_put_response_hop_limit = optional(number, 1)
      http_tokens                 = optional(string, "required")
      instance_metadata_tags      = optional(string, "disabled")
    }), {})

    user_data                   = optional(string)
    user_data_base64            = optional(string)
    user_data_replace_on_change = optional(bool, false)

    root_block_device = optional(object({
      delete_on_termination = optional(bool, true)
      encrypted             = optional(bool, true)
      iops                  = optional(number)
      kms_key_id            = optional(string)
      throughput            = optional(number)
      volume_size           = optional(number)
      volume_type           = optional(string, "gp3")
      tags                  = optional(map(string), {})
    }), {})

    volumes = optional(map(object({
      device_name                    = string
      size                           = optional(number)
      type                           = optional(string, "gp3")
      iops                           = optional(number)
      throughput                     = optional(number)
      encrypted                      = optional(bool, true)
      kms_key_id                     = optional(string)
      snapshot_id                    = optional(string)
      volume_initialization_rate     = optional(number)
      multi_attach_enabled           = optional(bool, false)
      outpost_arn                    = optional(string)
      final_snapshot                 = optional(bool, false)
      force_detach                   = optional(bool, false)
      skip_destroy                   = optional(bool, false)
      stop_instance_before_detaching = optional(bool, true)
      tags                           = optional(map(string), {})
      timeouts = optional(object({
        create = optional(string)
        update = optional(string)
        delete = optional(string)
      }), {})
      attachment_timeouts = optional(object({
        create = optional(string)
        delete = optional(string)
      }), {})
    })), {})

    ebs_block_devices = optional(list(object({
      device_name           = string
      delete_on_termination = optional(bool, true)
      encrypted             = optional(bool, true)
      iops                  = optional(number)
      kms_key_id            = optional(string)
      snapshot_id           = optional(string)
      throughput            = optional(number)
      volume_size           = optional(number)
      volume_type           = optional(string, "gp3")
      tags                  = optional(map(string), {})
    })), [])

    ephemeral_block_devices = optional(list(object({
      device_name  = string
      no_device    = optional(bool)
      virtual_name = optional(string)
    })), [])

    availability_zone          = optional(string)
    tenancy                    = optional(string)
    host_id                    = optional(string)
    host_resource_group_arn    = optional(string)
    placement_group            = optional(string)
    placement_group_id         = optional(string)
    placement_partition_number = optional(number)

    capacity_reservation_specification = optional(object({
      capacity_reservation_preference = optional(string)
      capacity_reservation_target = optional(object({
        capacity_reservation_id                 = optional(string)
        capacity_reservation_resource_group_arn = optional(string)
      }))
    }))
    instance_market_options = optional(object({
      market_type = optional(string, "spot")
      spot_options = optional(object({
        instance_interruption_behavior = optional(string)
        max_price                      = optional(string)
        spot_instance_type             = optional(string)
        valid_until                    = optional(string)
      }))
    }))

    disable_api_stop                     = optional(bool, false)
    disable_api_termination              = optional(bool, false)
    force_destroy                        = optional(bool, false)
    hibernation                          = optional(bool, false)
    instance_initiated_shutdown_behavior = optional(string)
    ebs_optimized                        = optional(bool)
    monitoring                           = optional(bool, false)

    cpu_options = optional(object({
      amd_sev_snp           = optional(string)
      core_count            = optional(number)
      nested_virtualization = optional(string)
      threads_per_core      = optional(number)
    }))
    credit_specification = optional(object({
      cpu_credits = string
    }))
    enclave_options = optional(object({
      enabled = bool
    }))
    maintenance_options = optional(object({
      auto_recovery = string
    }))
    launch_template = optional(object({
      id      = optional(string)
      name    = optional(string)
      version = optional(string)
    }))

    tags = optional(map(string), {})

    timeouts = optional(object({
      create = optional(string)
      read   = optional(string)
      update = optional(string)
      delete = optional(string)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.instances) : length(name) >= 1 && length(name) <= 255 && !strcontains(name, "/")])
    error_message = "Each instance name must be 1 to 255 characters with no slash. It is the instance's Name tag."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : can(regex("^ami-[0-9a-f]+$", i.ami))])
    error_message = "ami must be the id of an image, such as ami-0123456789abcdef0. Read the id from a Systems Manager parameter with a data source."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : can(regex("^[a-z][a-z0-9-]*\\.[a-z0-9-]+$", i.instance_type))])
    error_message = "instance_type must be a family and a size, such as t4g.nano or m8g.large."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.subnet_id == null ? true : can(regex("^subnet-[0-9a-f]+$", i.subnet_id))])
    error_message = "subnet_id must be the id of a subnet, such as subnet-0123456789abcdef0."
  }

  validation {
    condition     = alltrue(flatten([for i in values(var.instances) : [for id in i.vpc_security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]]))
    error_message = "vpc_security_group_ids takes the ids of security groups, such as sg-0123456789abcdef0."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : (i.subnet_id == null) != (i.primary_network_interface == null)])
    error_message = "Set subnet_id or primary_network_interface on an instance, and not both."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.primary_network_interface == null ? length(i.vpc_security_group_ids) > 0 : true])
    error_message = "An instance needs at least one id in vpc_security_group_ids: without one it gets the default security group of its VPC."
  }

  validation {
    condition = alltrue([
      for i in values(var.instances) : i.primary_network_interface == null ? true : alltrue([
        length(i.vpc_security_group_ids) == 0, !i.associate_public_ip_address, i.source_dest_check, i.private_ip == null, i.secondary_private_ips == null,
        i.ipv6_address_count == null, i.ipv6_addresses == null, i.enable_primary_ipv6 == null
      ])
    ])
    error_message = "With primary_network_interface, set the security groups, the addresses and source_dest_check on the network interface and leave them out here."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.iam_instance_profile == null ? true : can(regex("^[a-zA-Z0-9+=,.@_-]{1,128}$", i.iam_instance_profile))])
    error_message = "iam_instance_profile must be the name of an instance profile, not its ARN."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : !(i.role.create && can(length(["${i.iam_instance_profile}/"])))])
    error_message = "Instance ${join(", ", [for name, i in var.instances : name if i.role.create && can(length(["${i.iam_instance_profile}/"]))])} has iam_instance_profile and the module also makes its role. Add role = { create = false } to keep your own instance profile, or take iam_instance_profile out."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.role.create || length(i.role.policy_arns) + length(i.role.policies) + length(i.role.policy_statements) == 0])
    error_message = "policy_arns, policies and policy_statements are for the role that the module makes. With role.create = false, put them on your own role."
  }

  validation {
    condition     = alltrue([for name, i in var.instances : !i.role.create ? true : can(regex("^[\\w+=,.@-]{1,64}$", i.role.name != null ? i.role.name : name))])
    error_message = "The name of a role and its instance profile, which is the instance's unless role.name is set, must be 1 to 64 letters, digits and the characters + = , . @ _ and -."
  }

  # IAM takes Worker and worker for the same name.
  validation {
    condition     = length(distinct([for name, i in var.instances : lower(i.role.name != null ? i.role.name : name) if i.role.create])) == length([for i in values(var.instances) : i if i.role.create])
    error_message = "Two instances would make a role of the same name. IAM does not tell capitals from small letters, so give one of them another role.name."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : can(regex("^/([!-~]+/)?$", i.role.path)) && length(i.role.path) <= 512])
    error_message = "role.path must begin and end with a forward slash, have no spaces, and be 512 characters or fewer: /, or /service/app/."
  }

  validation {
    condition     = alltrue([for name, i in var.instances : !i.role.create ? true : can(regex("^[\\t\\n\\r\\x{20}-\\x{7E}\\x{A1}-\\x{FF}]{0,1000}$", i.role.description != null ? i.role.description : "Role of the EC2 instance ${name}."))])
    error_message = "The description of a role, which has the instance's name in it unless role.description is set, must be at most 1000 Latin letters, digits, spaces and punctuation marks."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.role.max_session_duration >= 3600 && i.role.max_session_duration <= 43200 && floor(i.role.max_session_duration) == i.role.max_session_duration])
    error_message = "role.max_session_duration must be a whole number of seconds from 3600 (1 hour) to 43200 (12 hours)."
  }

  validation {
    condition     = alltrue(flatten([for i in values(var.instances) : [for arn in concat(i.role.policy_arns, i.role.permissions_boundary == null ? [] : [i.role.permissions_boundary]) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]]))
    error_message = "role.policy_arns and role.permissions_boundary take the ARNs of managed policies: arn:aws:iam::aws:policy/<name>, or arn:aws:iam::<account id>:policy/<name>."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : length(distinct(i.role.policy_arns)) == length(i.role.policy_arns)])
    error_message = "role.policy_arns has the same ARN twice for one instance."
  }

  validation {
    condition     = alltrue(flatten([for i in values(var.instances) : [for name in keys(i.role.policies) : can(regex("^[\\w+=,.@-]{1,128}$", name)) && !contains(["policy-statements", "session-manager"], name)]]))
    error_message = "Each key of role.policies is the name of an inline policy: 1 to 128 letters, digits and the characters + = , . @ _ and -. policy-statements and session-manager are the names of the module's own."
  }

  validation {
    condition     = alltrue(flatten([for i in values(var.instances) : [for json in values(i.role.policies) : can(jsondecode(json).Statement)]]))
    error_message = "Each of role.policies must be a JSON policy document with a Statement: an output of another module, jsonencode, or the json of an aws_iam_policy_document."
  }

  validation {
    condition     = alltrue(flatten([for i in values(var.instances) : [for sid, s in i.role.policy_statements : can(regex("^[0-9A-Za-z]+$", sid)) && contains(["Allow", "Deny"], s.effect)]]))
    error_message = "Each of role.policy_statements is keyed by its Sid, letters and digits only, and its effect is Allow or Deny."
  }

  validation {
    condition = alltrue(flatten([
      for i in values(var.instances) : [
        for s in values(i.role.policy_statements) : [
          (length(coalesce(s.actions, [])) > 0) != (length(coalesce(s.not_actions, [])) > 0),
          (length(coalesce(s.resources, [])) > 0) != (length(coalesce(s.not_resources, [])) > 0),
        ]
      ]
    ]))
    error_message = "Each of role.policy_statements needs exactly one of actions and not_actions, and exactly one of resources and not_resources."
  }

  validation {
    condition = alltrue(flatten([
      for i in values(var.instances) : [
        for s in values(i.role.policy_statements) : concat(
          [for c in s.conditions : c.test != "" && c.variable != "" && length(c.values) > 0],
          [length(distinct([for c in s.conditions : lower("${c.test} ${c.variable}")])) == length(s.conditions)]
        )
      ]
    ]))
    error_message = "Each condition of role.policy_statements needs a test, a variable and at least one value, and a statement takes a test and variable once: give all the values in one condition."
  }

  validation {
    condition = alltrue([
      for i in values(var.instances) : contains(["enabled", "disabled"], i.metadata_options.http_endpoint) && contains(["enabled", "disabled"], i.metadata_options.http_protocol_ipv6) && contains(["enabled", "disabled"], i.metadata_options.instance_metadata_tags)
    ])
    error_message = "metadata_options: http_endpoint, http_protocol_ipv6 and instance_metadata_tags must each be enabled or disabled."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : contains(["required", "optional"], i.metadata_options.http_tokens)])
    error_message = "metadata_options: http_tokens must be required (IMDSv2 only) or optional (IMDSv1 as well)."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.metadata_options.http_put_response_hop_limit >= 1 && i.metadata_options.http_put_response_hop_limit <= 64 && floor(i.metadata_options.http_put_response_hop_limit) == i.metadata_options.http_put_response_hop_limit])
    error_message = "metadata_options: http_put_response_hop_limit must be a whole number from 1 to 64."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.user_data == null || i.user_data_base64 == null])
    error_message = "Set user_data or user_data_base64 on an instance, not both."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.tenancy == null ? true : contains(["default", "dedicated", "host"], i.tenancy)])
    error_message = "tenancy must be default, dedicated or host."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.instance_initiated_shutdown_behavior == null ? true : contains(["stop", "terminate"], i.instance_initiated_shutdown_behavior)])
    error_message = "instance_initiated_shutdown_behavior must be stop or terminate."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.placement_group == null || i.placement_group_id == null])
    error_message = "Set placement_group or placement_group_id on an instance, not both."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.launch_template == null ? true : (try(i.launch_template.id, null) == null) != (try(i.launch_template.name, null) == null)])
    error_message = "launch_template takes an id or a name, and not both."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.hibernation ? i.root_block_device.encrypted : true])
    error_message = "hibernation writes the memory to the root volume, so root_block_device needs encrypted = true."
  }

  validation {
    condition = alltrue(flatten([
      for i in values(var.instances) : [
        contains(["gp2", "gp3", "io1", "io2", "standard"], i.root_block_device.volume_type),
        [for type in concat(values(i.volumes)[*].type, i.ebs_block_devices[*].volume_type) : contains(["gp2", "gp3", "io1", "io2", "sc1", "st1", "standard"], type)]
      ]
    ]))
    error_message = "A volume's type must be gp2, gp3, io1, io2, sc1, st1 or standard. A root volume cannot be sc1 or st1, which do not boot."
  }

  validation {
    condition = alltrue(flatten([
      for i in values(var.instances) : [
        for v in concat(
          [{ size = i.root_block_device.volume_size, type = i.root_block_device.volume_type }],
          [for v in values(i.volumes) : { size = v.size, type = v.type }],
          [for v in i.ebs_block_devices : { size = v.volume_size, type = v.volume_type }]
        ) : v.size == null ? true : v.size >= lookup({ io1 = 4, io2 = 4, sc1 = 125, st1 = 125 }, v.type, 1) && v.size <= lookup({ gp3 = 65536, io2 = 65536, standard = 1024 }, v.type, 16384)
      ]
    ]))
    error_message = "A volume's size in GiB must fit its type: gp3 1 to 65536, gp2 1 to 16384, io2 4 to 65536, io1 4 to 16384, sc1 and st1 125 to 16384, standard 1 to 1024."
  }

  validation {
    condition = alltrue(flatten([
      for i in values(var.instances) : [
        for v in concat(
          [{ iops = i.root_block_device.iops, type = i.root_block_device.volume_type }],
          [for v in values(i.volumes) : { iops = v.iops, type = v.type }],
          [for v in i.ebs_block_devices : { iops = v.iops, type = v.volume_type }]
        ) : v.iops == null ? !contains(["io1", "io2"], v.type) : v.iops >= lookup({ gp3 = 3000, io1 = 100, io2 = 100 }, v.type, 1) && v.iops <= lookup({ gp3 = 80000, io1 = 64000, io2 = 256000 }, v.type, 0)
      ]
    ]))
    error_message = "iops is for gp3 (3000 to 80000), io1 (100 to 64000) and io2 (100 to 256000), and io1 and io2 cannot go without it."
  }

  validation {
    condition = alltrue(flatten([
      for i in values(var.instances) : [
        for v in concat(
          [{ throughput = i.root_block_device.throughput, type = i.root_block_device.volume_type }],
          [for v in values(i.volumes) : { throughput = v.throughput, type = v.type }],
          [for v in i.ebs_block_devices : { throughput = v.throughput, type = v.volume_type }]
        ) : v.throughput == null ? true : v.type == "gp3" && v.throughput >= 125 && v.throughput <= 2000
      ]
    ]))
    error_message = "throughput, in MiB/s, is for gp3 volumes only and must be 125 to 2000."
  }

  validation {
    condition = alltrue(flatten([
      for i in values(var.instances) : [
        for id in concat([i.root_block_device.kms_key_id], values(i.volumes)[*].kms_key_id, i.ebs_block_devices[*].kms_key_id) : id == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", id))
      ]
    ]))
    error_message = "kms_key_id must be the ARN of a key. AWS answers with the ARN, so an id or an alias would replace the volume at every plan."
  }

  validation {
    condition = alltrue(flatten([
      for i in values(var.instances) : [
        for v in concat(
          [{ encrypted = i.root_block_device.encrypted, key = i.root_block_device.kms_key_id }],
          [for v in values(i.volumes) : { encrypted = v.encrypted, key = v.kms_key_id }],
          [for v in i.ebs_block_devices : { encrypted = v.encrypted, key = v.kms_key_id }]
        ) : v.encrypted || v.key == null
      ]
    ]))
    error_message = "A volume with a kms_key_id must have encrypted = true."
  }

  validation {
    condition     = alltrue(flatten([for i in values(var.instances) : [for name in keys(i.volumes) : length(name) >= 1 && !strcontains(name, "/")]]))
    error_message = "A volume's name must be at least one character with no slash."
  }

  validation {
    condition     = alltrue(flatten([for name, i in var.instances : [for volume in keys(i.volumes) : length("${name}-${volume}") <= 256]]))
    error_message = "A volume's Name tag is the instance's name, a hyphen and the volume's name, and must be at most 256 characters."
  }

  validation {
    condition = alltrue(flatten([
      for i in values(var.instances) : [
        for device in concat(values(i.volumes)[*].device_name, i.ebs_block_devices[*].device_name) : can(regex("^(/dev/)?(sd|hd|xvd)[a-z]{1,2}[0-9]{0,2}$", device)) && !contains(["/dev/sda1", "/dev/xvda"], device)
      ]
    ]))
    error_message = "Each volume needs a device_name such as /dev/sdf, or xvdf on Windows. /dev/sda1 and /dev/xvda belong to the root volume."
  }

  validation {
    condition = alltrue([
      for i in values(var.instances) : length(distinct(concat(values(i.volumes)[*].device_name, i.ebs_block_devices[*].device_name, i.ephemeral_block_devices[*].device_name))) == length(i.volumes) + length(i.ebs_block_devices) + length(i.ephemeral_block_devices)
    ])
    error_message = "Each volume of an instance needs its own device_name."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : length(i.volumes) == 0 || length(i.ebs_block_devices) == 0])
    error_message = "Use volumes or ebs_block_devices on an instance, not both: beside ebs_block_devices the provider takes every other volume for drift."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : length(i.volumes) == 0 || i.availability_zone != null])
    error_message = "An instance with volumes needs its availability_zone, which is the zone of its subnet. The volumes are made there."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : i.availability_zone == null ? true : !can(regex("-az[0-9]+$", i.availability_zone))])
    error_message = "availability_zone must be the name of a zone, such as eu-west-2a, not its id, such as euw2-az1."
  }

  validation {
    condition     = alltrue(flatten([for i in values(var.instances) : [for v in values(i.volumes) : v.size != null || v.snapshot_id != null]]))
    error_message = "Each volume needs a size, a snapshot_id or both."
  }

  validation {
    condition     = alltrue(flatten([for i in values(var.instances) : [for v in values(i.volumes) : v.volume_initialization_rate == null ? true : v.snapshot_id != null && v.volume_initialization_rate >= 100 && v.volume_initialization_rate <= 300]]))
    error_message = "volume_initialization_rate, in MiB/s, must be 100 to 300 and is for a volume made from a snapshot_id."
  }

  validation {
    condition     = alltrue(flatten([for i in values(var.instances) : [for v in values(i.volumes) : !v.multi_attach_enabled || contains(["io1", "io2"], v.type)]]))
    error_message = "multi_attach_enabled is for io1 and io2 volumes only."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : try(i.instance_market_options.market_type, null) == "spot" ? !i.disable_api_termination : true])
    error_message = "disable_api_termination cannot be true for a Spot Instance."
  }

  validation {
    condition = alltrue([
      for i in values(var.instances) : try(i.instance_market_options.spot_options.spot_instance_type, null) == "persistent" ? contains(["stop", "hibernate"], coalesce(i.instance_market_options.spot_options.instance_interruption_behavior, "terminate")) : true
    ])
    error_message = "A persistent Spot request needs instance_interruption_behavior = stop or hibernate."
  }

  validation {
    condition     = alltrue([for i in values(var.instances) : try(i.instance_market_options.spot_options.valid_until, null) != null ? try(i.instance_market_options.spot_options.spot_instance_type, null) == "persistent" : true])
    error_message = "spot_options: valid_until is for a persistent request only."
  }

  validation {
    condition = alltrue(flatten([
      for i in values(var.instances) : [
        for v in values(i.volumes) : !v.stop_instance_before_detaching || try(i.instance_market_options.market_type, null) != "spot" || try(i.instance_market_options.spot_options.spot_instance_type, null) == "persistent"
      ]
    ]))
    error_message = "A one-time Spot Instance cannot be stopped, so its volumes need stop_instance_before_detaching = false."
  }
}

variable "region" {
  description = "Region to create the instances in. Unset means the provider's region. It has to be the Region of the subnets."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to the instances, their volumes, and the roles and instance profiles made for them. An instance and a volume also get a Name tag: the instance's name, and for a data volume the instance's name, a hyphen and the volume's name."
  type        = map(string)
  default     = {}
  nullable    = false
}
