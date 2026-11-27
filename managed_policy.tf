## Managed policies attached to the role: the SSM core policy (`enable_ssm`), policies by ARN and policies by key of `policy_arns`.
## The policies themselves belong to terraform-aws-caf-iam_policy (or AWS). `exclusive_managed_policies` makes the role the only owner
## of its attachments: any policy attached outside Terraform is detached.
data "aws_partition" "current" {}

locals {
  attachment-keys = concat(
    try(var.iam_role.enable_ssm, false) ? ["ssm"] : [],
    keys(try(var.iam_role.managed_policy_arns, {})),
    try(var.iam_role.managed_policy_keys, [])
  )
  attachment-key-collisions = [for k in distinct(local.attachment-keys) : k if length([for x in local.attachment-keys : x if x == k]) > 1]

  policy-attachments = merge(
    try(var.iam_role.enable_ssm, false) ? {
      ssm = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
    } : {},
    try(var.iam_role.managed_policy_arns, {}),
    { for k in distinct(try(var.iam_role.managed_policy_keys, [])) : k => lookup(var.policy_arns, k, null) }
  )
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = local.policy-attachments

  role       = aws_iam_role.this.name
  policy_arn = each.value
}

resource "aws_iam_role_policy_attachments_exclusive" "this" {
  for_each = try(var.iam_role.exclusive_managed_policies, false) ? { enabled = true } : {}

  role_name   = aws_iam_role.this.name
  policy_arns = toset([for a in aws_iam_role_policy_attachment.this : a.policy_arn])
}
