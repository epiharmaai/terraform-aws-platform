provider "aws" {
  region              = var.region
  allowed_account_ids = [var.expected_account_id]

  default_tags {
    tags = local.tags
  }
}

locals {
  name = "workbench-${var.profile.environment}"
  tags = {
    Project     = "workbench"
    Environment = var.profile.environment
    Owner       = var.profile.owner
    ManagedBy   = "terraform"
  }
  az_slots   = { for suffix, slot in var.profile.zones : "${var.region}${suffix}" => slot }
  repository = split("@", join("/", slice(split("/", var.workload.image), 1, length(split("/", var.workload.image)))))[0]
}

module "network" {
  source    = "./modules/network"
  providers = { aws = aws }

  name          = local.name
  region        = var.region
  vpc_cidr      = var.profile.vpc_cidr
  az_slots      = local.az_slots
  nat_mode      = var.profile.nat_mode
  ingress_cidrs = var.profile.ingress_cidrs
}

module "data" {
  source    = "./modules/data"
  providers = { aws = aws }

  name             = local.name
  account_id       = var.expected_account_id
  region           = var.region
  data_subnet_ids  = module.network.subnet_ids.data
  database_sg_id   = module.network.security_groups.database
  database         = var.profile.db
  protect_database = var.profile.environment != "dev"
}

module "service" {
  source    = "./modules/service"
  providers = { aws = aws }

  name               = local.name
  region             = var.region
  account_id         = var.expected_account_id
  vpc_id             = module.network.vpc_id
  public_subnet_ids  = module.network.public_subnets_ready
  app_subnet_ids     = module.network.application_subnets_ready
  edge_sg_id         = module.network.security_groups.edge
  app_sg_id          = module.network.security_groups.app
  desired_count      = var.profile.tasks
  image              = var.workload.image
  repository         = local.repository
  certificate_arn    = var.workload.certificate_arn
  database_endpoint  = module.data.database_endpoint
  bucket_name        = module.data.bucket_name
  bucket_arn         = module.data.bucket_arn
  object_key_arn     = module.data.encryption_key_arn
  log_retention_days = var.profile.environment == "prod" ? 90 : 30
}

resource "terraform_data" "deployment_contract" {
  lifecycle {
    precondition {
      condition = (
        startswith(var.workload.image, "${var.expected_account_id}.dkr.ecr.${var.region}.amazonaws.com/") &&
        startswith(var.workload.certificate_arn, "arn:aws:acm:${var.region}:${var.expected_account_id}:certificate/")
      )
      error_message = "ECR and ACM must match the explicitly approved workload account and region."
    }
  }
}
