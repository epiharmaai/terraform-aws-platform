# Synthetic account, ACM ARN and ECR digest; reviewed examples, not deployable inputs.
region              = "eu-central-1"
expected_account_id = "222222222222"
profile = {
  environment = "stage"
  owner       = "platform"
  vpc_cidr    = "10.41.0.0/16"
  zones       = { a = 0, b = 1 }
  db = {
    instance_class = "db.t4g.small"
  }
}
workload = {
  image           = "222222222222.dkr.ecr.eu-central-1.amazonaws.com/workbench/api@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  certificate_arn = "arn:aws:acm:eu-central-1:222222222222:certificate/11111111-2222-3333-4444-555555555555"
}
