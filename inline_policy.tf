## Inline policies, a map keyed by name. Each document is the literal `policy` (object or JSON string) or is built from `statements`,
## a map keyed by Sid so that config never assumes a single statement (the shape of terraform-aws-caf-iam_policy).
## `exclusive_inline_policies` makes the role the only owner of its inline policies: any created outside Terraform is deleted.
## The map is read with lookup, not try: try returns an unknown value when anything inside the map is unknown (the ARN of a bucket made in
## the same apply), and for_each cannot take an unknown map, although its keys are known.
locals {
  inline-policies = lookup(var.iam_role, "inline_policies", {})

  inline-statements = {
    for k, p in local.inline-policies : k => [
      for sid, s in try(p.statements, {}) : merge(
        { Sid = sid, Effect = try(s.effect, null) != null ? s.effect : "Allow" },
        try(s.actions, null) != null ? { Action = s.actions } : {},
        try(s.not_actions, null) != null ? { NotAction = s.not_actions } : {},
        try(s.resources, null) != null ? { Resource = s.resources } : {},
        try(s.not_resources, null) != null ? { NotResource = s.not_resources } : {},
        try(s.conditions, null) != null ? { Condition = s.conditions } : {},
      )
    ]
  }

  inline-documents = {
    for k, p in local.inline-policies : k => try(p.policy, null) != null ? try(tostring(p.policy), jsonencode(p.policy)) : jsonencode({ Version = "2012-10-17", Statement = local.inline-statements[k] })
  }
}

resource "aws_iam_role_policy" "this" {
  for_each = local.inline-policies

  name   = local.inline-policy-names[each.key]
  role   = aws_iam_role.this.name
  policy = local.inline-documents[each.key]
}

resource "aws_iam_role_policies_exclusive" "this" {
  for_each = try(var.iam_role.exclusive_inline_policies, false) ? { enabled = true } : {}

  role_name    = aws_iam_role.this.name
  policy_names = toset([for p in aws_iam_role_policy.this : p.name])
}
