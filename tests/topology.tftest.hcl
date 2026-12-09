mock_provider "aws" {}

variables {
  region              = "eu-central-1"
  expected_account_id = "111111111111"
  workload = {
    image           = "111111111111.dkr.ecr.eu-central-1.amazonaws.com/workbench/api@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    certificate_arn = "arn:aws:acm:eu-central-1:111111111111:certificate/11111111-2222-3333-4444-555555555555"
  }
}

run "dev_cost_and_cidr_contract" {
  command = plan
  variables {
    profile = {
      environment = "dev"
      owner       = "platform"
      vpc_cidr    = "10.40.0.0/16"
      zones       = { a = 0, c = 2 }
    }
  }

  assert {
    condition     = output.platform_contract.network.nat_count == 1
    error_message = "Dev should create a single shared NAT Gateway."
  }
  assert {
    condition = (
      join(",", output.platform_contract.network.app_cidrs) == "10.40.64.0/20,10.40.96.0/20" &&
      join(",", output.platform_contract.network.data_cidrs) == "10.40.128.0/20,10.40.160.0/20" &&
      join(",", output.platform_contract.network.zones) == "eu-central-1a,eu-central-1c"
    )
    error_message = "Network instances must retain the intended independent, stable slots."
  }
  assert {
    condition     = !anytrue(output.platform_contract.network.app_auto_ipv4) && !output.platform_contract.service.app_public_ip
    error_message = "Private workloads must not obtain public IPv4 addresses."
  }
  assert {
    condition     = output.platform_contract.service.desired_tasks == 1 && output.platform_contract.data.backup_days == 7
    error_message = "Unexpected changes to development defaults."
  }
}

run "production_hardened_contract" {
  command = plan
  variables {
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
  }
  assert {
    condition     = output.platform_contract.network.nat_count == 2 && output.platform_contract.service.desired_tasks == 2
    error_message = "Production topology does not span two independent AZ paths."
  }
  assert {
    condition = (
      output.platform_contract.data.multi_az &&
      output.platform_contract.data.protect_delete &&
      output.platform_contract.data.storage_encrypted &&
      output.platform_contract.data.managed_password &&
      !output.platform_contract.data.public_database &&
      output.platform_contract.data.bucket_block &&
      output.platform_contract.data.bucket_encryption == "aws:kms"
    )
    error_message = "Production data controls were weakened."
  }
  assert {
    condition = (
      output.platform_contract.service.tls_protocol == "HTTPS" &&
      output.platform_contract.service.redirect_protocol == "HTTPS" &&
      output.platform_contract.service.deployment_rollback &&
      !output.platform_contract.service.execute_command &&
      output.platform_contract.service.log_retention_days == 90
    )
    error_message = "Production edge and rollout safety contract was weakened."
  }
}

run "reject_insecure_production" {
  command = plan
  variables {
    profile = {
      environment = "prod"
      owner       = "platform"
      vpc_cidr    = "10.42.0.0/16"
      zones       = { a = 0, b = 1 }
    }
  }
  expect_failures = [var.profile]
}

run "reject_duplicate_cidr_slots" {
  command = plan
  variables {
    profile = {
      environment = "dev"
      owner       = "platform"
      vpc_cidr    = "10.40.0.0/16"
      zones       = { a = 0, b = 0 }
    }
  }
  expect_failures = [var.profile]
}

run "reject_subnet_too_small_for_alb" {
  command = plan
  variables {
    profile = {
      environment = "dev"
      owner       = "platform"
      vpc_cidr    = "10.40.0.0/24"
      zones       = { a = 0, b = 1 }
    }
  }
  expect_failures = [var.profile]
}

run "reject_cross_account_certificate" {
  command = plan
  variables {
    profile = {
      environment = "dev"
      owner       = "platform"
      vpc_cidr    = "10.40.0.0/16"
      zones       = { a = 0, b = 1 }
    }
    workload = {
      image           = "111111111111.dkr.ecr.eu-central-1.amazonaws.com/workbench/api@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
      certificate_arn = "arn:aws:acm:eu-central-1:222222222222:certificate/11111111-2222-3333-4444-555555555555"
    }
  }
  expect_failures = [terraform_data.deployment_contract]
}
