# Run from modules/password-pair:  terraform init && terraform test
# Needs Terraform >= 1.7 (plan_options.replace in run blocks).

variables {
  password_length    = 16
  special_characters = true
}

run "initial_creation" {
  command = apply

  variables {
    swap_count = 0
  }

  assert {
    condition     = output.active_password != output.backup_password
    error_message = "active and backup must be different passwords"
  }

  assert {
    condition     = length(output.active_password) == 16 && length(output.backup_password) == 16
    error_message = "passwords must have the requested length"
  }

  assert {
    condition     = output.active_slot_index == 0 && output.backup_slot_index == 1
    error_message = "slot 0 must be active initially"
  }
}

run "idempotent_second_apply" {
  command = apply

  variables {
    swap_count = 0
  }

  assert {
    condition     = output.active_password == run.initial_creation.active_password && output.backup_password == run.initial_creation.backup_password
    error_message = "a plain re-apply must not change any password"
  }
}

run "rotate_backup_only" {
  command = apply

  variables {
    swap_count = 0
  }

  plan_options {
    replace = [random_password.slot[1]]
  }

  assert {
    condition     = output.active_password == run.initial_creation.active_password
    error_message = "rotation must not touch the active password"
  }

  assert {
    condition     = output.backup_password != run.initial_creation.backup_password
    error_message = "rotation must regenerate the backup password"
  }
}

run "swap" {
  command = apply

  variables {
    swap_count = 1
  }

  assert {
    condition     = output.active_password == run.rotate_backup_only.backup_password
    error_message = "after swap the old backup must be active"
  }

  assert {
    condition     = output.backup_password == run.rotate_backup_only.active_password
    error_message = "after swap the old active must be backup"
  }

  assert {
    condition     = output.active_slot_index == 1 && output.backup_slot_index == 0
    error_message = "slot 1 must be active after one swap"
  }
}

run "rotate_after_swap_touches_only_new_backup" {
  command = apply

  variables {
    swap_count = 1
  }

  plan_options {
    replace = [random_password.slot[0]]
  }

  assert {
    condition     = output.active_password == run.swap.active_password
    error_message = "active password must survive rotation after a swap"
  }

  assert {
    condition     = output.backup_password != run.swap.backup_password
    error_message = "backup password must be regenerated"
  }
}

run "swap_back" {
  command = apply

  variables {
    swap_count = 2
  }

  assert {
    condition     = output.active_password == run.rotate_after_swap_touches_only_new_backup.backup_password
    error_message = "second swap must hand the rotated password back to the active role"
  }

  assert {
    condition     = output.backup_password == run.rotate_after_swap_touches_only_new_backup.active_password
    error_message = "second swap must keep the other password as backup"
  }
}

run "final_idempotency" {
  command = apply

  variables {
    swap_count = 2
  }

  assert {
    condition     = output.active_password == run.swap_back.active_password && output.backup_password == run.swap_back.backup_password
    error_message = "re-apply with unchanged inputs must not change anything"
  }
}

run "reject_short_password" {
  command = plan

  variables {
    password_length = 8
  }

  expect_failures = [var.password_length]
}

run "reject_negative_swap_count" {
  command = plan

  variables {
    swap_count = -1
  }

  expect_failures = [var.swap_count]
}
