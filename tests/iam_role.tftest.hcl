# One run per feature, proving both presence (when configured) and absence (when not). The base object is the smallest valid
# role; the role of an appliance that reads its configuration from an object-store folder at boot is its own run.
# A rejection run breaks only the rule it names and sits beside an accepting run of the same fixture.

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

variables {
  env               = "Dev"
  userDefinedString = "myapp"
  tags              = { environment = "test" }
  policy_arns = {
    logging  = "arn:aws:iam::111111111111:policy/Dev-logging-policy"
    boundary = "arn:aws:iam::111111111111:policy/Dev-boundary-policy"
  }
  iam_role = {}
}

# ---------------------------------------------------------------------------
# the role alone: EC2 trust by default, and nothing else created
# ---------------------------------------------------------------------------
run "role_alone_has_the_ec2_trust_and_nothing_else" {
  command = plan

  assert {
    condition     = aws_iam_role.this.name == "Dev-myapp-role"
    error_message = "The role must be named <env>-<userDefinedString>-role"
  }
  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy) == { Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }] }
    error_message = "Without assume_role_policy the role must trust ec2.amazonaws.com"
  }
  assert {
    condition     = length(aws_iam_instance_profile.this) == 0 && length(aws_iam_role_policy_attachment.this) == 0 && length(aws_iam_role_policy.this) == 0
    error_message = "No profile, attachment or inline policy without their keys"
  }
  assert {
    condition     = length(aws_iam_role_policy_attachments_exclusive.this) == 0 && length(aws_iam_role_policies_exclusive.this) == 0
    error_message = "No exclusive resource without its key"
  }
  assert {
    condition     = output.instance_profile_name == null && output.instance_profile_arn == null
    error_message = "The profile outputs must be null without a profile"
  }
}

run "role_arguments_reach_the_role" {
  command = plan

  variables {
    iam_role = {
      description           = "Appliance role"
      path                  = "/appliance/"
      max_session_duration  = 7200
      force_detach_policies = true
      permissions_boundary  = "arn:aws:iam::111111111111:policy/literal-boundary"
      tags                  = { Name = "from-object", workload = "app" }
    }
  }

  assert {
    condition     = aws_iam_role.this.description == "Appliance role" && aws_iam_role.this.path == "/appliance/" && aws_iam_role.this.max_session_duration == 7200 && aws_iam_role.this.force_detach_policies == true
    error_message = "description, path, max_session_duration and force_detach_policies must reach the role"
  }
  assert {
    condition     = aws_iam_role.this.permissions_boundary == "arn:aws:iam::111111111111:policy/literal-boundary"
    error_message = "A literal permissions_boundary must reach the role"
  }
  assert {
    condition     = aws_iam_role.this.tags["Name"] == "Dev-myapp-role" && aws_iam_role.this.tags["workload"] == "app" && aws_iam_role.this.tags["environment"] == "test" && aws_iam_role.this.tags["module"] == "terraform-aws-caf-iam_role"
    error_message = "Tags merge the wrapper, the object and the module tag; the Name tag follows the naming standard"
  }
}

run "permissions_boundary_null_still_resolves_the_key" {
  command = plan

  variables {
    iam_role = { permissions_boundary = null, permissions_boundary_key = "boundary" }
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == "arn:aws:iam::111111111111:policy/Dev-boundary-policy"
    error_message = "An explicit null permissions_boundary must not hide permissions_boundary_key"
  }
}

run "permissions_boundary_null_without_key_is_no_boundary" {
  command = plan

  variables {
    iam_role = { permissions_boundary = null, permissions_boundary_key = null }
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == null
    error_message = "Two null boundary keys must set no boundary"
  }
}

run "permissions_boundary_by_key" {
  command = plan

  variables {
    iam_role = { permissions_boundary_key = "boundary" }
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == "arn:aws:iam::111111111111:policy/Dev-boundary-policy"
    error_message = "permissions_boundary_key must resolve through policy_arns"
  }
}

run "literal_permissions_boundary_wins_over_its_key" {
  command = plan

  variables {
    iam_role = { permissions_boundary_key = "boundary", permissions_boundary = "arn:aws:iam::111111111111:policy/literal-boundary" }
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == "arn:aws:iam::111111111111:policy/literal-boundary"
    error_message = "A literal permissions_boundary wins over the key"
  }
}

# ---------------------------------------------------------------------------
# trust policy: an object the module encodes, or a JSON string as given
# ---------------------------------------------------------------------------
run "trust_policy_as_an_object" {
  command = plan

  variables {
    iam_role = {
      assume_role_policy = {
        Version   = "2012-10-17"
        Statement = [{ Effect = "Allow", Principal = { Service = "vpc-flow-logs.amazonaws.com" }, Action = "sts:AssumeRole" }]
      }
    }
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Principal.Service == "vpc-flow-logs.amazonaws.com"
    error_message = "An object trust policy must be JSON encoded into the role"
  }
}

run "trust_policy_as_a_json_string" {
  command = plan

  variables {
    iam_role = {
      assume_role_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"Service\":\"ssm.amazonaws.com\"},\"Action\":\"sts:AssumeRole\"}]}"
    }
  }

  assert {
    condition     = aws_iam_role.this.assume_role_policy == "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"Service\":\"ssm.amazonaws.com\"},\"Action\":\"sts:AssumeRole\"}]}"
    error_message = "A JSON string trust policy must reach the role unchanged"
  }
}

# ---------------------------------------------------------------------------
# managed policy attachments: SSM core, by ARN, by key; and their exclusive owner
# ---------------------------------------------------------------------------
run "attachments_by_ssm_arn_and_key" {
  command = plan

  variables {
    iam_role = {
      enable_ssm          = true
      managed_policy_arns = { cwagent = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy" }
      managed_policy_keys = ["logging"]
    }
  }

  assert {
    condition     = { for k, a in aws_iam_role_policy_attachment.this : k => a.policy_arn } == { ssm = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore", cwagent = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy", logging = "arn:aws:iam::111111111111:policy/Dev-logging-policy" }
    error_message = "enable_ssm, managed_policy_arns and managed_policy_keys must each attach a policy, the key through policy_arns"
  }
  assert {
    condition     = alltrue([for a in aws_iam_role_policy_attachment.this : a.role == "Dev-myapp-role"])
    error_message = "Every attachment must target the role"
  }
  assert {
    condition     = length(aws_iam_role_policy_attachments_exclusive.this) == 0
    error_message = "Attachments alone must not make the role their exclusive owner"
  }
}

run "exclusive_attachments" {
  command = plan

  variables {
    iam_role = {
      enable_ssm                 = true
      managed_policy_keys        = ["logging"]
      exclusive_managed_policies = true
    }
  }

  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this["enabled"].role_name == "Dev-myapp-role"
    error_message = "The exclusive attachments resource must target the role"
  }
  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this["enabled"].policy_arns == toset(["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore", "arn:aws:iam::111111111111:policy/Dev-logging-policy"])
    error_message = "The exclusive attachments resource must list exactly the attached policies"
  }
}

run "exclusive_attachments_with_no_policy_removes_all" {
  command = plan

  variables {
    iam_role = { exclusive_managed_policies = true }
  }

  assert {
    condition     = length(aws_iam_role_policy_attachments_exclusive.this["enabled"].policy_arns) == 0
    error_message = "An exclusive owner with no policy lists none, so every attachment outside Terraform is detached"
  }
}

# ---------------------------------------------------------------------------
# inline policies: statements keyed by Sid, or a literal document; and their exclusive owner
# ---------------------------------------------------------------------------
run "inline_policy_from_statements" {
  command = plan

  variables {
    iam_role = {
      inline_policies = {
        read-bucket = {
          statements = {
            ReadObjects = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::bucket/folder/*"] }
            ListFolder  = { actions = ["s3:ListBucket"], resources = ["arn:aws:s3:::bucket"], conditions = { StringLike = { "s3:prefix" = ["folder/*"] } } }
            DenyDelete  = { effect = "Deny", not_actions = ["s3:Get*"], not_resources = ["arn:aws:s3:::other"] }
          }
        }
      }
    }
  }

  assert {
    condition     = aws_iam_role_policy.this["read-bucket"].name == "read-bucket" && aws_iam_role_policy.this["read-bucket"].role == "Dev-myapp-role"
    error_message = "The inline policy is named by its key and attached to the role"
  }
  assert {
    condition = jsondecode(aws_iam_role_policy.this["read-bucket"].policy) == {
      Version = "2012-10-17"
      Statement = [
        { Sid = "DenyDelete", Effect = "Deny", NotAction = ["s3:Get*"], NotResource = ["arn:aws:s3:::other"] },
        { Sid = "ListFolder", Effect = "Allow", Action = ["s3:ListBucket"], Resource = ["arn:aws:s3:::bucket"], Condition = { StringLike = { "s3:prefix" = ["folder/*"] } } },
        { Sid = "ReadObjects", Effect = "Allow", Action = ["s3:GetObject"], Resource = ["arn:aws:s3:::bucket/folder/*"] },
      ]
    }
    error_message = "Statements must render one statement per key, the key as Sid, effect defaulting to Allow"
  }
  assert {
    condition     = length(aws_iam_role_policies_exclusive.this) == 0
    error_message = "Inline policies alone must not make the role their exclusive owner"
  }
}

run "inline_policy_literal_document_and_custom_name" {
  command = plan

  variables {
    iam_role = {
      inline_policies = {
        as-object = {
          name   = "Custom_Name+1"
          policy = { Version = "2012-10-17", Statement = [{ Effect = "Allow", Action = "s3:ListAllMyBuckets", Resource = "*" }] }
        }
        as-string = {
          policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"s3:ListAllMyBuckets\",\"Resource\":\"*\"}]}"
          statements = {
            Ignored = { actions = ["s3:*"], resources = ["*"] }
          }
        }
      }
    }
  }

  assert {
    condition     = aws_iam_role_policy.this["as-object"].name == "Custom_Name+1" && jsondecode(aws_iam_role_policy.this["as-object"].policy).Statement[0].Action == "s3:ListAllMyBuckets"
    error_message = "A literal object document is encoded and a custom name keeps its allowed characters"
  }
  assert {
    condition     = aws_iam_role_policy.this["as-string"].name == "as-string" && !strcontains(aws_iam_role_policy.this["as-string"].policy, "Ignored")
    error_message = "A literal JSON string document wins over statements and reaches the policy as given"
  }
}

run "exclusive_inline_policies" {
  command = plan

  variables {
    iam_role = {
      inline_policies = {
        first  = { policy = { Version = "2012-10-17", Statement = [{ Effect = "Allow", Action = "s3:ListAllMyBuckets", Resource = "*" }] } }
        second = { name = "Second-Name", statements = { One = { actions = ["s3:ListAllMyBuckets"], resources = ["*"] } } }
      }
      exclusive_inline_policies = true
    }
  }

  assert {
    condition     = aws_iam_role_policies_exclusive.this["enabled"].role_name == "Dev-myapp-role" && aws_iam_role_policies_exclusive.this["enabled"].policy_names == toset(["first", "Second-Name"])
    error_message = "The exclusive inline resource must list exactly the inline policy names of the role"
  }
}

# ---------------------------------------------------------------------------
# instance profile
# ---------------------------------------------------------------------------
run "instance_profile_present" {
  command = plan

  variables {
    iam_role = {
      instance_profile = { path = "/appliance/", tags = { Name = "from-object", workload = "app" } }
    }
  }

  assert {
    condition     = aws_iam_instance_profile.this["enabled"].name == "Dev-myapp-profile" && aws_iam_instance_profile.this["enabled"].role == "Dev-myapp-role" && aws_iam_instance_profile.this["enabled"].path == "/appliance/"
    error_message = "The profile must be named <env>-<userDefinedString>-profile, hold the role and carry its path"
  }
  assert {
    condition     = aws_iam_instance_profile.this["enabled"].tags["Name"] == "Dev-myapp-profile" && aws_iam_instance_profile.this["enabled"].tags["workload"] == "app" && aws_iam_instance_profile.this["enabled"].tags["environment"] == "test"
    error_message = "Profile tags merge the wrapper and the profile's own tags; the Name tag follows the naming standard"
  }
}

run "instance_profile_empty_object_is_enough" {
  command = plan

  variables {
    iam_role = { instance_profile = {} }
  }

  assert {
    condition     = length(aws_iam_instance_profile.this) == 1
    error_message = "An empty instance_profile object must still create the profile"
  }
}

run "instance_profile_null_means_absent" {
  command = plan

  variables {
    iam_role = { instance_profile = null }
  }

  assert {
    condition     = length(aws_iam_instance_profile.this) == 0
    error_message = "A null instance_profile must create no profile"
  }
}

# ---------------------------------------------------------------------------
# the appliance configuration role: SSM core, read of its own configuration folder, EC2 trust, instance profile
# ---------------------------------------------------------------------------
run "appliance_config_role_is_expressible" {
  command = plan

  variables {
    userDefinedString = "app-1a"
    iam_role = {
      enable_ssm = true
      inline_policies = {
        config = {
          statements = {
            ConfigRead = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::g3cg-config/app-1a/*"] }
            ConfigList = { actions = ["s3:ListBucket"], resources = ["arn:aws:s3:::g3cg-config"], conditions = { StringLike = { "s3:prefix" = ["app-1a/*"] } } }
          }
        }
      }
      instance_profile = {}
    }
  }

  assert {
    condition     = aws_iam_role.this.name == "Dev-app-1a-role" && aws_iam_instance_profile.this["enabled"].name == "Dev-app-1a-profile" && output.instance_profile_name == "Dev-app-1a-profile"
    error_message = "The appliance role and profile must carry the key as userDefinedString, and the profile name is an output for ec2_instance's instance_profile_names"
  }
  assert {
    condition     = aws_iam_role_policy_attachment.this["ssm"].policy_arn == "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
    error_message = "The role must carry the SSM core policy"
  }
  assert {
    condition     = [for s in jsondecode(aws_iam_role_policy.this["config"].policy).Statement : s.Action[0]] == ["s3:ListBucket", "s3:GetObject"] && jsondecode(aws_iam_role_policy.this["config"].policy).Statement[1].Resource == ["arn:aws:s3:::g3cg-config/app-1a/*"]
    error_message = "The inline policy must grant s3:GetObject on the appliance's own folder and s3:ListBucket on the bucket"
  }
  assert {
    condition     = length(aws_iam_role_policy.this) == 1 && jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Principal.Service == "ec2.amazonaws.com"
    error_message = "Only the config inline policy exists and ec2.amazonaws.com assumes the role"
  }
}

# ---------------------------------------------------------------------------
# preconditions: each rejection run breaks one rule and sits beside an accepting run of the same fixture
# ---------------------------------------------------------------------------
run "managed_policy_key_known_is_accepted" {
  command = plan

  variables {
    iam_role = { managed_policy_keys = ["logging"] }
  }
}

run "managed_policy_key_unknown_is_rejected" {
  command = plan

  variables {
    iam_role = { managed_policy_keys = ["missing"] }
  }

  expect_failures = [aws_iam_role.this]
}

run "permissions_boundary_key_unknown_is_rejected" {
  command = plan

  variables {
    iam_role = { permissions_boundary_key = "missing" }
  }

  expect_failures = [aws_iam_role.this]
}

run "trust_policy_valid_is_accepted" {
  command = plan

  variables {
    iam_role = { assume_role_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"Service\":\"ec2.amazonaws.com\"},\"Action\":\"sts:AssumeRole\"}]}" }
  }
}

run "trust_policy_not_json_is_rejected" {
  command = plan

  variables {
    iam_role = { assume_role_policy = "not json" }
  }

  expect_failures = [aws_iam_role.this]
}

run "trust_policy_without_statement_is_rejected" {
  command = plan

  variables {
    iam_role = { assume_role_policy = { Version = "2012-10-17" } }
  }

  expect_failures = [aws_iam_role.this]
}

run "path_valid_is_accepted" {
  command = plan

  variables {
    iam_role = { path = "/a/b/", instance_profile = { path = "/" } }
  }
}

run "role_path_without_slashes_is_rejected" {
  command = plan

  variables {
    iam_role = { path = "appliance" }
  }

  expect_failures = [aws_iam_role.this]
}

run "instance_profile_path_with_a_space_is_rejected" {
  command = plan

  variables {
    iam_role = { instance_profile = { path = "/fire wall/" } }
  }

  expect_failures = [aws_iam_instance_profile.this]
}

run "inline_policy_with_a_document_is_accepted" {
  command = plan

  variables {
    iam_role = { inline_policies = { one = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } } }
  }
}

run "inline_policy_without_a_document_is_rejected" {
  command = plan

  variables {
    iam_role = { inline_policies = { one = { name = "empty" } } }
  }

  expect_failures = [aws_iam_role.this]
}

run "inline_policy_statement_key_must_be_letters_and_digits" {
  command = plan

  variables {
    iam_role = { inline_policies = { one = { statements = { "Read-1" = { actions = ["s3:GetObject"], resources = ["*"] } } } } }
  }

  expect_failures = [aws_iam_role.this]
}

run "inline_policy_statement_without_actions_is_rejected" {
  command = plan

  variables {
    iam_role = { inline_policies = { one = { statements = { Read = { resources = ["*"] } } } } }
  }

  expect_failures = [aws_iam_role.this]
}

run "inline_policy_names_must_be_unique" {
  command = plan

  variables {
    iam_role = {
      inline_policies = {
        one = { name = "same", statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } }
        two = { name = "same", statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } }
      }
    }
  }

  expect_failures = [aws_iam_role.this]
}

run "inline_policy_names_distinct_are_accepted" {
  command = plan

  variables {
    iam_role = {
      inline_policies = {
        one = { name = "same", statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } }
        two = { name = "other", statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } }
      }
    }
  }
}

run "role_path_of_512_characters_is_accepted" {
  command = plan

  variables {
    iam_role = { path = "/${join("", [for i in range(510) : "a"])}/", instance_profile = { path = "/${join("", [for i in range(510) : "a"])}/" } }
  }
}

run "role_path_over_512_characters_is_rejected" {
  command = plan

  variables {
    iam_role = { path = "/${join("", [for i in range(511) : "a"])}/" }
  }

  expect_failures = [aws_iam_role.this]
}

run "instance_profile_path_over_512_characters_is_rejected" {
  command = plan

  variables {
    iam_role = { instance_profile = { path = "/${join("", [for i in range(511) : "a"])}/" } }
  }

  expect_failures = [aws_iam_instance_profile.this]
}

run "inline_policy_name_with_an_allowed_character_is_accepted" {
  command = plan

  variables {
    iam_role = { inline_policies = { "!_" = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } } }
  }

  assert {
    condition     = aws_iam_role_policy.this["!_"].name == "_"
    error_message = "A key keeping one allowed character names the policy with it"
  }
}

run "inline_policy_name_stripped_to_nothing_is_rejected" {
  command = plan

  variables {
    iam_role = { inline_policies = { "!!" = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } } }
  }

  expect_failures = [aws_iam_role.this]
}

run "inline_policy_statement_effect_deny_is_accepted" {
  command = plan

  variables {
    iam_role = { inline_policies = { one = { statements = { Read = { effect = "Deny", actions = ["s3:GetObject"], resources = ["*"] } } } } }
  }
}

run "inline_policy_statement_effect_in_the_wrong_case_is_rejected" {
  command = plan

  variables {
    iam_role = { inline_policies = { one = { statements = { Read = { effect = "allow", actions = ["s3:GetObject"], resources = ["*"] } } } } }
  }

  expect_failures = [aws_iam_role.this]
}

run "inline_policy_statement_effect_unknown_is_rejected" {
  command = plan

  variables {
    iam_role = { inline_policies = { one = { statements = { Read = { effect = "Permit", actions = ["s3:GetObject"], resources = ["*"] } } } } }
  }

  expect_failures = [aws_iam_role.this]
}

run "inline_policy_statement_with_not_resources_is_accepted" {
  command = plan

  variables {
    iam_role = { inline_policies = { one = { statements = { Read = { actions = ["s3:GetObject"], not_resources = ["arn:aws:s3:::other"] } } } } }
  }
}

run "inline_policy_statement_without_resources_is_rejected" {
  command = plan

  variables {
    iam_role = { inline_policies = { one = { statements = { Read = { actions = ["s3:GetObject"] } } } } }
  }

  expect_failures = [aws_iam_role.this]
}

run "attachment_keys_distinct_are_accepted" {
  command = plan

  variables {
    iam_role = {
      enable_ssm          = true
      managed_policy_arns = { logging = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy" }
      managed_policy_keys = ["boundary"]
    }
  }
}

run "attachment_key_ssm_repeated_in_managed_policy_arns_is_rejected" {
  command = plan

  variables {
    iam_role = {
      enable_ssm          = true
      managed_policy_arns = { ssm = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy" }
    }
  }

  expect_failures = [aws_iam_role.this]
}

run "attachment_key_repeated_between_arns_and_keys_is_rejected" {
  command = plan

  variables {
    iam_role = {
      managed_policy_arns = { logging = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy" }
      managed_policy_keys = ["logging"]
    }
  }

  expect_failures = [aws_iam_role.this]
}

run "attachment_key_repeated_inside_managed_policy_keys_is_rejected" {
  command = plan

  variables {
    iam_role = { managed_policy_keys = ["logging", "logging"] }
  }

  expect_failures = [aws_iam_role.this]
}
