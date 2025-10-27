output "db_subnet_group_id" {
  description = "The db subnet group name"
  value       = aws_db_subnet_group.main.id
}

output "cluster_arn" {
  description = "The ARN of the Aurora cluster (for Data API)"
  value       = aws_rds_cluster.main.arn
}

output "cluster_endpoint" {
  description = "Writer endpoint of the Aurora cluster"
  value       = aws_rds_cluster.main.endpoint
}

output "secret_arn" {
  description = "Secret ARN with Aurora credentials"
  value       = aws_secretsmanager_secret.rds.arn
}

output "event_rule_arn" {
  description = "ARN of the CloudWatch Event Rule for RDS events"
  value       = var.enable_event_notifications ? aws_cloudwatch_event_rule.rds_events[0].arn : null
}