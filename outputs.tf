output "platform_contract" {
  description = "Reviewable topology and safety settings, not credentials."
  value = {
    network = module.network.contract
    data    = module.data.contract
    service = module.service.contract
  }
}

output "application_dns_name" {
  description = "Create a DNS alias matching the provided ACM certificate before serving traffic."
  value       = module.service.alb_dns_name
}
