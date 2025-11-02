output "function_arn" {
  description = "The ARN of the Lambda function"
  value       = aws_lambda_function.main.arn
}

output "function_name" {
  description = "The name of the Lambda function"
  value       = aws_lambda_function.main.function_name
}

output "function_qualified_arn" {
  description = "The qualified ARN of the Lambda function"
  value       = aws_lambda_function.main.qualified_arn
}

output "function_version" {
  description = "Latest published version of the Lambda function"
  value       = aws_lambda_function.main.version
}

output "function_invoke_arn" {
  description = "The invoke ARN of the Lambda function"
  value       = aws_lambda_function.main.invoke_arn
}

output "role_arn" {
  description = "The ARN of the IAM role created for the Lambda function"
  value       = length(aws_iam_role.lambda) > 0 ? aws_iam_role.lambda[0].arn : var.existing_role_arn
}

output "role_name" {
  description = "The name of the IAM role created for the Lambda function"
  value       = length(aws_iam_role.lambda) > 0 ? aws_iam_role.lambda[0].name : null
}

output "log_group_name" {
  description = "The name of the CloudWatch log group for the Lambda function"
  value       = var.manage_log_group ? aws_cloudwatch_log_group.lambda[0].name : "/aws/lambda/${var.function_name}"
}

output "log_group_arn" {
  description = "The ARN of the CloudWatch log group for the Lambda function"
  value       = var.manage_log_group ? aws_cloudwatch_log_group.lambda[0].arn : null
}

output "alias_arn" {
  description = "The ARN of the Lambda alias"
  value       = var.create_alias ? aws_lambda_alias.main[0].arn : null
}

output "sqs_event_source_uuid" {
  description = "The UUID of the SQS event source mapping"
  value       = var.sqs_event_source_arn != null ? aws_lambda_event_source_mapping.sqs[0].uuid : null
}

output "dynamodb_event_source_uuid" {
  description = "The UUID of the DynamoDB event source mapping"
  value       = var.dynamodb_event_source_arn != null ? aws_lambda_event_source_mapping.dynamodb[0].uuid : null
}