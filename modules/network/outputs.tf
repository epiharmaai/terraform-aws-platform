output "vpc_id" { value = aws_vpc.this.id }

output "subnet_ids" {
  value = {
    data = [for subnet in aws_subnet.data : subnet.id]
  }
}

output "public_subnets_ready" {
  value      = [for subnet in aws_subnet.public : subnet.id]
  depends_on = [aws_route.edge_default, aws_route_table_association.public]
}

output "application_subnets_ready" {
  value = [for subnet in aws_subnet.app : subnet.id]
  # ECS needs image/logging egress before launching tasks. A subnet ID alone
  # does not express that the route and route-table association are ready.
  depends_on = [aws_route.app_default, aws_route_table_association.app, aws_vpc_endpoint.s3]
}

output "security_groups" {
  value = { for tier, sg in aws_security_group.tier : tier => sg.id }
  # The consumer needs usable rules, not only an allocated security group ID.
  depends_on = [
    aws_vpc_security_group_ingress_rule.edge,
    aws_vpc_security_group_ingress_rule.app_from_edge,
    aws_vpc_security_group_ingress_rule.database_from_app,
    aws_vpc_security_group_egress_rule.edge_to_app,
    aws_vpc_security_group_egress_rule.app_to_database,
    aws_vpc_security_group_egress_rule.app_https,
  ]
}

output "contract" {
  value = {
    zones           = keys(aws_subnet.app)
    public_cidrs    = [for s in aws_subnet.public : s.cidr_block]
    app_cidrs       = [for s in aws_subnet.app : s.cidr_block]
    data_cidrs      = [for s in aws_subnet.data : s.cidr_block]
    nat_count       = length(aws_nat_gateway.app)
    app_auto_ipv4   = [for s in aws_subnet.app : s.map_public_ip_on_launch]
    db_ingress_port = aws_vpc_security_group_ingress_rule.database_from_app.from_port

  }
}
