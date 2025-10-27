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

# Aurora PostgreSQL cluster (Data API)
resource "aws_rds_cluster" "main" {
  cluster_identifier      = var.identifier
  engine                  = "aurora-postgresql"
  engine_version          = var.engine_version
  engine_mode             = "provisioned"
  database_name           = var.database_name
  master_username         = var.master_username
  master_password         = var.master_password
  db_subnet_group_name    = aws_db_subnet_group.main.name
  vpc_security_group_ids  = var.vpc_security_group_ids
  enable_http_endpoint    = true # Data API
  deletion_protection     = var.deletion_protection
  skip_final_snapshot     = var.skip_final_snapshot
  backup_retention_period = var.backup_retention_period

  tags = var.tags
}

# Aurora instances (al menos 1)
resource "aws_rds_cluster_instance" "main" {
  count                = 1
  identifier           = "${var.identifier}-instance-${count.index}"
  cluster_identifier   = aws_rds_cluster.main.id
  instance_class       = var.instance_class
  engine               = aws_rds_cluster.main.engine
  publicly_accessible  = false
  db_subnet_group_name = aws_db_subnet_group.main.name
}

# Secret de conexión para Data API
resource "aws_secretsmanager_secret" "rds" {
  name = "/${var.environment}/${var.identifier}/aurora-credentials"
  tags = var.tags
}

resource "aws_secretsmanager_secret_version" "rds" {
  secret_id = aws_secretsmanager_secret.rds.id
  secret_string = jsonencode({
    username            = var.master_username
    password            = var.master_password
    engine              = "postgres"
    host                = aws_rds_cluster.main.endpoint
    port                = aws_rds_cluster.main.port
    dbClusterIdentifier = aws_rds_cluster.main.id
    dbname              = var.database_name
    resourceArn         = aws_rds_cluster.main.arn
  })
}

# CloudWatch Event Rule for RDS events
resource "aws_cloudwatch_event_rule" "rds_events" {
  count       = var.enable_event_notifications ? 1 : 0
  name        = "${var.identifier}-rds-events"
  description = "Capture RDS database events"

  event_pattern = jsonencode({
    source      = ["aws.rds"]
    detail-type = ["RDS DB Cluster Event", "RDS DB Parameter Group Event"]
    detail = {
      SourceArn = [aws_rds_cluster.main.arn]
    }
  })

  tags = var.tags
}
