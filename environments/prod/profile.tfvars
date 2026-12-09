# Synthetic account, ACM ARN and ECR digest; reviewed examples, not deployable inputs.
region              = "eu-central-1"
expected_account_id = "333333333333"
profile = {
  environment = "prod"
  owner       = "platform"
  vpc_cidr    = "10.42.0.0/16"
  zones       = { a = 0, b = 1 }
  nat_mode    = "per-az"
  tasks       = 2
  db = {
    instance_class = "db.m7g.large"
    multi_az       = true
    backup_days    = 14
  }
}
workload = {
  image           = "333333333333.dkr.ecr.eu-central-1.amazonaws.com/workbench/api@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  certificate_arn = "arn:aws:acm:eu-central-1:333333333333:certificate/11111111-2222-3333-4444-555555555555"
}
