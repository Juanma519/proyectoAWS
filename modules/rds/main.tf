# DB Subnet Group
resource "aws_db_subnet_group" "main" {
  name       = "${var.identifier}-subnet-group"
  subnet_ids = var.subnet_ids

  tags = merge(
    var.tags,
    {
      Name = "${var.identifier}-subnet-group"
    }
  )
}

# PostgreSQL RDS Instance (Standard, not Aurora)
resource "aws_db_instance" "main" {
  identifier             = var.identifier
  engine                 = "postgres"
  engine_version         = var.engine_version != "" ? var.engine_version : "15.4"
  instance_class         = var.instance_class
  allocated_storage      = 20
  storage_type           = "gp2"
  storage_encrypted      = true
  
  db_name                = var.database_name
  username               = var.master_username
  password               = var.master_password
  
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = var.vpc_security_group_ids
  publicly_accessible    = false
  
  backup_retention_period = var.backup_retention_period
  skip_final_snapshot     = var.skip_final_snapshot
  deletion_protection     = var.deletion_protection
  
  # Performance and maintenance
  multi_az               = false  # Single AZ for dev/test
  auto_minor_version_upgrade = true
  
  tags = var.tags
}

# Secret de conexión para RDS
resource "aws_secretsmanager_secret" "rds" {
  # Use a prefix so creation never collides with a previous leftover secret
  name_prefix              = "/${var.environment}/${var.identifier}/rds-credentials-"
  recovery_window_in_days  = 0
  tags                     = var.tags
}

resource "aws_secretsmanager_secret_version" "rds" {
  secret_id = aws_secretsmanager_secret.rds.id
  secret_string = jsonencode({
    username   = var.master_username
    password   = var.master_password
    engine     = "postgres"
    host       = aws_db_instance.main.address
    port       = aws_db_instance.main.port
    dbname     = var.database_name
  })
}

# Optional resource policy to allow a specific principal to read the secret
resource "aws_secretsmanager_secret_policy" "allow_reader" {
  count     = var.secret_reader_principal_arn != null ? 1 : 0
  secret_arn = aws_secretsmanager_secret.rds.arn
  policy     = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Sid      = "AllowSecretRead",
        Effect   = "Allow",
        Principal= { AWS = var.secret_reader_principal_arn },
        Action   = ["secretsmanager:GetSecretValue"],
        Resource = aws_secretsmanager_secret.rds.arn
      }
    ]
  })
}

# CloudWatch Event Rule for RDS events
resource "aws_cloudwatch_event_rule" "rds_events" {
  count       = var.enable_event_notifications ? 1 : 0
  name        = "${var.identifier}-rds-events"
  description = "Capture RDS database events"

  event_pattern = jsonencode({
    source      = ["aws.rds"]
    detail-type = ["RDS DB Instance Event"]
    detail = {
      SourceArn = [aws_db_instance.main.arn]
    }
  })

  tags = var.tags
}
