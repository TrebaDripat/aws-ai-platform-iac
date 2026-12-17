variable "aws_region" {
  description = "AWS region for deployment."
  type        = string
  default     = "eu-central-1"
}

variable "project_name" {
  description = "Short lowercase project identifier used as resource prefix."
  type        = string
  default     = "ai-platform"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,24}$", var.project_name))
    error_message = "project_name must be 3-24 lowercase alphanumeric or hyphen characters."
  }
}

variable "environment" {
  description = "Deployment environment name (staging or prod)."
  type        = string
  default     = "staging"

  validation {
    condition     = contains(["staging", "prod"], var.environment)
    error_message = "environment must be either 'staging' or 'prod'."
  }
}

variable "vpc_cidr" {
  description = "CIDR block for the dedicated VPC."
  type        = string
  default     = "10.42.0.0/16"
}

variable "availability_zones" {
  description = "Two AWS availability zones for multi-AZ ALB, ECS, and private data subnets."
  type        = list(string)
  default     = ["eu-central-1a", "eu-central-1b"]

  validation {
    condition     = length(var.availability_zones) == 2
    error_message = "Provide exactly 2 availability zones."
  }
}

variable "enable_nat_gateway" {
  description = "Provision NAT Gateway so private ECS tasks reach external LLM APIs (Anthropic/OpenAI). Disable only if using private egress proxy."
  type        = bool
  default     = true
}

variable "acm_certificate_arn" {
  description = "Optional ACM certificate ARN for HTTPS (443) listener on ALB. When empty, ALB listens on HTTP 80 only for staging smoke tests."
  type        = string
  default     = ""
}

variable "gateway_image_tag" {
  description = "Immutable Git SHA image tag for llm-reliability-gateway (never 'latest')."
  type        = string

  validation {
    condition     = length(var.gateway_image_tag) >= 7 && var.gateway_image_tag != "latest"
    error_message = "gateway_image_tag must be an explicit immutable tag (e.g. git SHA), never 'latest'."
  }
}

variable "search_image_tag" {
  description = "Immutable Git SHA image tag for hybrid-search-benchmark API (never 'latest')."
  type        = string

  validation {
    condition     = length(var.search_image_tag) >= 7 && var.search_image_tag != "latest"
    error_message = "search_image_tag must be an explicit immutable tag (e.g. git SHA), never 'latest'."
  }
}

variable "gateway_desired_count" {
  description = "Desired number of Fargate tasks for LLM Reliability Gateway."
  type        = number
  default     = 2
}

variable "gateway_cpu" {
  description = "Fargate CPU units for LLM Gateway (256, 512, 1024, 2048)."
  type        = number
  default     = 512
}

variable "gateway_memory" {
  description = "Fargate memory (MiB) for LLM Gateway."
  type        = number
  default     = 1024
}

variable "search_desired_count" {
  description = "Desired number of Fargate tasks for Hybrid Search API."
  type        = number
  default     = 1
}

variable "search_cpu" {
  description = "Fargate CPU units for Hybrid Search ONNX service."
  type        = number
  default     = 1024
}

variable "search_memory" {
  description = "Fargate memory (MiB) for Hybrid Search ONNX service."
  type        = number
  default     = 2048
}

variable "db_instance_class" {
  description = "RDS PostgreSQL 16 (pgvector-ready) instance class."
  type        = string
  default     = "db.t4g.micro"
}

variable "db_allocated_storage_gb" {
  description = "Initial encrypted gp3 storage for RDS PostgreSQL (GiB)."
  type        = number
  default     = 20
}

variable "db_multi_az" {
  description = "Enable RDS Multi-AZ standby (true recommended for prod, false for staging cost control)."
  type        = bool
  default     = false
}

variable "redis_node_type" {
  description = "ElastiCache Redis node type for L1/L2 cache, budget counters, and BullMQ queues."
  type        = string
  default     = "cache.t4g.micro"
}

variable "cors_allowed_origins" {
  description = "Comma-separated explicit CORS origin allowlist injected into services (wildcard '*' forbidden)."
  type        = string
  default     = "https://app.example.com"

  validation {
    condition     = !strcontains(var.cors_allowed_origins, "*")
    error_message = "Wildcard CORS '*' is prohibited."
  }
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days."
  type        = number
  default     = 30
}

variable "github_repository" {
  description = "GitHub repository in 'owner/repo' format trusted by AWS IAM OIDC for passwordless CI/CD deploys."
  type        = string
  default     = "TrebaDripat/llm-reliability-gateway"

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "github_repository must be in 'owner/repo' format."
  }
}

variable "alert_email" {
  description = "Optional SNS email endpoint for CloudWatch production alerts."
  type        = string
  default     = ""
}
