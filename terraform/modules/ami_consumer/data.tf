data "aws_region" "consumer_account" {
}

data "aws_caller_identity" "consumer_account" {
}


data "archive_file" "ami_usage_lambda_function" {
  count            = var.ami_creator_account ? 0 : 1
  type             = "zip"
  source_file      = "../src/Consumer-Account/ami_usage.py"
  output_file_mode = "0666"
  output_path      = "${path.module}/files/ami-usage.zip"
}

data "archive_file" "creator_ami_usage_lambda_function" {
  count            = var.ami_creator_account ? 1 : 0
  type             = "zip"
  source_file      = "../src/Creator-Account/creator_ami_usage.py"
  output_file_mode = "0666"
  output_path      = "${path.module}/files/creator-ami-usage.zip"

}


data "aws_iam_policy_document" "ami_usage_lambda_policy_document" {
  statement {
    sid    = "loggroup"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup"
    ]
    resources = ["arn:aws:logs:${local.consumer_region}:${local.consumer_account_id}:*"]
  }
  statement {
    sid    = "logstream"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]
    resources = ["arn:aws:logs:${local.consumer_region}:${local.consumer_account_id}:log-group:/aws/lambda/${var.ami_usage_function_name}*:*"]
  }
  statement {
    sid    = "stsassume"
    effect = "Allow"
    actions = [
      "sts:AssumeRole"
    ]
    resources = [local.external_assume_role_arn]
  }
  statement {
    sid    = "ec2image"
    effect = "Allow"
    actions = [
      "ec2:DescribeImages"
    ]
    resources = ["*"]
  }
  statement {
    sid    = "dynamodb"
    effect = "Allow"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem"
    ]
    resources = [aws_dynamodb_table.ami_mapping_table.arn]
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
    resources = [aws_kms_key.mapping_table.arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["dynamodb.${local.consumer_region}.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "ami_usage_assume_role" {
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


data "aws_iam_policy_document" "mapping_table_kms_key_policy" {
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
      identifiers = ["arn:aws:iam::${local.consumer_account_id}:root"]
    }
  }
}
