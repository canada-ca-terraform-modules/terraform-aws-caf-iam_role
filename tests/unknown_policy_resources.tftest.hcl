# An inline policy that names a resource ARN known only after the apply is planned, and keeps its name: the plan must not fail with an
# unknown for_each (a caller grants a role read access to a bucket it makes in the same apply).

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

run "an_inline_policy_with_an_arn_unknown_until_apply_is_planned" {
  command = plan

  module {
    source = "./tests/wiring"
  }

  variables {
    env = "G3Pg"
  }

  assert {
    condition     = output.inline_policy_names == { config = "config" }
    error_message = "The inline policy must be planned under its own name, whatever the ARN in its statement"
  }
}
