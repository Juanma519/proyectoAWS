output "db_subnet_group_id" {
  description = "The db subnet group name"
  value       = aws_db_subnet_group.main.id
}

output "instance_arn" {
  description = "The ARN of the RDS instance"
  value       = aws_db_instance.main.arn
}

output "instance_endpoint" {
  description = "The connection endpoint of the RDS instance"
  value       = aws_db_instance.main.endpoint
}

output "instance_address" {
  description = "The hostname of the RDS instance"
  value       = aws_db_instance.main.address
}

output "secret_arn" {
  description = "Secret ARN with RDS credentials"
  value       = aws_secretsmanager_secret.rds.arn
}

output "event_rule_arn" {
  description = "ARN of the CloudWatch Event Rule for RDS events"
  value       = var.enable_event_notifications ? aws_cloudwatch_event_rule.rds_events[0].arn : null
}