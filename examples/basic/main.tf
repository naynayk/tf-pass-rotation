terraform {
  required_version = ">= 1.5.0"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = ">= 3.5.0"
    }
  }
}

# Persisted in swap.auto.tfvars by ../../tf-apply.sh (do not edit by hand)
variable "swap_count" {
  type    = number
  default = 0
}

module "passwords" {
  source = "../../modules/password-pair"

  password_length    = 24
  special_characters = true
  swap_count         = var.swap_count
}

output "active_password" {
  value     = module.passwords.active_password
  sensitive = true
}

output "backup_password" {
  value     = module.passwords.backup_password
  sensitive = true
}

output "active_slot_index" {
  value = module.passwords.active_slot_index
}

output "backup_slot_index" {
  value = module.passwords.backup_slot_index
}

output "swap_count" {
  value = module.passwords.swap_count
}
