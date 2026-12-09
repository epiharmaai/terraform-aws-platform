output "alb_dns_name" { value = aws_lb.edge.dns_name }

output "contract" {
  value = {
    app_public_ip       = one(aws_ecs_service.app.network_configuration).assign_public_ip
    execute_command     = aws_ecs_service.app.enable_execute_command
    desired_tasks       = aws_ecs_service.app.desired_count
    tls_protocol        = aws_lb_listener.tls.protocol
    redirect_protocol   = one(one(aws_lb_listener.redirect.default_action).redirect).protocol
    deployment_rollback = one(aws_ecs_service.app.deployment_circuit_breaker).rollback
    log_retention_days  = aws_cloudwatch_log_group.app.retention_in_days
    health_port         = aws_lb_target_group.app.port
  }
}
