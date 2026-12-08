data "aws_region" "creation_account" {
}

data "aws_caller_identity" "creation_account" {
}

data "archive_file" "ami_share_lambda_function" {
  type             = "zip"
  source_file      = "../src/Creator-Account/share_ami.py"
  output_file_mode = "0666"
  output_path      = "${path.module}/files/ami-share.zip"
}


data "aws_iam_policy_document" "ami_share_assume_role" {
  statement {
    sid = "AssumeRole"

    actions = [
      "sts:AssumeRole"
    ]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
    effect = "Allow"
  }
}


data "aws_iam_policy_document" "ami_share_lambda_policy_document" {
  statement {
    sid    = "loggroup"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup"
    ]
    resources = ["arn:aws:logs:${local.creation_region}:${local.creation_account_id}:*"]
  }
  statement {
    sid    = "logstream"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]
    resources = ["arn:aws:logs:${local.creation_region}:${local.creation_account_id}:log-group:/aws/lambda/${var.ami_share_function_name}*:*"]
  }

  statement {
    sid    = "dynamodb"
    effect = "Allow"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem",
      "dynamodb:Query"
    ]
    resources = [aws_dynamodb_table.ami_share_dynamodb_table.arn]
  }

  statement {
    sid    = "kmsdynamodb"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:Encrypt",
      "kms:GenerateDataKey",
      "kms:DescribeKey"
    ]
    resources = [aws_kms_key.ami_monitoring.arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["dynamodb.${local.creation_region}.amazonaws.com"]
    }
  }

  # ssm:GetParameter is required to read the alert email address. It is scoped
  # to this solution's parameter path and decryption is allowed only through SSM.
  # kics-scan ignore-block
  statement {
    sid    = "ssm"
    effect = "Allow"
    actions = [
      "ssm:GetParameter"
    ]
    resources = ["arn:aws:ssm:${local.creation_region}:${local.creation_account_id}:parameter${var.ssm_prefix}/*"]
  }
  statement {
    sid    = "kmsdecryptssm"
    effect = "Allow"
    actions = [
      "kms:Decrypt"
    ]
    resources = [aws_kms_key.ami_monitoring.arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ssm.${local.creation_region}.amazonaws.com"]
    }
  }
  statement {
    sid    = "ses"
    effect = "Allow"
    actions = [
      "ses:SendEmail"
    ]
    resources = ["arn:aws:ses:${local.creation_region}:${local.creation_account_id}:identity/*"]
  }
}


data "aws_iam_policy_document" "external_dynamodb_access_policy_document" {
  statement {
    sid    = "dynamodb"
    effect = "Allow"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:UpdateItem"
    ]
    resources = [aws_dynamodb_table.ami_share_dynamodb_table.arn]
  }
  statement {
    sid    = "kmsdynamodb"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:Encrypt",
      "kms:GenerateDataKey",
      "kms:DescribeKey"
    ]
    resources = [aws_kms_key.ami_monitoring.arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["dynamodb.${local.creation_region}.amazonaws.com"]
    }
  }
}


# Only the AMI usage Lambda execution roles in the consumer accounts (and in the
# creator account, when AMI consumption is enabled there) can assume this role.
# The role ARNs are matched with the aws:PrincipalArn condition instead of being
# used as principals directly, because the consumer roles are created after this
# role and IAM rejects trust policy principals that do not exist yet.
data "aws_iam_policy_document" "external_assume_role" {
  statement {
    sid     = "AllowAmiUsageLambdaRoles"
    actions = ["sts:AssumeRole"]
    effect  = "Allow"
    principals {
      type        = "AWS"
      identifiers = [for account in local.trusted_account_ids : "arn:aws:iam::${account}:root"]
    }
    condition {
      test     = "ArnEquals"
      variable = "aws:PrincipalArn"
      values   = [for account in local.trusted_account_ids : "arn:aws:iam::${account}:role/${var.ami_usage_role_name_prefix}-${account}-${local.creation_region}"]
    }
    condition {
      test     = "StringEquals"
      variable = "sts:ExternalId"
      values   = [random_uuid.external_id.result]
    }
  }
}


data "aws_iam_policy_document" "ami_monitoring_kms_key_policy" {
  # In a KMS key policy, "Resource": "*" refers only to the key that the policy is attached to.
  #checkov:skip=CKV_AWS_109:Key policy resource "*" is scoped to this KMS key
  #checkov:skip=CKV_AWS_111:Key policy resource "*" is scoped to this KMS key
  #checkov:skip=CKV_AWS_356:Key policy resource "*" is scoped to this KMS key
  statement {
    sid    = "EnableIAMPolicies"
    effect = "Allow"
    # Explicit key administration and key usage actions (no wildcards). IAM
    # policies in this account can grant these actions; the Lambda roles get
    # only the usage actions that they need, scoped by kms:ViaService.
    actions = [
      "kms:CreateAlias",
      "kms:CreateGrant",
      "kms:DescribeKey",
      "kms:EnableKey",
      "kms:EnableKeyRotation",
      "kms:ListAliases",
      "kms:ListGrants",
      "kms:ListKeyPolicies",
      "kms:ListKeyRotations",
      "kms:ListResourceTags",
      "kms:ListRetirableGrants",
      "kms:PutKeyPolicy",
      "kms:UpdateAlias",
      "kms:UpdateKeyDescription",
      "kms:RevokeGrant",
      "kms:RetireGrant",
      "kms:DisableKey",
      "kms:DisableKeyRotation",
      "kms:GetKeyPolicy",
      "kms:GetKeyRotationStatus",
      "kms:DeleteAlias",
      "kms:TagResource",
      "kms:UntagResource",
      "kms:ScheduleKeyDeletion",
      "kms:CancelKeyDeletion",
      "kms:RotateKeyOnDemand",
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
      "kms:GenerateDataKey",
      "kms:GenerateDataKeyWithoutPlaintext"
    ]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.creation_account_id}:root"]
    }
  }
}
