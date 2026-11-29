#!/usr/bin/env bash

LAINOS_CONFIG_DIRS=(hypr waybar rofi mako foot kitty fish clipse)
LAINOS_CONFLICT_WORDS='waybar|hyprpaper|swww|swaybg|wpaperd|hypridle|mako|polkit-gnome|hyprpolkitagent'

transaction_base() { printf '/var/lib/lainos/transactions/%s\n' "$TARGET_USER"; }

discover_user_conflicts() {
    local home path base
    home=$(target_home)
    USER_CONFIG_CONFLICTS=()
    AUTOSTART_CONFLICTS=()
    USER_UNIT_CONFLICTS=()
    for base in "${LAINOS_CONFIG_DIRS[@]}"; do
        [[ -e $home/.config/$base || -L $home/.config/$base ]] && USER_CONFIG_CONFLICTS+=(".config/$base")
    done
    if [[ -d $home/.config/autostart ]]; then
        while IFS= read -r -d '' path; do
            if grep -Eiq "$LAINOS_CONFLICT_WORDS" "$path" 2>/dev/null; then
                AUTOSTART_CONFLICTS+=("${path#"$home/"}")
            fi
        done < <(find "$home/.config/autostart" -maxdepth 1 \( -type f -o -type l \) -name '*.desktop' -print0)
    fi
    if [[ -d $home/.config/systemd/user ]]; then
        while IFS= read -r -d '' path; do
            base=${path##*/}
            if [[ $base =~ (waybar|hyprpaper|swww|swaybg|wpaperd|hypridle|mako|polkit).*\.(service|timer|target)$ ]] || \
               grep -Eiq "$LAINOS_CONFLICT_WORDS" "$path" 2>/dev/null; then
                USER_UNIT_CONFLICTS+=("${path#"$home/"}")
            fi
        done < <(find "$home/.config/systemd/user" \( -type f -o -type l \) \
            \( -name '*.service' -o -name '*.timer' -o -name '*.target' \) -print0)
    fi
}

show_install_plan() {
    local home
    home=$(target_home)
    [[ ! -L $home/.config ]] || fail 'The ~/.config root is a symlink; refusing to replace an externally managed config tree.'
    discover_user_conflicts
    printf '\nLainOS will replace these application config directories when present:\n'
    if ((${#USER_CONFIG_CONFLICTS[@]})); then
        printf '  %s\n' "${USER_CONFIG_CONFLICTS[@]}"
    else
        printf '  (none found)\n'
    fi
    printf 'LainOS will back up matching desktop autostart entries and user services/timers:\n'
    if ((${#AUTOSTART_CONFLICTS[@]} + ${#USER_UNIT_CONFLICTS[@]})); then
        printf '  %s\n' "${AUTOSTART_CONFLICTS[@]}" "${USER_UNIT_CONFLICTS[@]}"
    else
        printf '  (none found)\n'
    fi
    printf 'Other ~/.config entries and files will be left in place.\n'
    printf 'LainOS will also back up any conflicting SDDM Current= selector and place its own theme override last.\n'
    local unit state
    for unit in gdm.service lightdm.service lxdm.service greetd.service ly.service; do
        state=$(systemctl is-enabled "$unit" 2>/dev/null || true)
        if [[ $state == enabled || $state == enabled-runtime || $state == linked || $state == linked-runtime ]]; then
            printf 'Display manager to disable while LainOS is active: %s (%s)\n' "$unit" "$state"
            if systemctl is-active --quiet "$unit"; then
                fail "Another display manager ($unit) is active. Log out and stop it before installing LainOS."
            fi
        fi
    done
    printf 'Type APPLY LAINOS to continue: '
    local answer
    IFS= read -r answer
    [[ $answer == 'APPLY LAINOS' ]] || fail 'Installation cancelled.'
}

snapshot_system_path() {
    local key=$1 path=$2
    install -d -m 0700 "$TX_DIR/system/present" "$TX_DIR/system/snapshots/$key"
    printf '%s\n' "$path" > "$TX_DIR/system/paths/$key"
    if [[ -e $path || -L $path ]]; then
        : > "$TX_DIR/system/present/$key"
        cp -a -- "$path" "$TX_DIR/system/snapshots/$key/item"
    fi
}

record_unit_state() {
    local scope=$1 unit=$2 value
    if [[ $scope == global ]]; then
        value=$(systemctl --global is-enabled "$unit" 2>/dev/null || true)
    else
        value=$(systemctl is-enabled "$unit" 2>/dev/null || true)
    fi
    printf '%s\n' "${value:-not-found}" > "$TX_DIR/system/states/${scope}-${unit}"
}

begin_transaction() {
    local home unit state
    home=$(target_home)
    TX_ID="$(date -u +%Y%m%dT%H%M%S.%N)-$$"
    TX_DIR="$(transaction_base)/$TX_ID"
    install -d -m 0700 "$(transaction_base)" "$TX_DIR/system/paths" "$TX_DIR/system/states" \
        "$TX_DIR/home-config/present" "$TX_DIR/home-extra/present" "$TX_DIR/current-state"
    printf '%s\n' in-progress > "$TX_DIR/status"
    printf '%s\n' "$TARGET_USER" > "$TX_DIR/username"
    printf '%s\n' "$home" > "$TX_DIR/home"
    snapshot_system_path sddm-theme /usr/share/sddm/themes/lainos-kawaiki
    snapshot_system_path wallpapers /usr/share/backgrounds/lainos
    snapshot_system_path sddm-dropin /etc/sddm.conf.d/zz-lainos.conf
    printf '%s\n' "$(systemctl get-default 2>/dev/null || printf unknown)" > "$TX_DIR/system/default-target"
    for unit in NetworkManager.service bluetooth.service sddm.service; do record_unit_state system "$unit"; done
    for unit in pipewire.socket pipewire-pulse.socket wireplumber.service; do record_unit_state global "$unit"; done
    for unit in gdm.service lightdm.service lxdm.service greetd.service ly.service; do
        record_unit_state system "$unit"
        state=$(<"$TX_DIR/system/states/system-$unit")
        if [[ $state == enabled || $state == enabled-runtime || $state == linked || $state == linked-runtime ]]; then
            if systemctl is-active --quiet "$unit"; then
                fail "Another display manager ($unit) is active. Log out and stop it before installing LainOS."
            fi
            systemctl disable "$unit"
            printf '%s\n' "$unit" >> "$TX_DIR/system/disabled-display-managers"
        fi
    done
    export TX_ID TX_DIR
}

backup_user_conflicts() {
    local home name rel source backup
    home=$(target_home)
    : > "$TX_DIR/user-config-backup-started"
    for name in "${LAINOS_CONFIG_DIRS[@]}"; do
        source="$home/.config/$name"
        if [[ -e $source || -L $source ]]; then
            : > "$TX_DIR/home-config/present/$name"
            mv -- "$source" "$TX_DIR/home-config/$name"
        fi
    done
    : > "$TX_DIR/home-extra.list"
    for rel in "${AUTOSTART_CONFLICTS[@]}" "${USER_UNIT_CONFLICTS[@]}"; do
        [[ -n $rel ]] || continue
        source="$home/$rel"
        [[ -e $source || -L $source ]] || continue
        backup="$TX_DIR/home-extra/$rel"
        install -d -m 0700 "$(dirname -- "$backup")" "$TX_DIR/home-extra/present/$(dirname -- "$rel")"
        : > "$TX_DIR/home-extra/present/$rel"
        mv -- "$source" "$backup"
        printf '%s\n' "$rel" >> "$TX_DIR/home-extra.list"
    done
}

target_user_systemctl() {
    local uid runtime
    uid=$(target_uid)
    runtime="/run/user/$uid"
    [[ -S $runtime/bus ]] || return 0
    command -v runuser >/dev/null 2>&1 || return 0
    runuser -u "$TARGET_USER" -- env XDG_RUNTIME_DIR="$runtime" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=$runtime/bus" systemctl --user "$@"
}

prepare_sddm_theme_overrides() {
    local path changed=0
    [[ -d /etc/sddm.conf.d ]] || install -d -m 0755 /etc/sddm.conf.d
    if [[ -f /etc/sddm.conf && ! -L /etc/sddm.conf ]]; then
        python "$ROOT/scripts/prepare-sddm-config.py" "$TX_DIR" /etc/sddm.conf
        [[ ! -f $TX_DIR/system/sddm-conflicts.list ]] || changed=1
    fi
    while IFS= read -r -d '' path; do
        python "$ROOT/scripts/prepare-sddm-config.py" "$TX_DIR" "$path"
        [[ ! -f $TX_DIR/system/sddm-conflicts.list ]] || changed=1
    done < <(find /etc/sddm.conf.d -maxdepth 1 -type f -name '*.conf' -print0 2>/dev/null)
    if (( changed )); then
        info "Conflicting SDDM Current= selectors were backed up and disabled; see $TX_DIR/system/sddm-conflicts.list"
    fi
}

activate_user_configuration() {
    local home path unit state rel
    home=$(target_home)
    # Stop only detected, user-scoped competitors when a user bus is present.
    for rel in "${USER_UNIT_CONFLICTS[@]}"; do
        unit=${rel##*/}
        [[ $unit == *.service || $unit == *.timer ]] && target_user_systemctl stop "$unit" >/dev/null 2>&1 || true
    done
    # A globally enabled wallpaper/bar service would start beside Hyprland's
    # exec-once entries. Mask it for this user only; never disable it globally.
    : > "$TX_DIR/home-extra/masks.list"
    for unit in hyprpaper.service waybar.service swww.service swaybg.service wpaperd.service; do
        state=$(systemctl --global is-enabled "$unit" 2>/dev/null || true)
        [[ $state == enabled || $state == enabled-runtime ]] || continue
        path="$home/.config/systemd/user/$unit"
        if [[ ! -e $path && ! -L $path ]]; then
            install -d -m 0755 "$(dirname -- "$path")"
            ln -s /dev/null "$path"
            chown -h "$TARGET_USER:$(id -gn "$TARGET_USER")" "$path"
            printf '%s\n' ".config/systemd/user/$unit" >> "$TX_DIR/home-extra/masks.list"
        fi
    done
    target_user_systemctl daemon-reload >/dev/null 2>&1 || true
}

restore_system_path() {
    local key=$1 path snapshot
    [[ -f $TX_DIR/system/paths/$key ]] || return 0
    IFS= read -r path < "$TX_DIR/system/paths/$key"
    snapshot="$TX_DIR/system/snapshots/$key/item"
    if [[ -e $path || -L $path ]]; then
        cp -a -- "$path" "$TX_DIR/current-state/system-$key" 2>/dev/null || true
        rm -rf -- "$path"
    fi
    if [[ -e $TX_DIR/system/present/$key ]]; then
        install -d -m 0755 "$(dirname -- "$path")"
        cp -a -- "$snapshot" "$path"
    fi
}

restore_unit_state() {
    local scope=$1 unit=$2 before
    [[ -f $TX_DIR/system/states/$scope-$unit ]] || return 0
    before=$(<"$TX_DIR/system/states/$scope-$unit")
    case "$before" in
        enabled|enabled-runtime|linked|linked-runtime)
            if [[ $scope == global ]]; then
                systemctl --global enable "$unit" >/dev/null 2>&1 || true
            elif [[ $scope == system ]]; then
                systemctl enable "$unit" >/dev/null 2>&1 || true
            fi
            ;;
        disabled)
            if [[ $scope == global ]]; then
                systemctl --global disable "$unit" >/dev/null 2>&1 || true
            elif [[ $scope == system ]]; then
                systemctl disable "$unit" >/dev/null 2>&1 || true
            fi
            ;;
        masked|masked-runtime)
            [[ $scope == system ]] && systemctl mask "$unit" >/dev/null 2>&1 || true
            ;;
    esac
}

rollback_transaction() {
    local home name rel source destination unit
    [[ -n ${TX_DIR:-} && -d $TX_DIR ]] || return 0
    home=$(<"$TX_DIR/home")
    if [[ -e $TX_DIR/config-deploy-started ]]; then
        for name in "${LAINOS_CONFIG_DIRS[@]}"; do
            destination="$home/.config/$name"
            if [[ -e $destination || -L $destination ]]; then
                install -d -m 0700 "$TX_DIR/current-state/config"
                cp -a -- "$destination" "$TX_DIR/current-state/config/$name" 2>/dev/null || true
                rm -rf -- "$destination"
            fi
            if [[ -e $TX_DIR/home-config/present/$name ]]; then
                install -d -m 0755 "$home/.config"
                cp -a -- "$TX_DIR/home-config/$name" "$destination"
            fi
        done
    elif [[ -e $TX_DIR/user-config-backup-started ]]; then
        for name in "${LAINOS_CONFIG_DIRS[@]}"; do
            destination="$home/.config/$name"
            if [[ ! -e $destination && ! -L $destination && -e $TX_DIR/home-config/present/$name ]]; then
                install -d -m 0755 "$home/.config"
                cp -a -- "$TX_DIR/home-config/$name" "$destination"
            fi
        done
    fi
    if [[ -f $TX_DIR/home-extra.list ]]; then
        while IFS= read -r rel; do
            [[ -n $rel ]] || continue
            destination="$home/$rel"
            source="$TX_DIR/home-extra/$rel"
            if [[ -e $TX_DIR/config-deploy-started && ( -e $destination || -L $destination ) ]]; then
                install -d -m 0700 "$TX_DIR/current-state/extra/$(dirname -- "$rel")"
                cp -a -- "$destination" "$TX_DIR/current-state/extra/$rel" 2>/dev/null || true
                rm -rf -- "$destination"
            fi
            if [[ -e $TX_DIR/home-extra/present/$rel && ( ! -e $destination && ! -L $destination ) ]]; then
                install -d -m 0755 "$(dirname -- "$destination")"
                cp -a -- "$source" "$destination"
            fi
        done < "$TX_DIR/home-extra.list"
    fi
    if [[ -e $TX_DIR/config-deploy-started && -f $TX_DIR/home-extra/masks.list ]]; then
        while IFS= read -r rel; do
            [[ -n $rel ]] || continue
            destination="$home/$rel"
            if [[ -L $destination && $(readlink -- "$destination") == /dev/null ]]; then
                rm -f -- "$destination"
            fi
        done < "$TX_DIR/home-extra/masks.list"
    fi
    if [[ -f $TX_DIR/system/sddm-conflicts.list ]]; then
        while IFS=$'\t' read -r source destination; do
            [[ -n $source && -f $destination ]] || continue
            cp -a -- "$source" "$TX_DIR/current-state/sddm-$(basename -- "$source")" 2>/dev/null || true
            cp -a -- "$destination" "$source"
        done < "$TX_DIR/system/sddm-conflicts.list"
    fi
    target_user_systemctl daemon-reload >/dev/null 2>&1 || true
    for name in sddm-theme wallpapers sddm-dropin; do restore_system_path "$name"; done
    for unit in NetworkManager.service bluetooth.service sddm.service gdm.service lightdm.service lxdm.service greetd.service ly.service; do
        restore_unit_state system "$unit"
    done
    for unit in pipewire.socket pipewire-pulse.socket wireplumber.service; do restore_unit_state global "$unit"; done
    if [[ -f $TX_DIR/system/default-target ]]; then
        local default_target
        default_target=$(<"$TX_DIR/system/default-target")
        [[ $default_target == unknown || -z $default_target ]] || systemctl set-default "$default_target" >/dev/null 2>&1 || true
    fi
    [[ ! -f $TX_DIR/system/disabled-display-managers ]] || while IFS= read -r unit; do
        [[ -n $unit ]] && systemctl enable "$unit" >/dev/null 2>&1 || true
    done < "$TX_DIR/system/disabled-display-managers"
    printf '%s\n' rolled-back > "$TX_DIR/status"
}

latest_complete_transaction() {
    local base dir latest=
    base=$(transaction_base)
    [[ -d $base ]] || return 1
    while IFS= read -r dir; do
        [[ -f $dir/status && $(<"$dir/status") == complete ]] && latest=$dir
    done < <(find "$base" -mindepth 1 -maxdepth 1 -type d -print | sort)
    [[ -n $latest ]] || return 1
    printf '%s\n' "$latest"
}

latest_transaction() {
    local base dir latest=
    base=$(transaction_base)
    [[ -d $base ]] || return 1
    while IFS= read -r dir; do
        [[ -f $dir/status ]] || continue
        case $(<"$dir/status") in complete|in-progress) latest=$dir ;; esac
    done < <(find "$base" -mindepth 1 -maxdepth 1 -type d -print | sort)
    [[ -n $latest ]] || return 1
    printf '%s\n' "$latest"
}
