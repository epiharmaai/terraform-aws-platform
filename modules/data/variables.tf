variable "name" { type = string }
variable "account_id" { type = string }
variable "region" { type = string }
variable "data_subnet_ids" { type = list(string) }
variable "database_sg_id" { type = string }
variable "protect_database" { type = bool }
variable "database" {
  type = object({
    instance_class = string
    backup_days    = number
    multi_az       = bool
  })
}
