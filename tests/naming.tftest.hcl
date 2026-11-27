# Naming: role <env>-<userDefinedString>-role (at most 64 characters), instance profile <env>-<userDefinedString>-profile (at most 128),
# both from [0-9A-Za-z-] with the case kept; IAM has no begin/end rule beyond the hyphen the cut or an empty env can leave. The role base is
# cut at 59 and the profile base at 120 so the suffix fits. A custom name keeps the IAM charset [0-9A-Za-z+=,._@-] and is cut at the limit.
# An inline policy is named by its key (or name), at most 128 characters. The runs below are the boundaries: the minimum, the cap and
# one below it for the role and the profile, a cut landing on a hyphen, an empty env, and custom names (stripped, capped, null, empty).

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

variables {
  env               = "Dev"
  userDefinedString = "myapp"
  tags              = { environment = "test" }
  iam_role = {
    instance_profile = {}
  }
}

run "naming_convention" {
  command = plan

  assert {
    condition     = aws_iam_role.this.name == "Dev-myapp-role" && aws_iam_instance_profile.this["enabled"].name == "Dev-myapp-profile"
    error_message = "Names must default to <env>-<userDefinedString>-role and -profile and keep their case"
  }
  assert {
    condition     = output.name == "Dev-myapp-role" && output.instance_profile_name == "Dev-myapp-profile"
    error_message = "The name outputs must be the resource names"
  }
}

run "naming_convention_minimum_length" {
  command = plan

  variables {
    env               = "a"
    userDefinedString = "b"
  }

  assert {
    condition     = aws_iam_role.this.name == "a-b-role" && aws_iam_instance_profile.this["enabled"].name == "a-b-profile"
    error_message = "A one-character env and userDefinedString must still produce names"
  }
}

run "naming_convention_strips_disallowed_characters" {
  command = plan

  variables {
    env               = "G3Pg"
    userDefinedString = "Main app_1!"
  }

  assert {
    condition     = aws_iam_role.this.name == "G3Pg-Mainapp1-role" && aws_iam_instance_profile.this["enabled"].name == "G3Pg-Mainapp1-profile"
    error_message = "Characters outside letters, digits and hyphens must be stripped from the derived names"
  }
}

run "naming_convention_maximum_length" {
  command = plan

  variables {
    userDefinedString = join("", [for i in range(300) : "x"])
  }

  assert {
    condition     = length(aws_iam_role.this.name) == 64 && endswith(aws_iam_role.this.name, "-role")
    error_message = "The role name must be cut to exactly 64 characters and keep its suffix"
  }
  assert {
    condition     = length(aws_iam_instance_profile.this["enabled"].name) == 128 && endswith(aws_iam_instance_profile.this["enabled"].name, "-profile")
    error_message = "The profile name must be cut to exactly 128 characters and keep its suffix"
  }
}

run "naming_convention_role_truncation_boundary" {
  command = plan

  # "Dev-" is 4 characters: 55 characters of name fill the 59-character base exactly (64 with the suffix), 54 leave one free.
  variables {
    userDefinedString = join("", [for i in range(55) : "x"])
  }

  assert {
    condition     = length(aws_iam_role.this.name) == 64
    error_message = "A base that fills the cap exactly must give a 64-character role name"
  }
}

run "naming_convention_role_one_below_the_boundary" {
  command = plan

  variables {
    userDefinedString = join("", [for i in range(54) : "x"])
  }

  assert {
    condition     = length(aws_iam_role.this.name) == 63
    error_message = "A base one below the cap must give a 63-character role name"
  }
}

run "naming_convention_profile_truncation_boundary" {
  command = plan

  # 116 characters of name fill the 120-character base exactly (128 with the suffix), 115 leave one free.
  variables {
    userDefinedString = join("", [for i in range(116) : "x"])
  }

  assert {
    condition     = length(aws_iam_instance_profile.this["enabled"].name) == 128
    error_message = "A base that fills the cap exactly must give a 128-character profile name"
  }
}

run "naming_convention_profile_one_below_the_boundary" {
  command = plan

  variables {
    userDefinedString = join("", [for i in range(115) : "x"])
  }

  assert {
    condition     = length(aws_iam_instance_profile.this["enabled"].name) == 127
    error_message = "A base one below the cap must give a 127-character profile name"
  }
}

run "naming_convention_role_cut_landing_on_a_hyphen" {
  command = plan

  # The base is "Dev-" + 54 x + "-" + "yyyy": the 59-character cut ends on the hyphen at position 59, which is trimmed (63 characters).
  variables {
    userDefinedString = "${join("", [for i in range(54) : "x"])}-yyyy"
  }

  assert {
    condition     = !strcontains(aws_iam_role.this.name, "--") && length(aws_iam_role.this.name) == 63 && endswith(aws_iam_role.this.name, "x-role")
    error_message = "A hyphen left at the end of the cut must be trimmed before the suffix, not doubled"
  }
}

run "naming_convention_profile_cut_landing_on_a_hyphen" {
  command = plan

  # The base is "Dev-" + 115 x + "-" + "yyyy": the 120-character cut ends on the hyphen at position 120, which is trimmed (127 characters).
  variables {
    userDefinedString = "${join("", [for i in range(115) : "x"])}-yyyy"
  }

  assert {
    condition     = !strcontains(aws_iam_instance_profile.this["enabled"].name, "--") && length(aws_iam_instance_profile.this["enabled"].name) == 127
    error_message = "A hyphen left at the end of the cut must be trimmed before the suffix, not doubled"
  }
}

run "naming_convention_empty_env_and_name" {
  command = plan

  variables {
    env               = "-"
    userDefinedString = "!"
  }

  assert {
    condition     = aws_iam_role.this.name == "role" && aws_iam_instance_profile.this["enabled"].name == "profile"
    error_message = "A base that sanitizes to nothing must not leave a leading hyphen"
  }
}

run "naming_custom_name_override" {
  command = plan

  variables {
    iam_role = {
      name             = "G3Cg-Security_app+vm=1,a.b@c!"
      instance_profile = { name = "G3Cg-Security_pa profile!" }
    }
  }

  assert {
    condition     = aws_iam_role.this.name == "G3Cg-Security_app+vm=1,a.b@c" && aws_iam_instance_profile.this["enabled"].name == "G3Cg-Security_paprofile"
    error_message = "A custom name replaces the derived one with its case and its IAM characters kept and the others stripped"
  }
  assert {
    condition     = aws_iam_role.this.tags["Name"] == aws_iam_role.this.name
    error_message = "The Name tag must follow the role name"
  }
}

run "naming_custom_name_is_capped" {
  command = plan

  variables {
    iam_role = {
      name             = join("", [for i in range(100) : "z"])
      instance_profile = { name = join("", [for i in range(200) : "z"]) }
    }
  }

  assert {
    condition     = length(aws_iam_role.this.name) == 64 && length(aws_iam_instance_profile.this["enabled"].name) == 128
    error_message = "A custom name is cut at the IAM limit of its resource"
  }
}

run "naming_custom_name_null_falls_back_to_the_derived_name" {
  command = plan

  variables {
    iam_role = {
      name             = null
      instance_profile = { name = null }
    }
  }

  assert {
    condition     = aws_iam_role.this.name == "Dev-myapp-role" && aws_iam_instance_profile.this["enabled"].name == "Dev-myapp-profile"
    error_message = "A null name must give the derived name"
  }
}

run "naming_custom_name_stripped_to_nothing_falls_back_to_the_derived_name" {
  command = plan

  variables {
    iam_role = { name = "!!! " }
  }

  assert {
    condition     = aws_iam_role.this.name == "Dev-myapp-role"
    error_message = "A custom name with no allowed character must give the derived name"
  }
}

run "naming_inline_policy_name_is_the_key_or_the_custom_name_capped_at_128" {
  command = plan

  variables {
    iam_role = {
      inline_policies = {
        config-read   = { policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"s3:ListAllMyBuckets\",\"Resource\":\"*\"}]}" }
        "with space!" = { policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"s3:ListAllMyBuckets\",\"Resource\":\"*\"}]}" }
        long          = { name = join("", [for i in range(200) : "z"]), policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"s3:ListAllMyBuckets\",\"Resource\":\"*\"}]}" }
      }
    }
  }

  assert {
    condition     = aws_iam_role_policy.this["config-read"].name == "config-read" && aws_iam_role_policy.this["with space!"].name == "withspace"
    error_message = "An inline policy is named by its key, characters outside the IAM set stripped"
  }
  assert {
    condition     = length(aws_iam_role_policy.this["long"].name) == 128
    error_message = "An inline policy name is cut at 128 characters"
  }
}

run "name_tag_follows_the_naming_standard_not_the_object_tags" {
  command = plan

  variables {
    tags = { Name = "from-wrapper", environment = "test" }
    iam_role = {
      tags             = { Name = "from-object", workload = "app" }
      instance_profile = {}
    }
  }

  assert {
    condition     = aws_iam_role.this.tags["Name"] == "Dev-myapp-role" && aws_iam_instance_profile.this["enabled"].tags["Name"] == "Dev-myapp-profile"
    error_message = "The Name tag follows the naming standard on the role and the profile"
  }
}
