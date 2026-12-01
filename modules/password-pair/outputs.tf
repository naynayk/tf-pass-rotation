output "active_password" {
  description = "Password that currently has the active role"
  value       = random_password.slot[local.active_slot_index].result
  sensitive   = true
}

output "backup_password" {
  description = "Password that currently has the backup role"
  value       = random_password.slot[local.backup_slot_index].result
  sensitive   = true
}

output "active_slot_index" {
  description = "Index (0 or 1) of the slot that currently holds the active password"
  value       = local.active_slot_index
}

output "backup_slot_index" {
  description = "Index (0 or 1) of the slot that currently holds the backup password. This is the slot rotation replaces"
  value       = local.backup_slot_index
}

output "swap_count" {
  description = "swap_count the module was applied with (used by tf-apply.sh to detect a pending swap)"
  value       = var.swap_count
}
