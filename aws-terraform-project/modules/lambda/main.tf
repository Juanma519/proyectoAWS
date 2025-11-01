# Data source for Lambda code archive
data "archive_file" "lambda_zip" {
  count       = var.create_package ? 1 : 0
  type        = "zip"
  source_dir  = var.source_path
  output_path = "${path.module}/.terraform/${var.function_name}.zip"
}

locals {
  role_is_external = var.existing_role_arn != null
}

# IAM Role for Lambda (created only if not using an external role)
resource "aws_iam_role" "lambda" {
  count = local.role_is_external ? 0 : 1
  name  = "${var.function_name}-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

# Attach VPC Execution Policy if Lambda is in VPC
resource "aws_iam_role_policy_attachment" "lambda_vpc_execution" {
  count      = (!local.role_is_external && var.vpc_config != null) ? 1 : 0
  role       = aws_iam_role.lambda[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# Attach Basic Execution Policy
resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  count      = local.role_is_external ? 0 : 1
  role       = aws_iam_role.lambda[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Custom IAM Policy for Lambda
resource "aws_iam_role_policy" "lambda_policy" {
  count  = (!local.role_is_external && var.policy_json != null) ? 1 : 0
  name   = "${var.function_name}-policy"
  role   = aws_iam_role.lambda[0].id
  policy = var.policy_json
}

# Attach additional IAM policies
resource "aws_iam_role_policy_attachment" "additional" {
  count      = local.role_is_external ? 0 : length(var.additional_policy_arns)
  role       = aws_iam_role.lambda[0].name
  policy_arn = var.additional_policy_arns[count.index]
}

# CloudWatch Log Group
resource "aws_cloudwatch_log_group" "lambda" {
  count             = var.manage_log_group ? 1 : 0
  name              = "/aws/lambda/${var.function_name}"
  retention_in_days = var.log_retention_days

  tags = var.tags
}

# Lambda Function
resource "aws_lambda_function" "main" {
  function_name = var.function_name
  description   = var.description
  role          = local.role_is_external ? var.existing_role_arn : aws_iam_role.lambda[0].arn

  filename         = var.create_package ? data.archive_file.lambda_zip[0].output_path : var.filename
  source_code_hash = var.create_package ? data.archive_file.lambda_zip[0].output_base64sha256 : var.source_code_hash

  handler     = var.handler
  runtime     = var.runtime
  timeout     = var.timeout
  memory_size = var.memory_size

  reserved_concurrent_executions = var.reserved_concurrent_executions

  environment {
    variables = var.environment_variables
  }

  dynamic "vpc_config" {
    for_each = var.vpc_config != null ? [var.vpc_config] : []
    content {
      subnet_ids         = vpc_config.value.subnet_ids
      security_group_ids = vpc_config.value.security_group_ids
    }
  }

  dynamic "dead_letter_config" {
    for_each = var.dead_letter_target_arn != null ? [1] : []
    content {
      target_arn = var.dead_letter_target_arn
    }
  }

  tracing_config {
    mode = var.tracing_mode
  }

  layers = var.layers

  tags = merge(
    var.tags,
    {
      Name = var.function_name
    }
  )
}

# Lambda Event Source Mapping for SQS
resource "aws_lambda_event_source_mapping" "sqs" {
  count            = var.sqs_event_enabled ? 1 : 0
  event_source_arn = var.sqs_event_source_arn
  function_name    = aws_lambda_function.main.arn
  batch_size       = var.sqs_batch_size
  enabled          = var.sqs_event_enabled

  dynamic "scaling_config" {
    for_each = var.sqs_maximum_concurrency != null ? [1] : []
    content {
      maximum_concurrency = var.sqs_maximum_concurrency
    }
  }
}

# Lambda Event Source Mapping for DynamoDB Streams
resource "aws_lambda_event_source_mapping" "dynamodb" {
  count                  = var.dynamodb_event_enabled ? 1 : 0
  event_source_arn       = var.dynamodb_event_source_arn
  function_name          = aws_lambda_function.main.arn
  starting_position      = "LATEST"
  batch_size             = var.dynamodb_batch_size
  enabled                = var.dynamodb_event_enabled
  maximum_retry_attempts = var.dynamodb_maximum_retry_attempts
}

# Lambda Alias
resource "aws_lambda_alias" "main" {
  count            = var.create_alias ? 1 : 0
  name             = var.alias_name
  description      = var.alias_description
  function_name    = aws_lambda_function.main.arn
  function_version = var.publish ? aws_lambda_function.main.version : "$LATEST"
}
