## One example role per key; the key becomes userDefinedString (role <env>-<key>-role, instance profile <env>-<key>-profile).
## The first is the role of an appliance that reads its configuration from an object-store folder at boot: the SSM
## core policy, read of its own configuration folder, the EC2 trust and an instance profile. Every optional key of the second is listed,
## commented out; the group headings match the README (Role, Managed policies, Inline policies, Instance profile).

iam_roles = {
  app-1a = {
    enable_ssm = true # attaches the AWS-managed AmazonSSMManagedInstanceCore policy
    inline_policies = {
      config = { # the inline policy name (key as given); statements are keyed by Sid (letters and digits only)
        statements = {
          ConfigRead = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::g3cg-config/app-1a/*"] }                                                       # objects of its own folder only
          ConfigList = { actions = ["s3:ListBucket"], resources = ["arn:aws:s3:::g3cg-config"], conditions = { StringLike = { "s3:prefix" = ["app-1a/*"] } } } # list its own folder only
        }
      }
    }
    instance_profile = {} # creates the profile; its name is the output instance_profile_name, which feeds ec2_instance's instance_profile_names
    # The trust policy is the EC2 service (ec2.amazonaws.com) unless assume_role_policy is set.
    tags = { workload = "appliance" } # merged with the ESLZ-level tags
  }

  example01 = {
    # --- Role ---
    # description              = "Example role"
    # path                     = "/client1/"                                   # begins and ends with /; provider default "/"
    # max_session_duration     = 3600                                          # seconds, 3600 to 43200
    # force_detach_policies    = true                                          # detach policies before the role is destroyed
    # permissions_boundary_key = "boundary"                                    # key of policy_arns
    # permissions_boundary     = "arn:aws:iam::111111111111:policy/boundary"   # literal ARN, wins over the key
    # name                     = "Custom_Name"                                 # replaces <env>-<key>-role (letters, digits and +=,._@- kept, at most 64 characters)
    # assume_role_policy = {                                                   # object (encoded for you) or JSON string; the default trusts ec2.amazonaws.com
    #   Version   = "2012-10-17"
    #   Statement = [{ Effect = "Allow", Principal = { Service = "vpc-flow-logs.amazonaws.com" }, Action = "sts:AssumeRole" }]
    # }

    # --- Managed policies ---
    # enable_ssm                 = true                                                                # attachment key ssm: AmazonSSMManagedInstanceCore
    # managed_policy_arns        = { cwagent = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy" } # attachment key => ARN
    # managed_policy_keys        = ["logging"]                                                         # keys of policy_arns; each is also an attachment key
    # exclusive_managed_policies = true                                                                # detach any policy attached outside Terraform
    # The attachment keys (ssm, the keys of managed_policy_arns, managed_policy_keys) must all differ.

    # --- Inline policies: a map; each has statements (keyed by Sid) or a literal policy (object or JSON string, wins) ---
    # inline_policies = {
    #   read-logs = {
    #     name = "ReadLogs"                                                  # replaces the key as the policy name (at most 128 characters)
    #     statements = {
    #       ReadLogs = { effect = "Allow", actions = ["logs:GetLogEvents"], resources = ["*"], conditions = { StringEquals = { "aws:RequestedRegion" = ["ca-central-1"] } } }
    #       # effect is Allow (default) or Deny; actions or not_actions, and resources or not_resources, are required
    #     }
    #     # policy = { Version = "2012-10-17", Statement = [...] }
    #   }
    # }
    # exclusive_inline_policies = true                                     # delete any inline policy created outside Terraform

    # --- Instance profile ---
    # instance_profile = { name = "Custom-profile", path = "/client1/", tags = { owner = "team-x" } } # {} takes every default

    tags = { workload = "example" } # merged with the ESLZ-level tags
  }
}
