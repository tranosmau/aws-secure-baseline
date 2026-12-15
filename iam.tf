
# Bring the existing password policy under Terraform's control


# The password policy, written as code
resource "aws_iam_account_password_policy" "strict" {    #resource name your  choice
  minimum_password_length        = 14     # resource arguments created by AWS provider.You cant change .
  require_uppercase_characters   = true   #Argument values yur choice depending on your preferred configurations
  require_lowercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  password_reuse_prevention      = 5
  allow_users_to_change_password = true
}