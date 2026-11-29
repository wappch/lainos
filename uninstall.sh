#!/usr/bin/env bash
set -Eeuo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
action=${1:-uninstall}
[[ $action == uninstall || $action == --rollback ]] || { echo 'Usage: uninstall.sh [--rollback]' >&2; exit 2; }
if (( EUID != 0 )); then
    command -v sudo >/dev/null 2>&1 || { echo 'Run from the target user with sudo installed.' >&2; exit 1; }
    exec sudo bash "$ROOT/uninstall.sh" "$action"
fi
export LAINOS_ROOT=$ROOT
user=${LAINOS_TARGET_USER:-${SUDO_USER:-}}
[[ -n $user && $user != root ]] || { echo 'Run from the intended regular user account (sudo ./uninstall.sh).' >&2; exit 1; }
export LAINOS_TARGET_USER=$user
source "$ROOT/installer/common.sh"
source "$ROOT/installer/transactions.sh"
home=$(target_home)
[[ ! -L $home/.config ]] || { echo 'The ~/.config root is now a symlink; refusing rollback.' >&2; exit 1; }
TX_DIR=$(latest_transaction) || { echo "No completed or interrupted LainOS transaction exists for $user." >&2; exit 1; }
TX_ID=${TX_DIR##*/}
status=$(<"$TX_DIR/status")
[[ $status == complete || $status == in-progress ]] || { echo "Transaction $TX_ID cannot be restored (status: $status)." >&2; exit 1; }
printf 'This restores the snapshot from %s for user %s. Managed LainOS config directories will be removed or restored; unrelated config remains. System SDDM/assets and service states from that snapshot will be restored. Installed packages are left installed.\n' "$TX_ID" "$user"
if [[ $action == --rollback ]]; then
    printf 'Type ROLLBACK LAINOS to continue: '
    expected='ROLLBACK LAINOS'
else
    printf 'Type REMOVE LAINOS to continue: '
    expected='REMOVE LAINOS'
fi
IFS= read -r answer
[[ $answer == "$expected" ]] || { echo 'Cancelled.' >&2; exit 1; }
rollback_transaction
printf 'LainOS configuration transaction %s was rolled back. Other application configuration and installed packages were left in place.\n' "$TX_ID"
