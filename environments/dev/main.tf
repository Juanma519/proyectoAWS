terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# Local variables
locals {
  common_tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "Terraform"
  }

  # Payroll-specific configurations
  payroll_table_name  = "${var.project_name}-${var.environment}-payroll"
  employee_queue_name = "${var.project_name}-${var.environment}-employee-queue"
}

# VPC Module
module "vpc" {
  source = "../../modules/vpc"

  environment          = var.environment
  region               = var.aws_region
  vpc_cidr             = var.vpc_cidr
  availability_zones   = var.availability_zones
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs

  tags = local.common_tags
}

# S3 Bucket Module - Tax Rules Storage
module "s3_payroll_rules" {
  source = "../../modules/s3"

  # Use a short random suffix to avoid global S3 name collisions
  bucket_name         = "${var.project_name}-${var.environment}-payroll-rules-${random_string.bucket_suffix.result}"
  versioning_enabled  = true
  block_public_access = true

  # Grant read access to the pre-existing execution role via bucket policy (optional, improves least privilege)
  bucket_policy = var.lambda_execution_role_arn != null ? jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Sid      : "AllowLabRoleRead",
        Effect   : "Allow",
        Principal: { AWS: var.lambda_execution_role_arn },
        Action   : ["s3:GetObject"],
        Resource : ["arn:aws:s3:::${var.project_name}-${var.environment}-payroll-rules-${random_string.bucket_suffix.result}/*"]
      }
    ]
  }) : null

  tags = merge(
    local.common_tags,
    {
      Purpose = "PayrollTaxRules"
    }
  )
}

# Random suffix to ensure global uniqueness for the S3 bucket name
resource "random_string" "bucket_suffix" {
  length  = 6
  lower   = true
  upper   = false
  numeric = true
  special = false
}

# DynamoDB Table Module - Payroll Records with Streams
module "dynamodb_payroll" {
  source = "../../modules/dynamodb"

  table_name   = local.payroll_table_name
  hash_key     = "EntityId"
  range_key    = "PeriodId"
  billing_mode = "PAY_PER_REQUEST"

  attributes = [
    {
      name = "EntityId"
      type = "S"
    },
    {
      name = "PeriodId"
      type = "S"
    },
    {
      name = "EstadoPago"
      type = "S"
    },
    {
      name = "FechaProcesamiento"
      type = "S"
    }
  ]

  global_secondary_indexes = [
    {
      name            = "EstadoPagoIndex"
      hash_key        = "EstadoPago"
      range_key       = "FechaProcesamiento"
      projection_type = "ALL"
    }
  ]

  stream_enabled    = true
  stream_view_type  = "NEW_AND_OLD_IMAGES"
  enable_encryption = true

  tags = merge(
    local.common_tags,
    {
      Purpose = "PayrollRecords"
    }
  )
}

# SQS Queue Module - Employee Processing Queue
module "sqs_employee_queue" {
  source = "../../modules/sqs"

  queue_name                 = local.employee_queue_name
  visibility_timeout_seconds = 300
  message_retention_seconds  = 345600 # 4 days
  enable_dlq                 = true
  max_receive_count          = 3

  # Allow the existing execution role to interact with the queue if IAM cannot be edited
  queue_policy = var.lambda_execution_role_arn != null ? jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Sid      : "AllowLabRoleSendReceive",
        Effect   : "Allow",
        Principal: { AWS: var.lambda_execution_role_arn },
        Action   : [
          "sqs:SendMessage",
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ],
        Resource : "*"
      }
    ]
  }) : null

  tags = merge(
    local.common_tags,
    {
      Purpose = "EmployeePayrollQueue"
    }
  )
}

# RDS Module - Employee Database
module "rds" {
  source = "../../modules/rds"

  identifier = "${var.project_name}-${var.environment}-employees"
  engine     = "postgres"
  # Let AWS choose a supported Aurora PostgreSQL version
  engine_version             = null
  instance_class             = var.rds_instance_class
  allocated_storage          = 20
  max_allocated_storage      = 100
  database_name              = var.rds_database_name
  master_username            = var.rds_master_username
  master_password            = var.rds_master_password
  subnet_ids                 = module.vpc.private_subnet_ids
  vpc_security_group_ids     = [module.vpc.rds_security_group_id]
  backup_retention_period    = 7
  skip_final_snapshot        = var.environment == "dev" ? true : false
  deletion_protection        = var.environment == "prod" ? true : false
  enable_event_notifications = false # Not needed for payroll system
  environment                = var.environment
  # Allow the existing execution role to read the Secrets Manager secret via resource policy
  secret_reader_principal_arn = var.lambda_execution_role_arn

  # Serverless v2 scaling (required for Data API HTTP endpoint support)
  serverlessv2_min_capacity = var.serverlessv2_min_capacity
  serverlessv2_max_capacity = var.serverlessv2_max_capacity

  tags = merge(
    local.common_tags,
    {
      Purpose = "EmployeeDatabase"
    }
  )
}

# Lambda Function 1: Employee Data Extractor (in VPC for RDS access)
module "lambda_employee_extractor" {
  source = "../../modules/lambda"

  function_name = "${var.project_name}-${var.environment}-employee-extractor"
  description   = "Extracts employee data from RDS and sends to SQS for payroll processing"
  handler       = "index.handler"
  runtime       = "nodejs18.x"
  timeout       = 300
  memory_size   = 512

  source_path    = "${path.module}/../../lambda-functions/function1"
  create_package = true

  vpc_config = {
    subnet_ids         = module.vpc.private_subnet_ids
    security_group_ids = [module.vpc.lambda_security_group_id]
  }

  # Use existing execution role from Academy account and avoid managing log group to prevent AlreadyExists
  existing_role_arn = var.lambda_execution_role_arn
  manage_log_group  = false

  environment_variables = {
    DB_HOST       = module.rds.instance_address
    DB_SECRET_ARN = module.rds.secret_arn
    DATABASE_NAME = var.rds_database_name
    SQS_QUEUE_URL = module.sqs_employee_queue.queue_url
    ENVIRONMENT   = var.environment
  }

  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "rds:DescribeDBInstances",
          "rds:Connect"
        ]
        Resource = module.rds.instance_arn
      },
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue"
        ]
        Resource = module.rds.secret_arn
      },
      {
        Effect = "Allow"
        Action = [
          "sqs:SendMessage",
          "sqs:GetQueueAttributes"
        ]
        Resource = module.sqs_employee_queue.queue_arn
      }
    ]
  })

  log_retention_days = 7

  tags = merge(
    local.common_tags,
    {
      Purpose = "EmployeeDataExtractor"
    }
  )
}

# Lambda Function 2: Payroll Calculator (in VPC for S3/DynamoDB access)
module "lambda_payroll_calculator" {
  source = "../../modules/lambda"

  function_name = "${var.project_name}-${var.environment}-payroll-calculator"
  description   = "Calculates payroll using tax rules from S3 and saves to DynamoDB"
  handler       = "index.handler"
  runtime       = "nodejs18.x"
  timeout       = 300
  memory_size   = 512

  source_path    = "${path.module}/../../lambda-functions/function2"
  create_package = true

  vpc_config = {
    subnet_ids         = module.vpc.private_subnet_ids
    security_group_ids = [module.vpc.lambda_security_group_id]
  }

  existing_role_arn = var.lambda_execution_role_arn
  manage_log_group  = false

  environment_variables = {
    DYNAMODB_TABLE_NAME = module.dynamodb_payroll.table_name
    S3_BUCKET_NAME      = module.s3_payroll_rules.bucket_name
    TAX_RULES_KEY       = "tax-rules.json"
    ENVIRONMENT         = var.environment
  }

  sqs_event_source_arn = module.sqs_employee_queue.queue_arn
  sqs_batch_size       = 10
  sqs_event_enabled    = true

  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:GetItem",
          "dynamodb:UpdateItem",
          "dynamodb:Query"
        ]
        Resource = [
          module.dynamodb_payroll.table_arn,
          "${module.dynamodb_payroll.table_arn}/index/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject"
        ]
        Resource = "${module.s3_payroll_rules.bucket_arn}/*"
      },
      {
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ]
        Resource = module.sqs_employee_queue.queue_arn
      }
    ]
  })

  log_retention_days = 7

  tags = merge(
    local.common_tags,
    {
      Purpose = "PayrollCalculator"
    }
  )
}

# Lambda Function 3: Bank Payment Processor (DynamoDB Streams trigger)
## Fake Bank API Lambda (separate function)
module "lambda_fake_bank_api" {
  source = "../../modules/lambda"

  function_name = "${var.project_name}-${var.environment}-fake-bank-api"
  description   = "Fake Bank API that returns 200/400 based on randint 0..6"
  handler       = "index.handler"
  runtime       = "nodejs18.x"
  timeout       = 10
  memory_size   = 128

  source_path    = "${path.module}/../../lambda-functions/fake-bank-api"
  create_package = true

  # Use existing execution role from Academy account
  existing_role_arn = var.lambda_execution_role_arn
  manage_log_group  = false

  environment_variables = {
    ENVIRONMENT = var.environment
  }

  log_retention_days = 7

  tags = merge(
    local.common_tags,
    {
      Purpose = "FakeBankAPI"
    }
  )
}

## Consumer Lambda that reads DynamoDB Stream and invokes Fake Bank API
module "lambda_bank_payment" {
  source = "../../modules/lambda"

  function_name = "${var.project_name}-${var.environment}-bank-payment"
  description   = "Processes payments via FakeAPI Bank when status is ListoParaPagar"
  handler       = "index.handler"
  runtime       = "nodejs18.x"
  timeout       = 60
  memory_size   = 256

  source_path    = "${path.module}/../../lambda-functions/function3"
  create_package = true

  environment_variables = {
    DYNAMODB_TABLE_NAME     = module.dynamodb_payroll.table_name
    FAKE_BANK_FUNCTION_NAME = module.lambda_fake_bank_api.function_name
    ENVIRONMENT             = var.environment
  }

  existing_role_arn = var.lambda_execution_role_arn
  manage_log_group  = false

  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:UpdateItem",
          "dynamodb:PutItem"
        ]
        Resource = module.dynamodb_payroll.table_arn
      },
      {
        Effect = "Allow"
        Action = [
          "dynamodb:GetRecords",
          "dynamodb:GetShardIterator",
          "dynamodb:DescribeStream",
          "dynamodb:ListStreams"
        ]
        Resource = "${module.dynamodb_payroll.table_arn}/stream/*"
      },
      {
        Effect = "Allow"
        Action = [
          "lambda:InvokeFunction"
        ]
        Resource = module.lambda_fake_bank_api.function_arn
      }
    ]
  })

  log_retention_days = 7

  tags = merge(
    local.common_tags,
    {
      Purpose = "BankPaymentProcessor"
    }
  )
}

# DynamoDB Stream Event Source for Lambda Bank Payment
resource "aws_lambda_event_source_mapping" "dynamodb_stream_to_bank_payment" {
  event_source_arn  = module.dynamodb_payroll.stream_arn
  function_name     = module.lambda_bank_payment.function_arn
  starting_position = "LATEST"
  batch_size        = 10

  filter_criteria {
    filter {
      pattern = jsonencode({
        eventName = ["INSERT", "MODIFY"]
        dynamodb = {
          NewImage = {
            EstadoPago = {
              S = ["ListoParaPagar"]
            }
          }
        }
      })
    }
  }
}

# EventBridge Rule: Monthly Payroll Schedule (1st of each month at midnight)
module "eventbridge_monthly_payroll" {
  source = "../../modules/eventbridge"

  rule_name        = "${var.project_name}-${var.environment}-monthly-payroll"
  rule_description = "Triggers payroll processing on the 1st day of each month"

  # Cron expression: At 00:00 on day 1 of every month
  schedule_expression = "cron(0 0 1 * ? *)"

  lambda_targets = [
    {
      id            = "employee-extractor"
      arn           = module.lambda_employee_extractor.function_arn
      function_name = module.lambda_employee_extractor.function_name
      retry_policy = {
        maximum_event_age      = 3600
        maximum_retry_attempts = 2
      }
    }
  ]

  tags = merge(
    local.common_tags,
    {
      Purpose = "MonthlyPayrollSchedule"
    }
  )
}

# Upload tax rules file to S3
resource "null_resource" "upload_tax_rules" {
  triggers = {
    file_hash = filemd5("${path.module}/../../payroll-rules/tax-rules.json")
  }

  provisioner "local-exec" {
    command = "aws s3 cp ${path.module}/../../payroll-rules/tax-rules.json s3://${module.s3_payroll_rules.bucket_name}/tax-rules.json"
  }

  depends_on = [module.s3_payroll_rules]
}
