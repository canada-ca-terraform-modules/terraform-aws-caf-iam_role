## The instance profile, created when `instance_profile` is set (an empty object is enough). It holds the role.
resource "aws_iam_instance_profile" "this" {
  for_each = try(var.iam_role.instance_profile, null) != null ? { enabled = true } : {}

  name = local.profile-name
  role = aws_iam_role.this.name
  path = try(var.iam_role.instance_profile.path, null)

  tags = merge(var.tags, try(var.iam_role.instance_profile.tags, {}), local.module_tag, { Name = local.profile-name })

  lifecycle {
    precondition {
      condition     = try(var.iam_role.instance_profile.path, null) == null || (can(regex(local.path-regex, var.iam_role.instance_profile.path)) && length(var.iam_role.instance_profile.path) <= 512)
      error_message = "iam_role.instance_profile.path must begin and end with / and hold printable characters without spaces, at most 512."
    }
  }
}
