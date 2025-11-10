# VPC Outputs
output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs"
  value       = module.vpc.private_subnet_ids
}

output "public_subnet_ids" {
  description = "Public subnet IDs"
  value       = module.vpc.public_subnet_ids
}

# S3 Outputs - Payroll Rules Bucket
output "s3_payroll_rules_bucket_name" {
  description = "The name of the S3 bucket for payroll tax rules"
  value       = module.s3_payroll_rules.bucket_name
}

output "s3_payroll_rules_bucket_arn" {
  description = "The ARN of the S3 bucket for payroll tax rules"
  value       = module.s3_payroll_rules.bucket_arn
}

# DynamoDB Outputs - Payroll Table
output "dynamodb_payroll_table_name" {
  description = "The name of the DynamoDB payroll table"
  value       = module.dynamodb_payroll.table_name
}

output "dynamodb_payroll_table_arn" {
  description = "The ARN of the DynamoDB payroll table"
  value       = module.dynamodb_payroll.table_arn
}

output "dynamodb_payroll_stream_arn" {
  description = "The ARN of the DynamoDB Stream for payroll table"
  value       = module.dynamodb_payroll.stream_arn
}

# SQS Outputs - Employee Queue
output "sqs_employee_queue_url" {
  description = "The URL of the employee processing SQS queue"
  value       = module.sqs_employee_queue.queue_url
}

output "sqs_employee_queue_arn" {
  description = "The ARN of the employee processing SQS queue"
  value       = module.sqs_employee_queue.queue_arn
}

output "sqs_employee_queue_name" {
  description = "The name of the employee processing SQS queue"
  value       = module.sqs_employee_queue.queue_name
}

# RDS Outputs - Employee Database
output "rds_endpoint" {
  description = "The RDS instance endpoint"
  value       = module.rds.instance_endpoint
}

output "rds_address" {
  description = "The RDS instance address (hostname)"
  value       = module.rds.instance_address
}

output "rds_database_name" {
  description = "The name of the RDS database"
  value       = var.rds_database_name
}

# Lambda Outputs - Payroll Functions
output "lambda_function_names" {
  description = "Names of all Lambda functions"
  value = {
    employee_extractor = module.lambda_employee_extractor.function_name
    payroll_calculator = module.lambda_payroll_calculator.function_name
    bank_payment       = module.lambda_bank_payment.function_name
  }
}

output "lambda_function_arns" {
  description = "ARNs of all Lambda functions"
  value = {
    employee_extractor = module.lambda_employee_extractor.function_arn
    payroll_calculator = module.lambda_payroll_calculator.function_arn
    bank_payment       = module.lambda_bank_payment.function_arn
  }
}

# EventBridge Outputs - Monthly Payroll Schedule
output "eventbridge_monthly_payroll_rule_arn" {
  description = "ARN of the monthly payroll EventBridge rule"
  value       = module.eventbridge_monthly_payroll.rule_arn
}

output "eventbridge_monthly_payroll_rule_name" {
  description = "Name of the monthly payroll EventBridge rule"
  value       = module.eventbridge_monthly_payroll.rule_name
}

# Summary Output
output "payroll_system_summary" {
  description = "Summary of the payroll processing system"
  value = {
    environment       = var.environment
    payroll_table     = module.dynamodb_payroll.table_name
    employee_database = module.rds.instance_endpoint
    tax_rules_bucket  = module.s3_payroll_rules.bucket_name
    employee_queue    = module.sqs_employee_queue.queue_name
    monthly_schedule  = "1st day of each month at 00:00 UTC"
  }
}
