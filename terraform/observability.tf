resource "aws_cloudwatch_log_group" "gateway" {
  name              = "/ecs/${local.name_prefix}/llm-gateway"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_group" "search" {
  name              = "/ecs/${local.name_prefix}/hybrid-search"
  retention_in_days = var.log_retention_days
}

resource "aws_sns_topic" "alerts" {
  name              = "${local.name_prefix}-ops-alerts"
  kms_master_key_id = "alias/aws/sns"
}

resource "aws_sns_topic_subscription" "email" {
  count     = var.alert_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "${local.name_prefix}-alb-5xx-spike"
  alarm_description   = "Triggers when ALB returns >= 5 HTTP 5xx errors in 5 minutes"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 300
  statistic           = "Sum"
  threshold           = 5
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.main.arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "gateway_p95_latency" {
  alarm_name          = "${local.name_prefix}-gateway-p95-latency"
  alarm_description   = "Triggers when LLM Gateway p95 response time exceeds 2.5 seconds across 2 consecutive periods"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "TargetResponseTime"
  namespace           = "AWS/ApplicationELB"
  period              = 300
  extended_statistic  = "p95"
  threshold           = 2.5
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.main.arn_suffix
    TargetGroup  = aws_lb_target_group.gateway.arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "gateway_cpu_high" {
  alarm_name          = "${local.name_prefix}-gateway-cpu-high"
  alarm_description   = "Triggers when LLM Gateway ECS service average CPU exceeds 80%"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ECS"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  treat_missing_data  = "notBreaching"

  dimensions = {
    ClusterName = aws_ecs_cluster.main.name
    ServiceName = aws_ecs_service.gateway.name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
