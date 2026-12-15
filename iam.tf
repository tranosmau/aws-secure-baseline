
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



#Managing Groups in Terraform

# --- One-time imports of the groups you made in the console ---
import {
  to = aws_iam_group.admins
  id = "Admins"
}
import {
  to = aws_iam_group_policy_attachment.admins_full_access
  id = "Admins/arn:aws:iam::aws:policy/AdministratorAccess"
}
import {
  to = aws_iam_group.readonly
  id = "read_only"
}
import {
  to = aws_iam_group_policy_attachment.readonly_access
  id = "read_only/arn:aws:iam::aws:policy/ReadOnlyAccess"
}
import {
  to = aws_iam_user_group_membership.admin_user
  id = "tranos-admin/Admins"
}
import {
  to = aws_iam_user_group_membership.readonly_user
  id = "tranos-readonly/read_only"
}

# --- Admins group: full access, protected from deletion ---
resource "aws_iam_group" "admins" {
  name = "Admins"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_group_policy_attachment" "admins_full_access" {
  group      = aws_iam_group.admins.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"

  lifecycle {
    prevent_destroy = true
  }
}

# --- ReadOnly group: can look, not change ---
resource "aws_iam_group" "readonly" {
  name = "read_only"
}

resource "aws_iam_group_policy_attachment" "readonly_access" {
  group      = aws_iam_group.readonly.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# --- Who belongs to which group ---
resource "aws_iam_user_group_membership" "admin_user" {
  user   = "tranos-admin"
  groups = [aws_iam_group.admins.name]
}

resource "aws_iam_user_group_membership" "readonly_user" {
  user   = "tranos-readonly"
  groups = [aws_iam_group.readonly.name]
}