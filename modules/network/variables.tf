variable "name" { type = string }
variable "region" { type = string }
variable "vpc_cidr" { type = string }
variable "az_slots" { type = map(number) }
variable "nat_mode" { type = string }
variable "ingress_cidrs" { type = set(string) }
