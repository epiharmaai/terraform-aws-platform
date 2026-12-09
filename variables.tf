variable "region" {
  type        = string
  description = "Explicit workload region. The CI allowlist is deliberately small."
  validation {
    condition     = contains(["eu-central-1", "eu-west-1"], var.region)
    error_message = "Use an approved EU region (eu-central-1 or eu-west-1)."
  }
}

variable "expected_account_id" {
  type        = string
  description = "Account allowlist for the workload provider. Examples use a synthetic ID."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "Supply the explicit 12-digit workload account ID."
  }
}

variable "profile" {
  description = "Environment contract; one deployment and state per account/profile pairing."
  type = object({
    environment = string
    owner       = string
    vpc_cidr    = string
    zones       = map(number)
    nat_mode    = optional(string, "single")
    tasks       = optional(number, 1)
    db = optional(object({
      instance_class = optional(string, "db.t4g.micro")
      backup_days    = optional(number, 7)
      multi_az       = optional(bool, false)
    }), {})
    ingress_cidrs = optional(set(string), ["0.0.0.0/0"])
  })

  validation {
    condition = (
      contains(["dev", "stage", "prod"], var.profile.environment) &&
      can(regex("^[a-z][a-z0-9-]{1,20}$", var.profile.owner)) &&
      can(cidrnetmask(var.profile.vpc_cidr)) &&
      can(regex("/(1[6-9]|2[0-3])$", var.profile.vpc_cidr)) &&
      length(var.profile.zones) >= 2 && length(var.profile.zones) <= 3 &&
      length(distinct(values(var.profile.zones))) == length(var.profile.zones) &&
      alltrue([for k, v in var.profile.zones : can(regex("^[a-f]$", k)) && floor(v) == v && v >= 0 && v <= 3]) &&
      contains(["single", "per-az"], var.profile.nat_mode) &&
      var.profile.tasks == floor(var.profile.tasks) && var.profile.tasks >= 1 && var.profile.tasks <= 8 &&
      var.profile.db.backup_days == floor(var.profile.db.backup_days) &&
      var.profile.db.backup_days >= 7 && var.profile.db.backup_days <= 35 &&
      contains(["db.t4g.micro", "db.t4g.small", "db.m7g.large"], var.profile.db.instance_class) &&
      length(var.profile.ingress_cidrs) > 0 &&
      alltrue([for cidr in var.profile.ingress_cidrs : can(cidrnetmask(cidr))])
    )
    error_message = "Use a named environment/owner, nonoverlapping AZ slot indices 0-3, an IPv4 VPC /16 through /23, and approved sizing."
  }

  validation {
    condition = var.profile.environment != "prod" || (
      var.profile.nat_mode == "per-az" && var.profile.tasks >= 2 &&
      var.profile.db.multi_az && var.profile.db.backup_days >= 14 &&
      var.profile.db.instance_class != "db.t4g.micro"
    )
    error_message = "Production requires per-AZ NAT, at least two tasks, Multi-AZ RDS, at least 14 backup days, and more than a micro DB."
  }
}

variable "workload" {
  description = "Pre-existing ECR image and ACM certificate. No registry or certificate is created here."
  type = object({
    image           = string
    certificate_arn = string
  })

  validation {
    condition = (
      can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com/[a-z0-9][a-z0-9/_-]+@sha256:[a-f0-9]{64}$", var.workload.image)) &&
      can(regex("^arn:aws:acm:[a-z0-9-]+:[0-9]{12}:certificate/[a-f0-9-]{36}$", var.workload.certificate_arn))
    )
    error_message = "Use a private ECR image pinned by sha256 digest and an ACM certificate ARN."
  }
}
