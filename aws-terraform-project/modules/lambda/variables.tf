variable "function_name" {
  description = "The name of the Lambda function"
  type        = string
}

variable "description" {
  description = "Description of the Lambda function"
  type        = string
  default     = ""
}

variable "handler" {
  description = "The function entry point in your code"
  type        = string
}

variable "runtime" {
  description = "The runtime environment for the Lambda function"
  type        = string
  default     = "nodejs18.x"
}

variable "timeout" {
  description = "The amount of time that Lambda allows a function to run before stopping it"
  type        = number
  default     = 30
}

variable "memory_size" {
  description = "The amount of memory available to the function at runtime (MB)"
  type        = number
  default     = 128
}

variable "reserved_concurrent_executions" {
  description = "The amount of reserved concurrent executions for this lambda function"
  type        = number
  default     = -1
}

variable "environment_variables" {
  description = "A map of environment variables for the Lambda function"
  type        = map(string)
  default     = {}
}

variable "create_package" {
  description = "Whether to create a deployment package from source_path"
  type        = bool
  default     = true
}

variable "source_path" {
  description = "Path to the function's deployment package within the local filesystem"
  type        = string
  default     = null
}

variable "filename" {
  description = "Path to the function's deployment package zip file"
  type        = string
  default     = null
}

variable "source_code_hash" {
  description = "Used to trigger updates. Must be set to a base64-encoded SHA256 hash of the package file"
  type        = string
  default     = null
}

variable "vpc_config" {
  description = "VPC configuration for the Lambda function"
  type = object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
  })
  default = null
}

variable "layers" {
  description = "List of Lambda Layer Version ARNs to attach to the function"
  type        = list(string)
  default     = []
}

variable "dead_letter_target_arn" {
  description = "ARN of an SNS topic or SQS queue to notify when an invocation fails"
  type        = string
  default     = null
}

variable "tracing_mode" {
  description = "Tracing mode of the Lambda function (PassThrough or Active)"
  type        = string
  default     = "PassThrough"
}

variable "log_retention_days" {
  description = "CloudWatch log group retention in days"
  type        = number
  default     = 7
}

variable "existing_role_arn" {
  description = "Use an existing IAM role ARN for the Lambda execution role. When set, the module will not create or attach IAM roles/policies."
  type        = string
  default     = null
}

variable "manage_log_group" {
  description = "If true, create and manage the CloudWatch Logs log group. Set to false to let Lambda create it automatically (avoids AlreadyExists in restricted accounts)."
  type        = bool
  default     = true
}

variable "policy_json" {
  description = "An additional policy document as JSON to attach to the Lambda role"
  type        = string
  default     = null
}

variable "additional_policy_arns" {
  description = "List of additional policy ARNs to attach to the Lambda role"
  type        = list(string)
  default     = []
}

variable "sqs_event_source_arn" {
  description = "ARN of the SQS queue to use as an event source"
  type        = string
  default     = null
}

variable "sqs_batch_size" {
  description = "The largest number of records that Lambda will retrieve from SQS"
  type        = number
  default     = 10
}

variable "sqs_event_enabled" {
  description = "Whether the SQS event source mapping should be enabled"
  type        = bool
  default     = false
}

variable "sqs_maximum_concurrency" {
  description = "Maximum number of concurrent instances for SQS event source"
  type        = number
  default     = null
}

variable "dynamodb_event_source_arn" {
  description = "ARN of the DynamoDB stream to use as an event source"
  type        = string
  default     = null
}

variable "dynamodb_starting_position" {
  description = "Starting position for DynamoDB stream (TRIM_HORIZON or LATEST)"
  type        = string
  default     = "TRIM_HORIZON"
}

variable "dynamodb_batch_size" {
  description = "The largest number of records that Lambda will retrieve from DynamoDB stream"
  type        = number
  default     = 100
}

variable "dynamodb_event_enabled" {
  description = "Whether the DynamoDB event source mapping should be enabled"
  type        = bool
  default     = false
}

variable "dynamodb_maximum_retry_attempts" {
  description = "Maximum retry attempts for failed DynamoDB stream records"
  type        = number
  default     = 3
}

variable "create_alias" {
  description = "Whether to create a Lambda alias"
  type        = bool
  default     = false
}

variable "alias_name" {
  description = "Name for the Lambda alias"
  type        = string
  default     = "live"
}

variable "alias_description" {
  description = "Description for the Lambda alias"
  type        = string
  default     = ""
}

variable "publish" {
  description = "Whether to publish creation/change as new Lambda Function Version"
  type        = bool
  default     = false
}

variable "tags" {
  description = "A map of tags to assign to resources"
  type        = map(string)
  default     = {}
}