## Test harness for unknown_policy_resources.tftest.hcl: the role module with an inline policy naming a resource ARN known only after the
## apply, as a caller does with the bucket holding an appliance's configuration. Not a deployable module.
terraform {
  required_version = ">= 1.9"
}

variable "env" {
  type = string
}

# Its id is unknown until the apply, like the ARN of a bucket that does not exist yet.
resource "terraform_data" "bucket" {}

module "iam_role" {
  source = "../.."

  env               = var.env
  userDefinedString = "app-1a"
  iam_role = {
    inline_policies = {
      config = {
        statements = {
          ConfigRead = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${terraform_data.bucket.id}/app-1a/*"] }
        }
      }
    }
  }
}

output "inline_policy_names" {
  value = module.iam_role.inline_policy_names
}
