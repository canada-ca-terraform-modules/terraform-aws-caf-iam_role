terraform {
  required_version = ">= 1.9"
}

variable "iam_roles" {
  description = "IAM roles to deploy, keyed by name"
  type        = any
  default     = {}
}

variable "policy_arns" {
  description = "Map of IAM policy config-name to its ARN, e.g. { for k, v in module.iam_policy : k => v.arn }. A role picks them with managed_policy_keys and permissions_boundary_key."
  type        = map(string)
  default     = {}
}

module "iam_role" {
  source   = "github.com/canada-ca-terraform-modules/terraform-aws-caf-iam_role.git?ref=v1.0.0"
  for_each = var.iam_roles

  userDefinedString = each.key
  env               = var.env
  policy_arns       = var.policy_arns
  iam_role          = each.value
  tags              = var.tags
}
