## One IAM role. The trust policy is `assume_role_policy` (an object the module encodes, or a JSON string); without it the role
## trusts the EC2 service, the case of an instance profile. Policies and the instance profile are in their own files.
locals {
  trust-literal  = try(var.iam_role.assume_role_policy, null)
  trust-default  = { Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }] }
  trust-document = local.trust-literal != null ? try(tostring(local.trust-literal), jsonencode(local.trust-literal)) : jsonencode(local.trust-default)

  permissions-boundary = try(var.iam_role.permissions_boundary, null) != null ? var.iam_role.permissions_boundary : (try(var.iam_role.permissions_boundary_key, null) != null ? lookup(var.policy_arns, var.iam_role.permissions_boundary_key, null) : null)
  path-regex           = "^(/|/[!-~]+/)$"
}

resource "aws_iam_role" "this" {
  name                  = local.role-name
  assume_role_policy    = local.trust-document
  description           = try(var.iam_role.description, null)
  path                  = try(var.iam_role.path, null)
  max_session_duration  = try(var.iam_role.max_session_duration, null)
  permissions_boundary  = local.permissions-boundary
  force_detach_policies = try(var.iam_role.force_detach_policies, null)

  # Tags - Merging tags provided by ESLZ with tags provided by the user. Name is last so the naming standard wins.
  tags = merge(var.tags, try(var.iam_role.tags, {}), local.module_tag, { Name = local.role-name })

  lifecycle {
    precondition {
      condition     = can(jsondecode(local.trust-document).Statement)
      error_message = "iam_role.assume_role_policy must be a JSON policy document with a Statement (an object or a JSON string)."
    }
    precondition {
      condition     = try(var.iam_role.path, null) == null || (can(regex(local.path-regex, var.iam_role.path)) && length(var.iam_role.path) <= 512)
      error_message = "iam_role.path must begin and end with / and hold printable characters without spaces, at most 512."
    }
    precondition {
      condition     = alltrue([for k in try(var.iam_role.managed_policy_keys, []) : contains(keys(var.policy_arns), k)])
      error_message = "iam_role.managed_policy_keys must all be keys of policy_arns (known: ${join(", ", keys(var.policy_arns))})."
    }
    precondition {
      condition     = try(var.iam_role.permissions_boundary, null) != null || try(var.iam_role.permissions_boundary_key, null) == null || contains(keys(var.policy_arns), try(var.iam_role.permissions_boundary_key, ""))
      error_message = "iam_role.permissions_boundary_key must be a key of policy_arns (known: ${join(", ", keys(var.policy_arns))})."
    }
    precondition {
      condition     = alltrue([for k, p in try(var.iam_role.inline_policies, {}) : try(p.policy, null) != null || length(try(p.statements, {})) > 0])
      error_message = "Every iam_role.inline_policies entry needs a document: set policy (an object or a JSON string) or statements."
    }
    precondition {
      condition     = alltrue([for k, p in try(var.iam_role.inline_policies, {}) : alltrue([for sid in keys(try(p.statements, {})) : can(regex("^[0-9A-Za-z]+$", sid))])])
      error_message = "Every iam_role.inline_policies statements key becomes a Sid and may only hold letters and digits."
    }
    precondition {
      condition     = alltrue([for k, p in try(var.iam_role.inline_policies, {}) : alltrue([for s in values(try(p.statements, {})) : try(s.actions, null) != null || try(s.not_actions, null) != null])])
      error_message = "Every iam_role.inline_policies statement needs actions or not_actions."
    }
    precondition {
      condition     = alltrue([for k, p in try(var.iam_role.inline_policies, {}) : alltrue([for s in values(try(p.statements, {})) : try(s.resources, null) != null || try(s.not_resources, null) != null])])
      error_message = "Every iam_role.inline_policies statement needs resources or not_resources (an identity policy statement without one is rejected by IAM)."
    }
    precondition {
      condition     = alltrue([for k, p in try(var.iam_role.inline_policies, {}) : alltrue([for s in values(try(p.statements, {})) : contains(["Allow", "Deny"], try(s.effect, null) != null ? s.effect : "Allow")])])
      error_message = "Every iam_role.inline_policies statement effect must be exactly Allow or Deny (IAM is case-sensitive here)."
    }
    precondition {
      condition     = length(local.attachment-key-collisions) == 0
      error_message = "The managed policy attachment keys must be unique across enable_ssm (ssm), managed_policy_arns and managed_policy_keys; repeated: ${join(", ", local.attachment-key-collisions)}."
    }
    precondition {
      condition     = alltrue([for n in values(local.inline-policy-names) : n != ""]) && length(distinct(values(local.inline-policy-names))) == length(local.inline-policy-names)
      error_message = "Inline policy names (the key, or name) must be unique within the role, hold at least one of [0-9A-Za-z+=,.@_-] and be at most 128 characters."
    }
  }
}
