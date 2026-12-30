# AWS Secure Account Baseline

Hardening a brand-new AWS account the way a cloud security team would on day one: built by hand first to learn each control, then rebuilt as code with Terraform.

**Skills shown:** AWS IAM, least privilege, MFA, CloudTrail, AWS Config, GuardDuty, Security Hub CSPM, IAM Access Analyzer, S3 and KMS encryption, Terraform (including importing existing resources and drift detection), risk acceptance.

---

## What this project sets up

| Area | What's in place | Why it matters |
|---|---|---|
| **Root user** | MFA on, no access keys, used only for billing tasks | Root can do anything, including closing the account |
| **Identities** | Named admin and read-only users, each with MFA, getting permissions through groups | Least privilege and accountability: every action is tied to a person |
| **Password policy** | 14+ characters, all character types, last 5 passwords remembered, no forced expiry | Follows current NIST guidance; forced expiry leads to weaker passwords |
| **Audit logging** | Multi-region CloudTrail trail, logs encrypted with a customer-managed KMS key, log file validation, versioned bucket | Every action in every region is recorded and tamper-evident |
| **Log buckets** | Public access blocked, HTTPS-only bucket policy, lifecycle rules that expire old data | Protects the audit trail itself and controls storage cost |
| **Configuration history** | AWS Config recording all resource types, including global IAM resources | Shows what changed, when, and what it looked like before |
| **Threat detection** | GuardDuty | Detects active threats such as stolen credentials or crypto-mining |
| **Posture management** | Security Hub CSPM with AWS Foundational Security Best Practices | Continuous scoring against AWS best practices |
| **External access** | IAM Access Analyzer | Flags anything shared outside the account |
| **Account-wide guardrails** | S3 Block Public Access, default EBS encryption, EBS snapshot public sharing blocked, SSM document public sharing blocked, default security group emptied, security contact set | Safe defaults that protect resources nobody has created yet |
| **Cost safety** | Zero-spend and $10 monthly budgets, Cost Anomaly Detection | Catches surprise charges early |

---

## Repository layout

```
.
├── providers.tf    # AWS provider, version pinning, default tags
├── iam.tf          # Password policy, groups, policy attachments, memberships
├── cloudtrail.tf   # Trail, KMS key, log bucket and its protections
├── security.tf     # Access Analyzer, Config, GuardDuty, Security Hub, Config bucket
└── .gitignore      # Keeps Terraform state and variable files out of Git
```

---

## How I built it

**1. By hand in the console.** I configured every control manually first so I understood what each setting does and why.

**2. Reviewed against Security Hub.** Once the initial assessment finished, the account scored **91%** against AWS Foundational Security Best Practices. I then worked through every failing control and either fixed it or documented why I accepted the risk (see below).

**3. Rebuilt as code.** I brought every resource under Terraform using `import` blocks, so Terraform took over the existing resources instead of creating duplicates. Along the way I used the remaining two failing controls (S3.5 and S3.13) as the first real changes made through code.

**4. Proved the code is the source of truth.** I ran a drift test (below).

---

## Security Hub review

### Controls I fixed

| Control | Fix |
|---|---|
| S3.1 | Turned on account-wide S3 Block Public Access |
| S3.5 | Added an HTTPS-only `Deny` statement to both log bucket policies (via Terraform) |
| S3.13 | Added lifecycle rules to both log buckets (via Terraform) |
| EC2.2 | Removed all rules from the default security group (deny by default) |
| EC2.7 | Turned on default EBS encryption |
| EC2.182 | Blocked public sharing of EBS snapshots |
| SSM.6 | Turned on CloudWatch logging for SSM Automation |
| SSM.7 | Blocked public sharing of SSM documents |
| Account.1 | Added a security contact |
| Config.1 | Removed overrides that excluded IAM resource types from Config recording |
| GuardDuty.1 | Enabled GuardDuty |

### Risks I accepted (controls disabled, with reasons recorded in Security Hub)

| Control(s) | Reason |
|---|---|
| IAM.6 | Root has virtual MFA and is used only for billing. Hardware MFA is the right choice for production. |
| Inspector.1–4 | No EC2, ECR or Lambda workloads in this lab account. Re-enable when workloads are deployed. |
| GuardDuty.7, .11, .12, .13 | Runtime Monitoring is paid and there are no EC2, EKS or ECS workloads to monitor. |
| Macie.1 | No sensitive data stored in the lab account. |
| CloudTrail.5 | Logs are already stored in an encrypted, versioned, validated S3 bucket. CloudWatch Logs adds cost; to be revisited for alerting. |
| EC2.10, .55–.58, .60 | Interface VPC endpoints cost about $7/month each and there are no workloads. Recommended for production. |
| S3.9 | CloudTrail already covers management activity; access logging on log buckets adds cost and clutter. |

### Deferred until workloads exist

EC2.6 (VPC flow logs), EC2.15 (subnet public IP assignment) and EC2.172 (VPC Block Public Access) are left failing on purpose. They apply to networks with running workloads, and I'll address them when later projects deploy into a VPC.

---

## Problems I hit and how I solved them

- **My admin user had no permissions.** Every page showed "Access denied" with *"no identity-based policy allows the action."* The user had never been added to the Admins group. This was IAM's implicit deny in action: a new identity can do nothing until a policy allows it. I added the user to the group as root, then went back to working as the admin user.
- **Config.1 failed even though Config was on.** The finding details said IAM resource types weren't being recorded. The recorder had four overrides excluding `AWS::IAM::User`, `Role`, `Group` and `Policy`. I removed them, since IAM is exactly where an attacker would try to give themselves power.
- **Terraform found drift on its first run.** Importing the password policy showed the console setting was 12 characters, not the intended 14. Terraform corrected it.
- **An import failed.** Terraform couldn't find the read-only group because the name in my code didn't match AWS. I listed the real group names with the AWS CLI and corrected the code.
- **Changing a bucket policy could have silently stopped logging.** Terraform replaces the whole bucket policy, so before adding the HTTPS-only rule I read the existing policies with the CLI and kept the CloudTrail and Config permissions. After applying, I confirmed delivery still worked (`get-trail-status` and a forced Config snapshot).
- **Some settings needed root.** Account contact details and billing access are restricted to root by design. I used root for those single tasks and signed straight back out.
- **IAM Identity Center would have created an AWS Organization**, which on this account's free plan would have ended the remaining credits immediately. I used IAM users and groups instead and noted Identity Center as the production approach.

---

## Drift test

1. Lowered the password minimum length from 14 to 8 by hand in the console.
2. `terraform plan` detected it: `minimum_password_length = 8 -> 14`.
3. `terraform apply` restored it, and the next plan showed no changes.
4. CloudTrail recorded both changes (`UpdateAccountPasswordPolicy`), showing who made each one and when.

---

## Safety guards in the code

- **`prevent_destroy`** on the Admins group and its policy, the CloudTrail trail, log buckets, KMS key, Config recorder, GuardDuty and Security Hub. Deleting logs or switching off detection is what an attacker does to cover their tracks, so Terraform should never be able to do it by accident. Deleting the KMS key would also make every past log unreadable.
- **`ignore_changes`** on one Security Hub setting that can't be read back after import, so Terraform never tries to re-create Security Hub and lose the documented risk acceptances.
- **IAM users are not managed by Terraform**, so a mistake can't delete the login Terraform itself runs as.
- **`.gitignore`** keeps Terraform state and variable files out of Git.

---

## How to run it

**Prerequisites:** AWS CLI v2, Terraform 1.10+, an IAM user with admin access.

```powershell
# Sign the CLI in with short-lived credentials (no access keys)
aws login

terraform init
terraform plan
terraform apply
```

I authenticate with `aws login`, which gives the CLI short-lived credentials from a console sign-in. That avoids long-lived access keys, which are a common source of leaks.

---

## Cost

Almost everything here is free. Small ongoing costs, covered by account credits: the KMS key (about $1/month), AWS Config (a few cents), GuardDuty (cents for an account this size) and Security Hub CSPM (a few dollars a month).

---

## What I'd do differently in production

- Hardware MFA for root.
- IAM Identity Center with AWS Organizations instead of IAM users.
- A separate log archive account for CloudTrail and Config, so even an admin in the workload account can't touch the logs.
- Remote Terraform state in S3 with locking, instead of local state.
- CloudWatch alarms and EventBridge rules for high-risk events such as root sign-in or CloudTrail being stopped.
- Interface VPC endpoints once workloads exist.

---

## Screenshots

<!-- Add your screenshots to a screenshots/ folder and keep the ones you have -->

| Step | Screenshot |
|---|---|
| Read-only user blocked from creating a bucket | ![Access denied](screenshots/02-readonly-access-denied.png) |
| CloudTrail recording the blocked attempt in another region | ![CloudTrail event](screenshots/03-cloudtrail-readonly-denied-event.png) |
| Access Analyzer with no findings | ![Access Analyzer](screenshots/04-access-analyzer-no-findings.png) |
| Final Security Hub score | ![Final score](screenshots/05-securityhub-score-final.png) |
| Terraform detecting drift | ![Drift detected](screenshots/06-drift-detected.png) |
| Terraform after fixing drift | ![Drift fixed](screenshots/06-drift-fixed.png) |

---

## Next project

Attacking intentionally vulnerable AWS labs (flaws.cloud, flaws2.cloud and CloudGoat) to learn how attackers abuse misconfigurations, and how each attack can be prevented and detected.