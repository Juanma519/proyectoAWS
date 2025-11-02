output "lambda_function_arn" {
  value = module.lambda.lambda_function_arn
}

output "dynamodb_table_arn" {
  value = module.dynamodb.dynamodb_table_arn
}

output "sqs_queue_url" {
  value = module.sqs.sqs_queue_url
}

output "s3_bucket_name" {
  value = module.s3.s3_bucket_name
}

output "rds_endpoint" {
  value = module.rds.rds_endpoint
}

output "eventbridge_rule_arn" {
  value = module.eventbridge.eventbridge_rule_arn
}

output "vpc_id" {
  value = module.vpc.vpc_id
}