terraform {
  required_version = "= 1.14.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 6.34.0"
    }
  }

  # CI initializes with -backend=false. Real configuration is intentionally
  # partial and must be supplied by an authorized platform operator.
  backend "s3" {
    encrypt      = true
    use_lockfile = true
  }
}
