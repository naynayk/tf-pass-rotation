variable "password_length" {
  description = "Length of each generated password."
  type        = number
  default     = 24

  validation {
    condition     = var.password_length >= 12 && var.password_length <= 128 && floor(var.password_length) == var.password_length
    error_message = "password_length must be an integer between 12 and 128."
  }
}

variable "special_characters" {
  description = "Whether the generated passwords may contain special characters."
  type        = bool
  default     = true
}

variable "swap_count" {
  description = <<-EOT
    Number of swaps performed so far. Even = slot 0 is active, odd = slot 1 is active.
    Increment it by one to swap the active and the backup password (passwords are NOT regenerated).
    Normally managed by tf-apply.sh, which persists it in swap.auto.tfvars.
  EOT
  type        = number
  default     = 0

  validation {
    condition     = var.swap_count >= 0 && floor(var.swap_count) == var.swap_count
    error_message = "swap_count must be a non-negative integer."
  }
}
