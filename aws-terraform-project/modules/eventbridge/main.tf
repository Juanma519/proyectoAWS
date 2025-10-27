# EventBridge Event Bus (optional - uses default if not created)
resource "aws_cloudwatch_event_bus" "main" {
  count = var.create_event_bus ? 1 : 0
  name  = var.event_bus_name

  tags = var.tags
}

# EventBridge Rule
resource "aws_cloudwatch_event_rule" "main" {
  name           = var.rule_name
  description    = var.rule_description
  event_bus_name = var.create_event_bus ? aws_cloudwatch_event_bus.main[0].name : "default"

  event_pattern       = var.event_pattern
  schedule_expression = var.schedule_expression

  state = var.rule_state

  tags = merge(
    var.tags,
    {
      Name = var.rule_name
    }
  )
}

# EventBridge Targets (Lambda)
resource "aws_cloudwatch_event_target" "lambda" {
  count          = length(var.lambda_targets)
  rule           = aws_cloudwatch_event_rule.main.name
  event_bus_name = var.create_event_bus ? aws_cloudwatch_event_bus.main[0].name : "default"
  target_id      = var.lambda_targets[count.index].id
  arn            = var.lambda_targets[count.index].arn

  dynamic "retry_policy" {
    for_each = var.lambda_targets[count.index].retry_policy != null ? [var.lambda_targets[count.index].retry_policy] : []
    content {
      maximum_event_age_in_seconds = retry_policy.value.maximum_event_age
      maximum_retry_attempts       = retry_policy.value.maximum_retry_attempts
    }
  }

  dynamic "dead_letter_config" {
    for_each = var.lambda_targets[count.index].dead_letter_arn != null ? [1] : []
    content {
      arn = var.lambda_targets[count.index].dead_letter_arn
    }
  }
}

# EventBridge Targets (SQS)
resource "aws_cloudwatch_event_target" "sqs" {
  count          = length(var.sqs_targets)
  rule           = aws_cloudwatch_event_rule.main.name
  event_bus_name = var.create_event_bus ? aws_cloudwatch_event_bus.main[0].name : "default"
  target_id      = var.sqs_targets[count.index].id
  arn            = var.sqs_targets[count.index].arn

  dynamic "retry_policy" {
    for_each = var.sqs_targets[count.index].retry_policy != null ? [var.sqs_targets[count.index].retry_policy] : []
    content {
      maximum_event_age_in_seconds = retry_policy.value.maximum_event_age
      maximum_retry_attempts       = retry_policy.value.maximum_retry_attempts
    }
  }
}

# Lambda Permissions for EventBridge
resource "aws_lambda_permission" "eventbridge" {
  count         = length(var.lambda_targets)
  statement_id  = "AllowExecutionFromEventBridge-${var.lambda_targets[count.index].id}"
  action        = "lambda:InvokeFunction"
  function_name = var.lambda_targets[count.index].function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.main.arn
}
