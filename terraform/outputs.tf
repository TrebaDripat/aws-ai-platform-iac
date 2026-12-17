output "alb_dns_name" {
  description = "Public DNS name of the Application Load Balancer."
  value       = aws_lb.main.dns_name
}

output "ecs_cluster_name" {
  description = "ECS Fargate cluster name."
  value       = aws_ecs_cluster.main.name
}

output "gateway_ecr_repository_url" {
  description = "Immutable ECR repository URL for llm-reliability-gateway."
  value       = aws_ecr_repository.gateway.repository_url
}

output "search_ecr_repository_url" {
  description = "Immutable ECR repository URL for hybrid-search-benchmark."
  value       = aws_ecr_repository.search.repository_url
}

output "rds_endpoint" {
  description = "Private VPC endpoint for RDS PostgreSQL 16 (not publicly accessible)."
  value       = aws_db_instance.postgres.endpoint
}

output "redis_primary_endpoint" {
  description = "Private TLS endpoint for ElastiCache Redis."
  value       = aws_elasticache_replication_group.redis.primary_endpoint_address
}

output "github_oidc_deploy_role_arn" {
  description = "IAM Role ARN configured in GitHub Actions AWS_DEPLOY_ROLE_ARN secret."
  value       = aws_iam_role.github_deploy.arn
}

output "secrets_arns" {
  description = "Secrets Manager ARNs to populate out-of-band before first task start."
  value = {
    llm_provider_keys = aws_secretsmanager_secret.llm_provider_keys.arn
    database_url      = aws_secretsmanager_secret.database_url.arn
    redis_auth        = aws_secretsmanager_secret.redis_auth.arn
  }
}
