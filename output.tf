output "object" {
  description = "Returns the aws_iam_role attributes, without the deprecated managed_policy_arns and inline_policy (see policy_attachment_arns and inline_policy_names)"
  value = {
    arn                   = aws_iam_role.this.arn
    assume_role_policy    = aws_iam_role.this.assume_role_policy
    create_date           = aws_iam_role.this.create_date
    description           = aws_iam_role.this.description
    force_detach_policies = aws_iam_role.this.force_detach_policies
    id                    = aws_iam_role.this.id
    max_session_duration  = aws_iam_role.this.max_session_duration
    name                  = aws_iam_role.this.name
    name_prefix           = aws_iam_role.this.name_prefix
    path                  = aws_iam_role.this.path
    permissions_boundary  = aws_iam_role.this.permissions_boundary
    tags                  = aws_iam_role.this.tags
    tags_all              = aws_iam_role.this.tags_all
    unique_id             = aws_iam_role.this.unique_id
  }
}

output "id" {
  description = "Returns the ID of the IAM role (its name)"
  value       = aws_iam_role.this.id
}

output "arn" {
  description = "Returns the ARN of the IAM role"
  value       = aws_iam_role.this.arn
}

output "name" {
  description = "Returns the name of the IAM role"
  value       = aws_iam_role.this.name
}

output "unique_id" {
  description = "Returns the stable unique ID of the IAM role"
  value       = aws_iam_role.this.unique_id
}

output "instance_profile_name" {
  description = "Returns the name of the instance profile (null when none), e.g. for the instance_profile_names lookup of terraform-aws-caf-ec2_instance"
  value       = try(aws_iam_instance_profile.this["enabled"].name, null)
}

output "instance_profile_arn" {
  description = "Returns the ARN of the instance profile (null when none)"
  value       = try(aws_iam_instance_profile.this["enabled"].arn, null)
}

output "instance_profile_object" {
  description = "Returns the full aws_iam_instance_profile resource object (null when none)"
  value       = try(aws_iam_instance_profile.this["enabled"], null)
}

output "inline_policy_names" {
  description = "Returns the names of the inline policies, keyed by their key"
  value       = { for k, p in aws_iam_role_policy.this : k => p.name }
}

output "policy_attachment_arns" {
  description = "Returns the ARNs of the managed policies attached to the role, keyed by attachment key"
  value       = { for k, a in aws_iam_role_policy_attachment.this : k => a.policy_arn }
}
