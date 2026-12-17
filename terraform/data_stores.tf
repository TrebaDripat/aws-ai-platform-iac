# =============================================================================
# Secrets Manager Containers (Values populated out-of-band; never in git/state)
# =============================================================================

resource "aws_secretsmanager_secret" "llm_provider_keys" {
  name                    = "${local.name_prefix}/llm-provider-keys"
  description             = "JSON secret holding ANTHROPIC_API_KEY and OPENAI_API_KEY (populate via AWS console/CLI)."
  recovery_window_in_days = var.environment == "prod" ? 30 : 7
}

resource "aws_secretsmanager_secret" "database_url" {
  name                    = "${local.name_prefix}/database-url"
  description             = "PostgreSQL TLS connection string for AI services."
  recovery_window_in_days = var.environment == "prod" ? 30 : 7
}

resource "aws_secretsmanager_secret" "redis_auth" {
  name                    = "${local.name_prefix}/redis-auth-token"
  description             = "ElastiCache Redis AUTH token and TLS URL."
  recovery_window_in_days = var.environment == "prod" ? 30 : 7
}

# =============================================================================
# RDS PostgreSQL 16 (pgvector-compatible, isolated private subnets, encrypted)
# =============================================================================

resource "aws_db_subnet_group" "postgres" {
  name       = "${local.name_prefix}-pg-subnets"
  subnet_ids = aws_subnet.private_data[*].id
}

resource "aws_db_instance" "postgres" {
  identifier                      = "${local.name_prefix}-pg16"
  engine                          = "postgres"
  engine_version                  = "16.6"
  instance_class                  = var.db_instance_class
  allocated_storage               = var.db_allocated_storage_gb
  max_allocated_storage           = var.db_allocated_storage_gb * 5
  storage_type                    = "gp3"
  storage_encrypted               = true
  db_name                         = "ai_platform"
  username                        = "ai_admin"
  manage_master_user_password     = true
  db_subnet_group_name            = aws_db_subnet_group.postgres.name
  vpc_security_group_ids          = [aws_security_group.rds.id]
  publicly_accessible             = false
  multi_az                        = var.db_multi_az
  backup_retention_period         = var.environment == "prod" ? 14 : 3
  deletion_protection             = var.environment == "prod"
  skip_final_snapshot             = var.environment != "prod"
  final_snapshot_identifier       = var.environment == "prod" ? "${local.name_prefix}-pg-final" : null
  auto_minor_version_upgrade      = true
  performance_insights_enabled    = true
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]
}

# =============================================================================
# ElastiCache Redis (Encryption at rest + TLS in transit, isolated subnets)
# =============================================================================

resource "aws_elasticache_subnet_group" "redis" {
  name       = "${local.name_prefix}-redis-subnets"
  subnet_ids = aws_subnet.private_data[*].id
}

resource "aws_elasticache_replication_group" "redis" {
  replication_group_id       = "${local.name_prefix}-redis"
  description                = "Encrypted Redis store for L1/L2 LLM cache, atomic budgets, and BullMQ queues"
  engine                     = "redis"
  engine_version             = "7.1"
  node_type                  = var.redis_node_type
  num_cache_clusters         = var.environment == "prod" ? 2 : 1
  automatic_failover_enabled = var.environment == "prod"
  parameter_group_name       = "default.redis7"
  port                       = 6379
  subnet_group_name          = aws_elasticache_subnet_group.redis.name
  security_group_ids         = [aws_security_group.redis.id]
  at_rest_encryption_enabled = true
  transit_encryption_enabled = true
  snapshot_retention_limit   = var.environment == "prod" ? 7 : 1
}
