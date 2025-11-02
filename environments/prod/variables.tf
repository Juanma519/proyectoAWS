variable "lambda_function_name" {
  description = "The name of the Lambda function"
  type        = string
}

variable "lambda_timeout" {
  description = "The timeout for the Lambda function in seconds"
  type        = number
  default     = 30
}

variable "dynamodb_table_name" {
  description = "The name of the DynamoDB table"
  type        = string
}

variable "dynamodb_primary_key" {
  description = "The primary key for the DynamoDB table"
  type        = string
}

variable "sqs_queue_name" {
  description = "The name of the SQS queue"
  type        = string
}

variable "s3_bucket_name" {
  description = "The name of the S3 bucket"
  type        = string
}

variable "rds_database_name" {
  description = "The name of the RDS database"
  type        = string
}

variable "rds_instance_type" {
  description = "The instance type for the RDS database"
  type        = string
  default     = "db.t2.micro"
}

variable "vpc_cidr" {
  description = "The CIDR block for the VPC"
  type        = string
}

variable "subnet_cidrs" {
  description = "The CIDR blocks for the subnets"
  type        = list(string)
}