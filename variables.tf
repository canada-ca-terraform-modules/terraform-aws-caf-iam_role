variable "tags" {
  description = "Tags applied to the role and the instance profile (merged with iam_role.tags)"
  type        = map(string)
  default     = {}
}

variable "env" {
  description = "(Required) env value used in name generation"
  type        = string
}

variable "userDefinedString" {
  description = "(Required) UserDefinedString part of the names of the IAM role and instance profile"
  type        = string
}

variable "policy_arns" {
  description = "Optional map of policy key to its ARN. Resolves iam_role.managed_policy_keys and iam_role.permissions_boundary_key. e.g. { for k, v in module.iam_policy : k => v.arn }"
  type        = map(string)
  default     = {}
}

variable "iam_role" {
  description = "(Required) Object describing the IAM role, its policies and its instance profile (see TFVars Parameters in the README). Optional `name` key overrides the auto-derived \"<env>-<userDefinedString>-role\" name."
  type        = any
  default     = {}
}
