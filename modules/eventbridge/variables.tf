variable "rule_name" {
  description = "The name of the EventBridge rule"
  type        = string
}

variable "rule_description" {
  description = "The description of the EventBridge rule"
  type        = string
  default     = ""
}

variable "event_pattern" {
  description = "Event pattern as JSON string"
  type        = string
  default     = null
}

variable "schedule_expression" {
  description = "The scheduling expression (e.g., cron or rate)"
  type        = string
  default     = null
}

variable "rule_state" {
  description = "State of the rule (ENABLED or DISABLED)"
  type        = string
  default     = "ENABLED"
}

variable "create_event_bus" {
  description = "Whether to create a custom event bus"
  type        = bool
  default     = false
}

variable "event_bus_name" {
  description = "Name of the event bus"
  type        = string
  default     = "default"
}

variable "lambda_targets" {
  description = "List of Lambda function targets"
  type = list(object({
    id            = string
    arn           = string
    function_name = string
    retry_policy = optional(object({
      maximum_event_age      = number
      maximum_retry_attempts = number
    }))
    dead_letter_arn = optional(string)
  }))
  default = []
}

variable "sqs_targets" {
  description = "List of SQS queue targets"
  type = list(object({
    id  = string
    arn = string
    retry_policy = optional(object({
      maximum_event_age      = number
      maximum_retry_attempts = number
    }))
  }))
  default = []
}

variable "tags" {
  description = "A map of tags to assign to resources"
  type        = map(string)
  default     = {}
}