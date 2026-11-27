## Names follow Documentation/Standards/AWS-Naming-and-Tagging-Suffixes.md: <env>-<userDefinedString>-<suffix>
## (role for the role, profile for the instance profile), letters, digits and hyphens, case kept.
## An IAM role name is at most 64 characters and an instance profile name at most 128, from [\w+=,.@-] (no begin/end rule,
## case-insensitive uniqueness). The base is capped at 59 for the role and 120 for the profile so that "<base>-role" and
## "<base>-profile" fit. An inline policy name (at most 128 characters, same charset) is unique inside its role: it is its key as given.
## A custom name keeps the whole IAM charset (so an existing "AWSService_role" can be kept) and is cut, not trimmed.
locals {
  name-regex     = "/[^0-9A-Za-z-]/"
  iam-name-regex = "/[^0-9A-Za-z+=,._@-]/"
  env-compliant  = replace(var.env, local.name-regex, "")
  name-compliant = replace(var.userDefinedString, local.name-regex, "")
  base-name      = "${local.env-compliant}-${local.name-compliant}"

  # Truncate, then trim: the cut (or an empty env) can leave a leading/trailing hyphen.
  role-base    = trim(substr(local.base-name, 0, 59), "-")
  profile-base = trim(substr(local.base-name, 0, 120), "-")

  role-name-custom = substr(replace(try(var.iam_role.name, null) != null ? var.iam_role.name : "", local.iam-name-regex, ""), 0, 64)
  role-name        = local.role-name-custom != "" ? local.role-name-custom : trim("${local.role-base}-role", "-")

  profile-name-custom = substr(replace(try(var.iam_role.instance_profile.name, null) != null ? var.iam_role.instance_profile.name : "", local.iam-name-regex, ""), 0, 128)
  profile-name        = local.profile-name-custom != "" ? local.profile-name-custom : trim("${local.profile-base}-profile", "-")

  inline-policy-names = {
    for k, p in local.inline-policies : k => substr(replace(try(p.name, null) != null ? p.name : k, local.iam-name-regex, ""), 0, 128)
  }
}
