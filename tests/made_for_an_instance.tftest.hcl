# Plan-time tests for what the module makes for an instance (its role and instance profile) and for
# the policy of whoever opens a session on it. The aws provider is mocked, so no credentials and no cloud
# calls are needed:
#   terraform init -backend=false && terraform test

mock_provider "aws" {
  mock_resource "aws_iam_role" {
    override_during = plan
    defaults = {
      arn = "arn:aws:iam::111122223333:role/made"
      id  = "made"
    }
  }

  mock_resource "aws_instance" {
    override_during = plan
    defaults = {
      arn    = "arn:aws:ec2:eu-west-2:111122223333:instance/i-0123456789abcdef0"
      id     = "i-0123456789abcdef0"
      region = "eu-west-2"
    }
  }
}

# The same answers, given after apply as AWS does.
mock_provider "aws" {
  alias = "applies"

  mock_resource "aws_iam_instance_profile" {
    defaults = {
      name = "profile-ldo-tst-made"
    }
  }

  mock_resource "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::111122223333:policy/policy-ldo-tst-made"
    }
  }

  mock_resource "aws_instance" {
    defaults = {
      arn       = "arn:aws:ec2:eu-west-2:111122223333:instance/i-0123456789abcdef0"
      id        = "i-0123456789abcdef0"
      public_ip = ""
      region    = "eu-west-2"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      arn = "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"
    }
  }

  mock_resource "aws_network_interface" {
    defaults = {
      id = "eni-0123456789abcdef0"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id = "sg-0aaaaaaaaaaaaaaaa"
    }
  }

  mock_resource "aws_sqs_queue" {
    defaults = {
      arn = "arn:aws:sqs:eu-west-2:111122223333:sqs-ldo-euw2-tst-work"
    }
  }

  mock_resource "aws_subnet" {
    defaults = {
      id = "subnet-0123456789abcdef0"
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
    }
  }
}

run "makes_the_role_and_the_instance_profile" {
  command = plan

  assert {
    condition     = aws_iam_role.this["ec2-ldo-euw2-tst-001"].name == "ec2-ldo-euw2-tst-001" && aws_iam_role.this["ec2-ldo-euw2-tst-001"].path == "/" && aws_iam_role.this["ec2-ldo-euw2-tst-001"].max_session_duration == 3600 && aws_iam_role.this["ec2-ldo-euw2-tst-001"].force_detach_policies && aws_iam_role.this["ec2-ldo-euw2-tst-001"].permissions_boundary == null
    error_message = "The module should make a role named after the instance."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this["ec2-ldo-euw2-tst-001"].assume_role_policy) == jsondecode("{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"EC2\",\"Effect\":\"Allow\",\"Action\":[\"sts:AssumeRole\"],\"Principal\":{\"Service\":[\"ec2.amazonaws.com\"]}}]}") && output.assume_role_policy_json == aws_iam_role.this["ec2-ldo-euw2-tst-001"].assume_role_policy
    error_message = "Only EC2 should be able to assume the role."
  }

  assert {
    condition     = keys(aws_iam_role_policy.this) == ["ec2-ldo-euw2-tst-001/session-manager"] && length(aws_iam_role_policy_attachment.this) == 0 && jsondecode(aws_iam_role_policy.this["ec2-ldo-euw2-tst-001/session-manager"].policy) == jsondecode("{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"SessionManager\",\"Effect\":\"Allow\",\"Action\":[\"ssm:UpdateInstanceInformation\",\"ssmmessages:CreateControlChannel\",\"ssmmessages:CreateDataChannel\",\"ssmmessages:OpenControlChannel\",\"ssmmessages:OpenDataChannel\"],\"Resource\":[\"*\"]}]}")
    error_message = "The role should hold the five actions of Session Manager and nothing else."
  }

  assert {
    condition     = output.session_manager_policy_json == aws_iam_role_policy.this["ec2-ldo-euw2-tst-001/session-manager"].policy
    error_message = "The policy for a role that is brought should be the one that the module attaches."
  }

  assert {
    condition     = aws_iam_instance_profile.this["ec2-ldo-euw2-tst-001"].name == "ec2-ldo-euw2-tst-001" && aws_iam_instance_profile.this["ec2-ldo-euw2-tst-001"].role == "ec2-ldo-euw2-tst-001" && aws_iam_instance_profile.this["ec2-ldo-euw2-tst-001"].path == "/" && aws_instance.this["ec2-ldo-euw2-tst-001"].iam_instance_profile == "ec2-ldo-euw2-tst-001"
    error_message = "The instance should have an instance profile that holds its role."
  }

  assert {
    condition     = output.role_names == { "ec2-ldo-euw2-tst-001" = "ec2-ldo-euw2-tst-001" } && output.role_arns == { "ec2-ldo-euw2-tst-001" = "arn:aws:iam::111122223333:role/made" } && output.instance_profile_names == { "ec2-ldo-euw2-tst-001" = "ec2-ldo-euw2-tst-001" }
    error_message = "What was made should be in the outputs, keyed by instance."
  }
}

run "who_may_open_a_session" {
  command = plan

  assert {
    condition     = output.session_commands == { "ec2-ldo-euw2-tst-001" = "aws ssm start-session --region eu-west-2 --target i-0123456789abcdef0" }
    error_message = "There should be a command that opens a session on the instance."
  }

  assert {
    condition     = jsondecode(output.connect_policy_json) == jsondecode("{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"ReachInstances\",\"Effect\":\"Allow\",\"Action\":[\"ssm:GetConnectionStatus\",\"ssm:StartSession\"],\"Resource\":[\"arn:aws:ec2:eu-west-2:111122223333:instance/i-0123456789abcdef0\"]},{\"Sid\":\"OpenShell\",\"Effect\":\"Allow\",\"Action\":[\"ssm:StartSession\"],\"Resource\":[\"arn:aws:ssm:eu-west-2:111122223333:document/SSM-SessionManagerRunShell\"]},{\"Sid\":\"UseOwnSessions\",\"Effect\":\"Allow\",\"Action\":[\"ssm:ResumeSession\",\"ssm:TerminateSession\",\"ssmmessages:OpenDataChannel\"],\"Resource\":[\"arn:aws:ssm:eu-west-2:111122223333:session/*\"],\"Condition\":{\"StringEquals\":{\"ssm:resourceTag/aws:ssmmessages:session-id\":\"$${aws:userid}\"}}}]}") && output.connect_policy_json_by_instance == { "ec2-ldo-euw2-tst-001" = output.connect_policy_json }
    error_message = "The policy should allow a shell on this instance and the holder's own sessions, and nothing else."
  }
}

run "who_may_open_a_session_on_which" {
  command = plan

  override_resource {
    target          = aws_instance.this["ec2-ldo-euw2-tst-002"]
    override_during = plan
    values = {
      arn    = "arn:aws:ec2:eu-west-2:111122223333:instance/i-0fedcba9876543210"
      id     = "i-0fedcba9876543210"
      region = "eu-west-2"
    }
  }

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
      }
      "ec2-ldo-euw2-tst-002" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  assert {
    condition     = jsondecode(output.connect_policy_json) == jsondecode("{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"ReachInstances\",\"Effect\":\"Allow\",\"Action\":[\"ssm:GetConnectionStatus\",\"ssm:StartSession\"],\"Resource\":[\"arn:aws:ec2:eu-west-2:111122223333:instance/i-0123456789abcdef0\",\"arn:aws:ec2:eu-west-2:111122223333:instance/i-0fedcba9876543210\"]},{\"Sid\":\"OpenShell\",\"Effect\":\"Allow\",\"Action\":[\"ssm:StartSession\"],\"Resource\":[\"arn:aws:ssm:eu-west-2:111122223333:document/SSM-SessionManagerRunShell\"]},{\"Sid\":\"UseOwnSessions\",\"Effect\":\"Allow\",\"Action\":[\"ssm:ResumeSession\",\"ssm:TerminateSession\",\"ssmmessages:OpenDataChannel\"],\"Resource\":[\"arn:aws:ssm:eu-west-2:111122223333:session/*\"],\"Condition\":{\"StringEquals\":{\"ssm:resourceTag/aws:ssmmessages:session-id\":\"$${aws:userid}\"}}}]}")
    error_message = "One policy should be for every instance, each resource named once."
  }

  assert {
    condition     = jsondecode(output.connect_policy_json_by_instance["ec2-ldo-euw2-tst-001"]) == jsondecode("{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"ReachInstances\",\"Effect\":\"Allow\",\"Action\":[\"ssm:GetConnectionStatus\",\"ssm:StartSession\"],\"Resource\":[\"arn:aws:ec2:eu-west-2:111122223333:instance/i-0123456789abcdef0\"]},{\"Sid\":\"OpenShell\",\"Effect\":\"Allow\",\"Action\":[\"ssm:StartSession\"],\"Resource\":[\"arn:aws:ssm:eu-west-2:111122223333:document/SSM-SessionManagerRunShell\"]},{\"Sid\":\"UseOwnSessions\",\"Effect\":\"Allow\",\"Action\":[\"ssm:ResumeSession\",\"ssm:TerminateSession\",\"ssmmessages:OpenDataChannel\"],\"Resource\":[\"arn:aws:ssm:eu-west-2:111122223333:session/*\"],\"Condition\":{\"StringEquals\":{\"ssm:resourceTag/aws:ssmmessages:session-id\":\"$${aws:userid}\"}}}]}") && jsondecode(output.connect_policy_json_by_instance["ec2-ldo-euw2-tst-002"]) == jsondecode("{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"ReachInstances\",\"Effect\":\"Allow\",\"Action\":[\"ssm:GetConnectionStatus\",\"ssm:StartSession\"],\"Resource\":[\"arn:aws:ec2:eu-west-2:111122223333:instance/i-0fedcba9876543210\"]},{\"Sid\":\"OpenShell\",\"Effect\":\"Allow\",\"Action\":[\"ssm:StartSession\"],\"Resource\":[\"arn:aws:ssm:eu-west-2:111122223333:document/SSM-SessionManagerRunShell\"]},{\"Sid\":\"UseOwnSessions\",\"Effect\":\"Allow\",\"Action\":[\"ssm:ResumeSession\",\"ssm:TerminateSession\",\"ssmmessages:OpenDataChannel\"],\"Resource\":[\"arn:aws:ssm:eu-west-2:111122223333:session/*\"],\"Condition\":{\"StringEquals\":{\"ssm:resourceTag/aws:ssmmessages:session-id\":\"$${aws:userid}\"}}}]}")
    error_message = "The policy of one instance should not name the other."
  }
}

run "no_instances_no_policy" {
  command = plan

  variables {
    instances = {
    }
  }

  expect_failures = [check.has_instances]

  assert {
    condition     = output.connect_policy_json == null && length(output.connect_policy_json_by_instance) == 0 && length(output.session_commands) == 0
    error_message = "Without instances there should be nothing to open a session on."
  }
}

# What is brought

run "brings_an_instance_profile" {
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
      }
    }
  }

  assert {
    condition     = length(aws_iam_role.this) == 0 && length(aws_iam_role_policy.this) == 0 && length(aws_iam_instance_profile.this) == 0
    error_message = "No role should be made for an instance that brings its own instance profile."
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].iam_instance_profile == "role-ldo-tst-web"
    error_message = "The instance should have the instance profile that was brought."
  }

  assert {
    condition     = output.instance_profile_names == { "ec2-ldo-euw2-tst-001" = "role-ldo-tst-web" } && length(output.role_arns) == 0 && length(output.role_names) == 0
    error_message = "The outputs should hold the profile that was brought, and no role."
  }
}

run "a_network_interface_made_elsewhere" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                       = "ami-0123456789abcdef0"
        instance_type             = "t4g.nano"
        primary_network_interface = { network_interface_id = "eni-0123456789abcdef0" }
      }
    }
  }

  assert {
    condition     = aws_instance.this["ec2-ldo-euw2-tst-001"].iam_instance_profile == "ec2-ldo-euw2-tst-001"
    error_message = "An instance with a network interface made elsewhere should get a role too."
  }
}

# A call written for 6.0.1 meets these until it has the lines that the README gives for the upgrade.
run "refuses_an_instance_profile_beside_a_made_role" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_instance_name_that_is_no_role_name" {
  command = plan

  variables {
    instances = {
      "web server 1" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.instances]
}

# Every value that can be brought comes from a resource of the same run, so none is known at plan.
run "takes_references_from_the_same_run" {
  command = apply

  providers = { aws = aws.applies }

  module {
    source = "./tests/by_reference"
  }

  assert {
    condition     = output.instances["brings"].iam_instance_profile == "profile-ldo-tst-made" && output.instances["brings"].vpc_security_group_ids == toset(["sg-0aaaaaaaaaaaaaaaa"]) && keys(output.role_names) == ["interface", "makes"]
    error_message = "An instance should be able to bring an instance profile and a security group made in the same run."
  }

  assert {
    condition     = output.caller_policy_names == ["brings", "interface", "makes"]
    error_message = "A caller should be able to attach a policy for each instance in the same run."
  }
}

# The role

run "role_settings" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        tags                   = { Role = "web" }
        role = {
          name                  = "role-ldo-tst-web"
          path                  = "/service/web/"
          description           = "Runs the web server."
          permissions_boundary  = "arn:aws:iam::111122223333:policy/boundary"
          max_session_duration  = 7200
          force_detach_policies = false
          policy_arns           = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"]
          tags                  = { Team = "web" }
          policies = {
            read-settings = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Action = "ssm:GetParameter", Resource = "arn:aws:ssm:eu-west-2:111122223333:parameter/web" }] })
          }
          policy_statements = {
            ReadObjects = {
              actions   = ["s3:GetObject"]
              resources = ["arn:aws:s3:::s3-ldo-tst/*"]
              conditions = [
                { test = "StringEquals", variable = "s3:ResourceAccount", values = ["111122223333"] },
                { test = "StringEquals", variable = "aws:PrincipalTag/Team", values = ["web"] },
              ]
            }
            NoUploads = { effect = "Deny", actions = ["s3:PutObject"], not_resources = ["arn:aws:s3:::s3-ldo-tst/out/*"] }
          }
        }
      }
    }
  }

  assert {
    condition     = aws_iam_role.this["ec2-ldo-euw2-tst-001"].name == "role-ldo-tst-web" && aws_iam_role.this["ec2-ldo-euw2-tst-001"].path == "/service/web/" && aws_iam_role.this["ec2-ldo-euw2-tst-001"].description == "Runs the web server." && aws_iam_role.this["ec2-ldo-euw2-tst-001"].permissions_boundary == "arn:aws:iam::111122223333:policy/boundary" && aws_iam_role.this["ec2-ldo-euw2-tst-001"].max_session_duration == 7200 && !aws_iam_role.this["ec2-ldo-euw2-tst-001"].force_detach_policies && aws_iam_role.this["ec2-ldo-euw2-tst-001"].tags == tomap({ Team = "web" })
    error_message = "The settings of the role should pass through."
  }

  assert {
    condition     = aws_iam_instance_profile.this["ec2-ldo-euw2-tst-001"].name == "role-ldo-tst-web" && aws_iam_instance_profile.this["ec2-ldo-euw2-tst-001"].path == "/service/web/" && aws_iam_instance_profile.this["ec2-ldo-euw2-tst-001"].tags == tomap({ Team = "web" }) && aws_instance.this["ec2-ldo-euw2-tst-001"].iam_instance_profile == "role-ldo-tst-web"
    error_message = "The instance profile should have the name, the path and the tags of its role."
  }

  assert {
    condition     = keys(aws_iam_role_policy.this) == ["ec2-ldo-euw2-tst-001/policy-statements", "ec2-ldo-euw2-tst-001/read-settings", "ec2-ldo-euw2-tst-001/session-manager"] && aws_iam_role_policy.this["ec2-ldo-euw2-tst-001/read-settings"].name == "read-settings" && aws_iam_role_policy_attachment.this["ec2-ldo-euw2-tst-001/0"].policy_arn == "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
    error_message = "The role should have the policies that were given beside the module's own."
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.this["ec2-ldo-euw2-tst-001/policy-statements"].policy) == jsondecode("{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"NoUploads\",\"Effect\":\"Deny\",\"Action\":[\"s3:PutObject\"],\"NotResource\":[\"arn:aws:s3:::s3-ldo-tst/out/*\"]},{\"Sid\":\"ReadObjects\",\"Effect\":\"Allow\",\"Action\":[\"s3:GetObject\"],\"Resource\":[\"arn:aws:s3:::s3-ldo-tst/*\"],\"Condition\":{\"StringEquals\":{\"aws:PrincipalTag/Team\":[\"web\"],\"s3:ResourceAccount\":[\"111122223333\"]}}}]}")
    error_message = "The statements should make one policy, with conditions of the same test in one block."
  }
}

# For an account with Default Host Management Configuration: a role that has nothing, and no warning.
run "session_manager_is_done_for_the_account" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { session_manager = false }
      }
    }
  }

  assert {
    condition     = length(aws_iam_role_policy.this) == 0 && aws_instance.this["ec2-ldo-euw2-tst-001"].iam_instance_profile == "ec2-ldo-euw2-tst-001"
    error_message = "The role should have no policy."
  }
}

run "refuses_policies_for_a_role_that_is_brought" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        iam_instance_profile   = "role-ldo-tst-web"
        role                   = { create = false, policy_arns = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"] }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_role_name_with_a_space" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { name = "web server" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_path_without_a_slash" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { path = "service" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_description_iam_does_not_take" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { description = "Runs the web server ✓" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_session_of_half_an_hour" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { max_session_duration = 1800 }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_policy_name_in_place_of_its_arn" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { policy_arns = ["CloudWatchAgentServerPolicy"] }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_boundary_that_is_not_a_policy" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { permissions_boundary = "arn:aws:iam::111122223333:role/boundary" }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_the_same_policy_twice" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { policy_arns = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy", "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"] }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_the_name_of_the_modules_own_policy" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { policies = { session-manager = jsonencode({ Version = "2012-10-17", Statement = [] }) } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_policy_that_is_not_json" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { policies = { read-settings = "arn:aws:iam::aws:policy/ReadOnlyAccess" } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_sid_with_a_hyphen" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { policy_statements = { read-objects = { actions = ["s3:GetObject"], resources = ["*"] } } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_an_effect_iam_does_not_have" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { policy_statements = { ReadObjects = { effect = "allow", actions = ["s3:GetObject"], resources = ["*"] } } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_statement_without_resources" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { policy_statements = { ReadObjects = { actions = ["s3:GetObject"] } } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_actions_and_not_actions" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { policy_statements = { ReadObjects = { actions = ["s3:GetObject"], not_actions = ["s3:PutObject"], resources = ["*"] } } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_a_condition_without_values" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { policy_statements = { ReadObjects = { actions = ["s3:GetObject"], resources = ["*"], conditions = [{ test = "StringEquals", variable = "s3:ResourceAccount", values = [] }] } } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_the_same_condition_twice" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { policy_statements = { ReadObjects = { actions = ["s3:GetObject"], resources = ["*"], conditions = [{ test = "StringEquals", variable = "s3:ResourceAccount", values = ["111122223333"] }, { test = "StringEquals", variable = "s3:resourceaccount", values = ["444455556666"] }] } } }
      }
    }
  }

  expect_failures = [var.instances]
}

run "refuses_two_roles_of_the_same_name" {
  command = plan

  variables {
    instances = {
      "ec2-ldo-euw2-tst-001" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { name = "role-ldo-tst-web" }
      }
      "ec2-ldo-euw2-tst-002" = {
        ami                    = "ami-0123456789abcdef0"
        instance_type          = "t4g.nano"
        subnet_id              = "subnet-0123456789abcdef0"
        vpc_security_group_ids = ["sg-0123456789abcdef0"]
        role                   = { name = "Role-LDO-tst-web" }
      }
    }
  }

  expect_failures = [var.instances]
}
