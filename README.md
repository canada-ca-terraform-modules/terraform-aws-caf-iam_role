# terraform-aws-caf-iam_role

CAF-compliant Terraform module for one IAM role per module instance, with its managed policy attachments, inline policies and instance profile. Aligned with aws provider `~> 6.68` (tested against `6.71.0`): every `aws_iam_role*` and `aws_iam_instance_profile*` resource of the schema is reachable through the single `iam_role` object.

It duplicates the pattern of `terraform-aws-caf-linux_virtual_machine`, which builds a role, its profile and its attachments inline, so a role can have its own lifecycle; that module is not changed and keeps its own inline role. A typical consumer is an appliance that reads its configuration from an object-store folder at boot, whose instance profile `terraform-aws-caf-ec2_instance` takes through its `instance_profile_names` lookup map.

## Scope

| Always created | Created when the key is set |
| --- | --- |
| `aws_iam_role` | `aws_iam_role_policy_attachment` (`enable_ssm`, `managed_policy_arns`, `managed_policy_keys`), `aws_iam_role_policy_attachments_exclusive` (`exclusive_managed_policies`), `aws_iam_role_policy` (`inline_policies`), `aws_iam_role_policies_exclusive` (`exclusive_inline_policies`), `aws_iam_instance_profile` (`instance_profile`) |

`scripts/coverage_check.sh hashicorp/aws 6.71.0 aws_iam_role .` and `... aws_iam_instance_profile .` both report full parity (five and one resources).

Left out on purpose:

- `aws_iam_role` argument `inline_policy` (block) and `managed_policy_arns` (argument): the provider deprecates both in favour of the dedicated resources the module uses, and keeping them beside `aws_iam_role_policy` and `aws_iam_role_policy_attachment` makes the role fight its own policies. Use `inline_policies` and the managed policy keys instead, with the `exclusive_*` keys for the exclusive behaviour they used to give. The `object` output carries the deprecated attribute and the plan shows a harmless "Value derived from a deprecated source" warning.
- `aws_iam_role` argument `name_prefix`: the name is derived (`<env>-<userDefinedString>-role`) or given with `name`.
- Resources that do not share the prefix, each with an owner of its own (`caf-conventions.md`, Scope boundaries for related-but-different-prefix resources): `aws_iam_policy` belongs to `terraform-aws-caf-iam_policy`, and the role attaches its policies by ARN or by key of `policy_arns`; `aws_iam_policy_attachment` takes exclusive ownership of a policy across roles and conflicts with the per-role attachment here; `aws_iam_service_linked_role`, `aws_iam_openid_connect_provider`, `aws_iam_saml_provider`, `aws_iam_user*`, `aws_iam_group*` are not roles and stay out; `aws_iam_instance_profile` is in because it holds the role.

## Usage

### ESLZ module block (`ESLZ/iam_role.tf`)

```hcl
module "iam_role" {
  source   = "github.com/canada-ca-terraform-modules/terraform-aws-caf-iam_role.git?ref=v1.0.0"
  for_each = var.iam_roles

  userDefinedString = each.key
  env               = var.env
  policy_arns       = var.policy_arns
  iam_role          = each.value
  tags              = var.tags
}
```

Config is always a map keyed by name. See [`ESLZ/iam_role.tfvars`](ESLZ/iam_role.tfvars) for the full set of `iam_role` object parameters.

The `policy_arns` lookup map resolves `managed_policy_keys` and `permissions_boundary_key` inside the module. Pass it straight from the modules that own the policies:

```hcl
policy_arns = { for k, v in module.iam_policy : k => v.arn }
```

A literal ARN (`managed_policy_arns`, `permissions_boundary`) stays available for a policy outside the composition (an AWS-managed one, for example). A key missing from the map fails the plan with a message naming the key. An instance gets the profile through `terraform-aws-caf-ec2_instance`:

```hcl
instance_profile_names = { for k, v in module.iam_role : k => v.instance_profile_name }
```

### Appliance configuration role

The SSM core policy, read access to its own configuration folder of a bucket, the EC2 trust (the default) and an instance profile:

```hcl
iam_roles = {
  app-1a = {
    enable_ssm = true
    inline_policies = {
      config = {
        statements = {
          ConfigRead = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::g3cg-config/app-1a/*"] }
          ConfigList = { actions = ["s3:ListBucket"], resources = ["arn:aws:s3:::g3cg-config"], conditions = { StringLike = { "s3:prefix" = ["app-1a/*"] } } }
        }
      }
    }
    instance_profile = {}
  }
}
```

The role is `<env>-app-1a-role` and the profile `<env>-app-1a-profile`. The inline policy and the test of this role (`tests/iam_role.tftest.hcl`, `appliance_config_role_is_expressible`) prove the shape at plan time with a mocked provider; whether the appliance needs more than these two actions is for its first apply to show.

## Trust policy

`assume_role_policy` is a JSON string (used as given) or an object (encoded with `jsonencode`). Without it the role trusts the EC2 service principal (`ec2.amazonaws.com`) for `sts:AssumeRole`, which is what an instance profile needs. A caller creating any other kind of role (a flow log, SSM, Lambda, another account) must set `assume_role_policy`, because the module does not check that the default fits the role's purpose. A precondition requires a JSON document with a `Statement`.

## Naming

`<env>-<userDefinedString>-<suffix>` with the suffixes of `Documentation/Standards/AWS-Naming-and-Tagging-Suffixes.md`: `role` for the role (listed there) and `profile` for the instance profile (**added to the standard with this module**; it is the suffix `terraform-aws-caf-linux_virtual_machine` already derived). Letters, digits and hyphens are kept with their case, anything else is stripped.

| Name | Limit and charset (AWS) | How the module respects it |
| --- | --- | --- |
| Role | at most 64, `[\w+=,.@-]`, no begin/end rule, unique case-insensitively in the account | The base is cut at 59 so `-role` fits 64 |
| Instance profile | at most 128, same charset | The base is cut at 120 so `-profile` fits 128 |
| Inline policy | at most 128, same charset, unique within the role | The key (or `name`) as given, cut at 128; no suffix, as the other names unique inside their parent |
| Path (role and profile) | 1 to 512, begins and ends with `/`, printable ASCII | A precondition rejects anything else |

The role name has only 64 characters, 5 of them the suffix: a derived name keeps at most 59 characters of `<env>-<userDefinedString>`, so a long key shortens the role name before it shortens the profile name (120). A hyphen the cut or an empty `env` leaves at the end of the base is trimmed before the suffix. IAM has no begin/end rule, so a custom `name` (the role's, the profile's or an inline policy's) keeps the whole IAM charset `[0-9A-Za-z+=,._@-]`, with the case, and is only cut at the limit; a custom name with no allowed character falls back to the derived one. The `Name` tag always follows the naming standard and wins over a `Name` in `tags` or `iam_role.tags`. The boundaries are test runs in `tests/naming.tftest.hcl`: the minimum, the cap and one below it for the role and the profile, a cut landing on a hyphen, an empty `env`, and custom names that are stripped, capped, null or empty.

## TFVars Parameters

### Role (`iam_role`)

| Key | Type | Required | Default |
| --- | --- | --- | --- |
| name | string, custom role name (`[0-9A-Za-z+=,._@-]`; case kept; cut at 64) | No | `<env>-<userDefinedString>-role` |
| description | string | No | null |
| path | string, begins and ends with `/` | No | provider default `/` |
| max_session_duration | number, seconds (3600 to 43200) | No | provider default (3600) |
| force_detach_policies | bool | No | provider default (false) |
| permissions_boundary | literal policy ARN, wins over the key | No | null |
| permissions_boundary_key | key of `policy_arns` | No | null |
| assume_role_policy | object or JSON string (see Trust policy) | No | trusts `ec2.amazonaws.com` |
| tags | map of strings, merged with the `tags` variable | No | {} |

### Managed policies

| Key | Type | Required | Default |
| --- | --- | --- | --- |
| enable_ssm | bool, attaches `arn:<partition>:iam::aws:policy/AmazonSSMManagedInstanceCore` as the attachment `ssm` | No | false |
| managed_policy_arns | map of attachment key to policy ARN | No | {} |
| managed_policy_keys | list of keys of `policy_arns`; the key is the attachment key | No | [] |
| exclusive_managed_policies | bool; the role owns its attachments, any attached outside Terraform is detached (`aws_iam_role_policy_attachments_exclusive`) | No | false |

The attachment keys (`ssm`, the keys of `managed_policy_arns` and the entries of `managed_policy_keys`) must be unique; a precondition names a repeated one.

### Inline policies

| Key | Type | Required | Default |
| --- | --- | --- | --- |
| inline_policies | map of name to `{ name, policy, statements }`; the key names the policy unless `name` is set | No | {} |
| inline_policies.\*.policy | object or JSON string, a literal document; wins over `statements` | One of `policy` or `statements` | n/a |
| inline_policies.\*.statements | map of Sid (letters and digits only) to `{ effect, actions, not_actions, resources, not_resources, conditions }`; `effect` defaults to `Allow` and must be exactly `Allow` or `Deny`, `actions` or `not_actions` is required, `resources` or `not_resources` is required, `conditions` is the IAM `Condition` block as given | See above | {} |
| exclusive_inline_policies | bool; the role owns its inline policies, any created outside Terraform is deleted (`aws_iam_role_policies_exclusive`) | No | false |

### Instance profile

| Key | Type | Required | Default |
| --- | --- | --- | --- |
| instance_profile | object; setting it (an empty `{}` is enough) creates the profile | No | absent |
| instance_profile.name | string, custom profile name (`[0-9A-Za-z+=,._@-]`; case kept; cut at 128) | No | `<env>-<userDefinedString>-profile` |
| instance_profile.path | string, begins and ends with `/` | No | provider default `/` |
| instance_profile.tags | map of strings, merged with the `tags` variable | No | {} |

### Variables

| Variable | Type | Resolves |
| --- | --- | --- |
| env, userDefinedString | string | the names |
| tags | map of strings | tags of the role and the profile |
| policy_arns | map of key to ARN | `managed_policy_keys` and `permissions_boundary_key` |

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.68 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.71.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_iam_instance_profile.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_instance_profile) | resource |
| [aws_iam_role.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policies_exclusive.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policies_exclusive) | resource |
| [aws_iam_role_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy_attachment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachments_exclusive.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachments_exclusive) | resource |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_env"></a> [env](#input\_env) | (Required) env value used in name generation | `string` | n/a | yes |
| <a name="input_iam_role"></a> [iam\_role](#input\_iam\_role) | (Required) Object describing the IAM role, its policies and its instance profile (see TFVars Parameters in the README). Optional `name` key overrides the auto-derived "<env>-<userDefinedString>-role" name. | `any` | `{}` | no |
| <a name="input_policy_arns"></a> [policy\_arns](#input\_policy\_arns) | Optional map of policy key to its ARN. Resolves iam\_role.managed\_policy\_keys and iam\_role.permissions\_boundary\_key. e.g. { for k, v in module.iam\_policy : k => v.arn } | `map(string)` | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags applied to the role and the instance profile (merged with iam\_role.tags) | `map(string)` | `{}` | no |
| <a name="input_userDefinedString"></a> [userDefinedString](#input\_userDefinedString) | (Required) UserDefinedString part of the names of the IAM role and instance profile | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_arn"></a> [arn](#output\_arn) | Returns the ARN of the IAM role |
| <a name="output_id"></a> [id](#output\_id) | Returns the ID of the IAM role (its name) |
| <a name="output_inline_policy_names"></a> [inline\_policy\_names](#output\_inline\_policy\_names) | Returns the names of the inline policies, keyed by their key |
| <a name="output_instance_profile_arn"></a> [instance\_profile\_arn](#output\_instance\_profile\_arn) | Returns the ARN of the instance profile (null when none) |
| <a name="output_instance_profile_name"></a> [instance\_profile\_name](#output\_instance\_profile\_name) | Returns the name of the instance profile (null when none), e.g. for the instance\_profile\_names lookup of terraform-aws-caf-ec2\_instance |
| <a name="output_instance_profile_object"></a> [instance\_profile\_object](#output\_instance\_profile\_object) | Returns the full aws\_iam\_instance\_profile resource object (null when none) |
| <a name="output_name"></a> [name](#output\_name) | Returns the name of the IAM role |
| <a name="output_object"></a> [object](#output\_object) | Returns the aws\_iam\_role attributes, without the deprecated managed\_policy\_arns and inline\_policy (see policy\_attachment\_arns and inline\_policy\_names) |
| <a name="output_policy_attachment_arns"></a> [policy\_attachment\_arns](#output\_policy\_attachment\_arns) | Returns the ARNs of the managed policies attached to the role, keyed by attachment key |
| <a name="output_unique_id"></a> [unique\_id](#output\_unique\_id) | Returns the stable unique ID of the IAM role |
<!-- END_TF_DOCS -->
