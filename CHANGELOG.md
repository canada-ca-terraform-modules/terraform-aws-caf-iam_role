# Changelog

All notable changes to this module are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
This file must be updated as part of every change to this module.

## [Unreleased]

### Changed

- The README, the tfvars example, the comments and the tests describe a generic appliance, with no product, design document or task named. No behaviour
  changes.
- The `object` output lists the attributes of the role without `managed_policy_arns` and `inline_policy`, which the provider deprecates: returning
  the whole resource made every plan of a caller warn "Value derived from a deprecated source". The attachments and inline policies have
  their own outputs (`policy_attachment_arns`, `inline_policy_names`).

### Fixed

- An inline policy whose statement names a value known only after the apply (the ARN of a bucket made in the same apply) failed the first
  plan with an unknown `for_each`: the map of `inline_policies` is now read with `lookup`, because `try` returns an unknown value when
  anything inside the map is unknown. The keys and names of the policies stay known, only the document is known after the apply (an
  appliance's configuration role). A test run with an unknown ARN covers it.
## [1.0.0]

### Added

- Initial release: one `aws_iam_role` per module instance, declared with a single `iam_role = each.value`, with its managed policy
  attachments, inline policies and instance profile. It splits out what `terraform-aws-caf-linux_virtual_machine` builds inline for
  its own role, so a role can stand alone: an appliance that reads its configuration from an object-store folder at boot is a typical consumer, and `terraform-aws-caf-ec2_instance` takes its profile through `instance_profile_names`.
- The trust policy is `assume_role_policy`, an object the module encodes or a JSON string as given; without it the role trusts
  `ec2.amazonaws.com`. A precondition requires a JSON document with a `Statement`.
- Managed policies: `enable_ssm` (AmazonSSMManagedInstanceCore, partition-aware), `managed_policy_arns` (name to ARN) and
  `managed_policy_keys` (keys of the new `policy_arns` lookup map, the shape of the `terraform-aws-caf-iam_policy` `arn` output).
  `permissions_boundary` is a literal ARN or, with `permissions_boundary_key`, a key of `policy_arns`.
- Inline policies: `inline_policies`, a map whose document is a literal `policy` (object or JSON string) or `statements` keyed by Sid,
  the same shape as `terraform-aws-caf-iam_policy`. `exclusive_managed_policies` and `exclusive_inline_policies` make the role the
  only owner of its attachments or inline policies (`aws_iam_role_policy_attachments_exclusive`, `aws_iam_role_policies_exclusive`).
- Instance profile: `instance_profile` (an empty object is enough) creates `aws_iam_instance_profile` holding the role, with
  `name`, `path` and `tags`.
- Names `<env>-<userDefinedString>-role` (at most 64 characters) and `<env>-<userDefinedString>-profile` (at most 128), letters, digits
  and hyphens with the case kept; the suffixes are in `Documentation/Standards/AWS-Naming-and-Tagging-Suffixes.md` (`role` was listed,
  `profile` is added with this module, the suffix `terraform-aws-caf-linux_virtual_machine` already used). A custom `name` keeps the
  IAM charset `[0-9A-Za-z+=,._@-]`. An inline policy is named by its key. Preconditions reject a missing or unknown policy key, a bad
  trust document, a path that does not begin and end with `/` or is over 512 characters, a repeated attachment key, and an inline
  policy with no document, a clashing or empty name, an effect other than `Allow` or `Deny`, or a statement with no resources.
- Provider `~> 6.68`, tested against `6.71.0`; `scripts/coverage_check.sh` reports full parity for the `aws_iam_role` prefix (five
  resources) and the `aws_iam_instance_profile` prefix. Excluded on purpose: the deprecated `inline_policy` block and
  `managed_policy_arns` argument of `aws_iam_role` (they fight the dedicated resources above) and `name_prefix` (the name is derived).
  Test runs cover each feature (present and absent), the appliance configuration role, the preconditions and the name limits.
