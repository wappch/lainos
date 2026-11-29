#!/usr/bin/env bash
prepare_config_tree() {
    local home
    home=$(target_home)
    PREPARED_CONFIG=$(mktemp -d /var/tmp/lainos-config.XXXXXXXX)
    export PREPARED_CONFIG
    install -d "$PREPARED_CONFIG"/{hypr,mako,rofi,waybar,foot,kitty,fish,clipse}
    rsync -a "$VENDOR/dotfiles/hypr/" "$PREPARED_CONFIG/hypr/"
    rsync -a "$VENDOR/dotfiles/mako/" "$PREPARED_CONFIG/mako/"
    rsync -a "$VENDOR/dotfiles/rofi/" "$PREPARED_CONFIG/rofi/"
    rsync -a "$VENDOR/dotfiles/waybar/" "$PREPARED_CONFIG/waybar/"
    rsync -a "$VENDOR/dotfiles/clipse/" "$PREPARED_CONFIG/clipse/"
    rsync -a "$VENDOR/terminal-colors/foot/" "$PREPARED_CONFIG/foot/"
    rsync -a "$VENDOR/terminal-colors/kitty/" "$PREPARED_CONFIG/kitty/"
    rsync -a "$VENDOR/terminal-colors/fish/" "$PREPARED_CONFIG/fish/"
    # The source checkout may be on a filesystem that does not preserve Unix
    # modes. Normalize the staged tree so scripts and config remain usable.
    find "$PREPARED_CONFIG" -type d -exec chmod 0755 {} +
    find "$PREPARED_CONFIG" -type f -exec chmod 0644 {} +
    find "$PREPARED_CONFIG" -type f \( -name '*.sh' -o -name 'OCV' \) -exec chmod 0755 {} +
    chmod 0755 "$PREPARED_CONFIG/waybar/scripts/view-mode-widget/main.py"
    install -m 0755 "$ROOT/scripts/lainos-view-mode.py" "$PREPARED_CONFIG/waybar/scripts/view-mode-widget/main.py"
    install -m 0755 "$ROOT/scripts/lainos-screenshot-display.sh" "$PREPARED_CONFIG/hypr/scripts/screenshot_display.sh"
    install -m 0755 "$ROOT/scripts/lainos-screenshot-window.sh" "$PREPARED_CONFIG/hypr/scripts/screenshot_window.sh"
    install -m 0755 "$ROOT/scripts/lainos-start-polkit-agent.sh" "$PREPARED_CONFIG/hypr/scripts/start-polkit-agent.sh"
    python "$ROOT/scripts/build-hyprland-compat.py" "$VENDOR/dotfiles/hypr/hyprland.conf" "$PREPARED_CONFIG/hypr/hyprland.conf"
    python "$ROOT/scripts/build-waybar-compat.py" "$VENDOR/dotfiles/waybar/config" "$PREPARED_CONFIG/waybar/config"
    sed -i 's/FiraCode Nerd Font/JetBrainsMono Nerd Font/g; s/, "cryptofont"//g; s/, cryptofont//g' "$PREPARED_CONFIG/waybar/style.css"
    install -m 0644 "$ROOT/configs/compat/hyprpaper.conf" "$PREPARED_CONFIG/hypr/hyprpaper.conf"
    install -m 0644 "$ROOT/configs/compat/hypridle.conf" "$PREPARED_CONFIG/hypr/hypridle.conf"
    install -m 0644 "$ROOT/configs/compat/hyprlock.conf" "$PREPARED_CONFIG/hypr/hyprlock.conf"
    install -m 0644 "$ROOT/configs/compat/rofi-config.rasi" "$PREPARED_CONFIG/rofi/config.rasi"
    install -m 0644 "$ROOT/configs/compat/foot.ini" "$PREPARED_CONFIG/foot/foot.ini"
    install -m 0644 "$ROOT/configs/compat/fish-config.fish" "$PREPARED_CONFIG/fish/config.fish"
    sed -i 's/^font_family[[:space:]].*/font_family JetBrainsMono Nerd Font/' "$PREPARED_CONFIG/kitty/kitty.conf"
    cat > "$PREPARED_CONFIG/waybar/scripts/bluetooth-widget/panel.sh" <<'EOF'
#!/usr/bin/env bash
exec blueman-manager
EOF
    chmod 0755 "$PREPARED_CONFIG/waybar/scripts/bluetooth-widget/panel.sh"
    install -m 0755 "$ROOT/scripts/lainos-power-menu.sh" "$PREPARED_CONFIG/waybar/scripts/shutdown/main.sh"
    install -m 0755 "$ROOT/scripts/toggle-bluetooth.sh" "$PREPARED_CONFIG/waybar/scripts/bluetooth-widget/mode.sh"
    cat > "$PREPARED_CONFIG/waybar/scripts/volume-widget/main.sh" <<'EOF'
#!/usr/bin/env bash
if pgrep -x pavucontrol >/dev/null; then
    pkill -x pavucontrol
else
    pavucontrol
fi
EOF
    chmod 0755 "$PREPARED_CONFIG/waybar/scripts/volume-widget/main.sh"
    [[ -s $PREPARED_CONFIG/hypr/hyprland.conf && -s $PREPARED_CONFIG/waybar/config && -s $PREPARED_CONFIG/rofi/menu.rasi ]] || fail 'Prepared desktop configuration is incomplete.'
    PREPARED_HOME=$home
    export PREPARED_HOME
    info 'Complete upstream config trees copied to a staging directory; compatibility files applied.'
}

replace_target_config() {
    local home name destination
    home=$(target_home)
    [[ $home == "$PREPARED_HOME" ]] || fail 'Target home changed after config staging.'
    [[ -d $PREPARED_CONFIG && ! -L $home/.config && -n ${TX_DIR:-} ]] || fail 'Staged config or transaction is missing, or ~/.config is a symlink.'
    backup_user_conflicts
    : > "$TX_DIR/config-deploy-started"
    install -d -m 0755 "$home/.config"
    for name in "${LAINOS_CONFIG_DIRS[@]}"; do
        destination="$home/.config/$name"
        install -d -m 0755 "$destination"
        rsync -a --delete "$PREPARED_CONFIG/$name/" "$destination/"
        find "$destination" -type d -exec chmod 0755 {} +
        find "$destination" -type f -exec chmod 0644 {} +
        find "$destination" -type f \( -name '*.sh' -o -name 'OCV' -o -name '*.py' \) -exec chmod 0755 {} +
        chown -R "$TARGET_USER:$(id -gn "$TARGET_USER")" "$destination"
    done
    activate_user_configuration
    rm -rf -- "$PREPARED_CONFIG"
    unset PREPARED_CONFIG
    info "Managed LainOS configs installed. Unrelated ~/.config entries are untouched; rollback snapshot: $TX_DIR"
}
