terraform {
  required_version = "= 1.14.6"
}

# Built-in and provider-free: this exercises genuine plan JSON without
# pretending to be a cloud plan or creating even a local workload.
resource "terraform_data" "plan_shape" {
  input = "synthetic Terraform JSON contract"
}
