#!/usr/bin/env bash
set -Eeuo pipefail

ROOT=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
export LAINOS_ROOT=$ROOT

die() { printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2; exit 1; }
if (( EUID != 0 )); then
    command -v sudo >/dev/null 2>&1 || die 'Run as a regular user with sudo installed.'
    exec sudo bash "$ROOT/install.sh" "$@"
fi

TARGET_USER=${LAINOS_TARGET_USER:-${SUDO_USER:-}}
[[ -n $TARGET_USER && $TARGET_USER != root ]] || die 'Run from the intended regular user account (sudo ./install.sh). Root installs are refused.'
export LAINOS_TARGET_USER=$TARGET_USER

source "$ROOT/installer/common.sh"
source "$ROOT/installer/preflight.sh"
source "$ROOT/installer/packages.sh"
source "$ROOT/installer/install-desktop.sh"
source "$ROOT/installer/install-themes.sh"
source "$ROOT/installer/install-wallpapers.sh"
source "$ROOT/installer/install-fonts.sh"
source "$ROOT/installer/install-sddm.sh"
source "$ROOT/installer/install-dotfiles.sh"
source "$ROOT/installer/transactions.sh"
source "$ROOT/installer/configure-services.sh"
source "$ROOT/installer/verify.sh"

handle_exit() {
    local status=$?
    trap - EXIT
    if (( status != 0 )) && [[ -n ${TX_DIR:-} && -d $TX_DIR && -f $TX_DIR/status && $(<"$TX_DIR/status") == in-progress ]]; then
        warn "Installation failed; restoring the recorded configuration snapshot ($TX_ID)."
        rollback_transaction || warn "Automatic rollback had errors. Run sudo $ROOT/rollback.sh."
    fi
    if [[ -n ${PREPARED_CONFIG:-} && $PREPARED_CONFIG == /var/tmp/lainos-config.* && -d $PREPARED_CONFIG && ! -L $PREPARED_CONFIG ]]; then
        rm -rf -- "$PREPARED_CONFIG"
    fi
    exit "$status"
}
trap handle_exit EXIT
banner
stage 'Preflight checks'
preflight
stage 'Review targeted configuration replacements'
show_install_plan
stage 'Install desktop packages'
warn 'The package stage performs a full Arch Linux update (pacman -Syu) before installing the desktop dependencies.'
install_packages
stage 'Prepare LainOS configuration'
prepare_config_tree
stage 'Create rollback snapshot'
begin_transaction
stage 'Install LainOS wallpaper and SDDM assets'
install_desktop_assets
stage 'Replace only identified desktop configurations'
replace_target_config
stage 'Configure system services and login'
configure_services
stage 'Verify installation'
verify_installation
printf '%s\n' complete > "$TX_DIR/status"
report
