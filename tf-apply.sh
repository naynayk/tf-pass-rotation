#!/usr/bin/env bash
# Wrapper that performs exactly ONE operation per run, so rotate and swap can never happen together.
#
#   ./tf-apply.sh apply  [terraform apply args]   create / converge (idempotent)
#   ./tf-apply.sh rotate [terraform apply args]   regenerate ONLY the current backup password
#   ./tf-apply.sh swap   [terraform apply args]   swap active and backup (no regeneration)
#   ./tf-apply.sh status                          show roles and swap_count
#
# Env: TF_DIR (default examples/basic), MODULE_ADDR (default module.passwords)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="${TF_DIR:-$SCRIPT_DIR/examples/basic}"
MODULE_ADDR="${MODULE_ADDR:-module.passwords}"
VARS_FILE="$TF_DIR/swap.auto.tfvars"

tf()  { terraform -chdir="$TF_DIR" "$@"; }
die() { echo "ERROR: $*" >&2; exit 1; }

file_swap_count() {
  local v=""
  if [[ -f "$VARS_FILE" ]]; then
    v="$(sed -n 's/^swap_count[[:space:]]*=[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$VARS_FILE" | head -n1)"
  fi
  echo "${v:-0}"
}

write_swap_count() { echo "swap_count = $1" > "$VARS_FILE"; }

# Refuse to rotate/swap while anything else is pending (an unapplied swap, drift, a first run).
# This is what makes "rotate + swap in one run" impossible, even if swap.auto.tfvars was edited by hand
require_converged() {
  local state_swap file_swap rc=0
  state_swap="$(tf output -raw swap_count 2>/dev/null)" \
    || die "No applied state found. Run '$0 apply' first."
  file_swap="$(file_swap_count)"
  [[ "$state_swap" == "$file_swap" ]] \
    || die "A swap is pending (state swap_count=$state_swap, $VARS_FILE=$file_swap). Run '$0 apply' first."

  tf plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1 || rc=$?
  case "$rc" in
    0) ;;
    2) die "There are pending changes. Run '$0 apply' first, then retry." ;;
    *) die "terraform plan failed (exit $rc). Fix that first." ;;
  esac
}

ACTION="${1:-}"
[[ $# -gt 0 ]] && shift

case "$ACTION" in
  apply)
    tf init -input=false >/dev/null
    tf apply "$@"
    ;;

  rotate)
    require_converged
    idx="$(tf output -raw backup_slot_index)"
    echo ">> Rotating backup password (slot $idx); active password stays untouched"
    tf apply -replace="${MODULE_ADDR}.random_password.slot[${idx}]" "$@"
    ;;

  swap)
    require_converged
    prev="$(file_swap_count)"
    next=$((prev + 1))
    echo ">> Swapping active/backup (swap_count $prev -> $next); no password is regenerated"
    write_swap_count "$next"
    if ! tf apply "$@"; then
      write_swap_count "$prev"
      die "apply failed or was cancelled; swap_count restored to $prev"
    fi
    ;;

  status)
    echo "swap_count (file):  $(file_swap_count)"
    echo "swap_count (state): $(tf output -raw swap_count 2>/dev/null || echo n/a)"
    echo "active slot:        $(tf output -raw active_slot_index 2>/dev/null || echo n/a)"
    echo "backup slot:        $(tf output -raw backup_slot_index 2>/dev/null || echo n/a)"
    ;;

  *)
    sed -n '2,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
    exit 2
    ;;
esac
