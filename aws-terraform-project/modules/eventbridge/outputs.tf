output "event_bus_arn" {
  description = "ARN of the EventBridge event bus"
  value       = var.create_event_bus ? aws_cloudwatch_event_bus.main[0].arn : null
}

output "event_bus_name" {
  description = "Name of the EventBridge event bus"
  value       = var.create_event_bus ? aws_cloudwatch_event_bus.main[0].name : "default"
}

output "rule_id" {
  description = "ID of the EventBridge rule"
  value       = aws_cloudwatch_event_rule.main.id
}

output "rule_arn" {
  description = "ARN of the EventBridge rule"
  value       = aws_cloudwatch_event_rule.main.arn
}

output "rule_name" {
  description = "Name of the EventBridge rule"
  value       = aws_cloudwatch_event_rule.main.name
}

output "lambda_target_ids" {
  description = "IDs of Lambda targets"
  value       = aws_cloudwatch_event_target.lambda[*].id
}

output "sqs_target_ids" {
  description = "IDs of SQS targets"
  value       = aws_cloudwatch_event_target.sqs[*].id
}