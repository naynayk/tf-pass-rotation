# tf-pass-rotation

Substrate-agnostic Terraform module that manages two random passwords, **active** and **backup**:

- generates both on first apply,
- rotates (regenerates) **only the backup** password on request,
- swaps active and backup **without regenerating anything**,
- is idempotent: a plain `apply` never changes a password,
- converges in a single `terraform apply` per operation (limit: two),
- bonus: rotate and swap can never happen in the same run.

Only `hashicorp/random` is used - no cloud provider, no external secret store.

## Layout

```
modules/password-pair/      the module (main/variables/outputs/versions + tests/)
examples/basic/             root configuration using the module (+ swap.auto.tfvars)
tf-apply.sh                 wrapper: apply | rotate | swap | status
```

## Design

| Requirement | How it is met |
|---|---|
| Two passwords | `random_password.slot[0]` and `[1]`, no `keepers`, so nothing regenerates implicitly. |
| Active / backup roles | Pure function of the integer input `swap_count`: even -> slot 0 is active, odd -> slot 1 is active. |
| Swap | `swap_count + 1`. Only the output mapping changes, password values are untouched. |
| Rotate backup only | `terraform apply -replace=module.passwords.random_password.slot[<backup index>]`; the index comes from the `backup_slot_index` output. The active slot is never in the plan. |
| Idempotent | Without `-replace` there is no input that can change a password. Re-running with the same inputs gives `No changes`. |
| <= 2 applies | Every operation (create, rotate, swap) is exactly one apply. |
| No rotate + swap together | `tf-apply.sh` runs one operation per call and, before rotating or swapping, refuses to continue if a swap is pending (state `swap_count` != `swap.auto.tfvars`) or `terraform plan -detailed-exitcode` reports any change. |

Why `swap_count` is a counter and not a "trigger" string: a string cannot say *which way* to flip. A counter
makes the role mapping deterministic and repeatable (swap as often as you like).

Why rotation uses `-replace` instead of `keepers`: Terraform cannot express "regenerate whichever slot is the
backup *right now*" declaratively, because that depends on history. Putting the same `keepers` on both slots
would regenerate the active password too.

## Usage

```bash
# one-time
cd examples/basic && terraform init && cd ../..
chmod +x tf-apply.sh

./tf-apply.sh apply  -auto-approve   # create both passwords (re-run any time: no changes)
./tf-apply.sh rotate -auto-approve   # new backup password, active untouched
./tf-apply.sh swap   -auto-approve   # backup becomes active and vice versa
./tf-apply.sh status
```

Read the values (they are `sensitive`):

```bash
terraform -chdir=examples/basic output -raw active_password
terraform -chdir=examples/basic output -raw backup_password
```

`swap.auto.tfvars` stores the current `swap_count` and is loaded automatically. **Keep it with the state**
(commit it for real setups); a plain `terraform apply` without it would reset the roles to `swap_count = 0`.

Module inputs:

| Name | Type | Default | Description |
|---|---|---|---|
| `password_length` | number | `24` | Length of each password (12-128). |
| `special_characters` | bool | `true` | Allow special characters. |
| `swap_count` | number | `0` | Even: slot 0 active; odd: slot 1 active. Increment to swap. |

Module outputs: `active_password` (sensitive), `backup_password` (sensitive), `active_slot_index`,
`backup_slot_index`, `swap_count`.

## Walkthrough

| Step | Command | Result |
|---|---|---|
| 1 | `apply` | slot0 = active (A), slot1 = backup (B) |
| 2 | `apply` | No changes |
| 3 | `rotate` | active = A, backup = B' |
| 4 | `swap` | active = B', backup = A |
| 5 | `rotate` | active = B' (untouched), backup = A' |
| 6 | `swap` | active = A', backup = B' |

## Tests

```bash
cd modules/password-pair
terraform init
terraform test        # Terraform >= 1.7
```

Covered: creation, idempotent re-apply, backup-only rotation, swap without regeneration, rotation after a swap
only touching the new backup, swapping back, input validation.

## Notes and limitations

- The guarantee "rotate and swap never together" is enforced by `tf-apply.sh`. Someone running raw
  `terraform apply -var swap_count=... -replace=...` bypasses it (an external tool is allowed by the task).
- Passwords live in Terraform state in plain text. Use a remote backend with encryption and restricted access;
  never commit state files (see `.gitignore`).
