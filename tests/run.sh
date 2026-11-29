#!/usr/bin/env bash
set -Eeuo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$ROOT"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

for script in install.sh uninstall.sh rollback.sh installer/*.sh tests/*.sh scripts/*.sh; do bash -n "$script"; done
while IFS= read -r -d '' script; do bash -n "$script"; done < <(find vendor/Lain-linux-rice -type f -name '*.sh' -print0)
python - <<'PY'
from pathlib import Path
for script in Path(".").rglob("*.py"):
    if ".git" not in script.parts:
        compile(script.read_text(encoding="utf-8"), str(script), "exec")
for config in Path("vendor").rglob("*.json"):
    if ".git" not in config.parts:
        import json
        json.loads(config.read_text(encoding="utf-8"))
for path in Path("vendor").rglob("*"):
    if path.is_file() and ".git" not in path.parts:
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        if "/home/flexander" in text:
            raise SystemExit(f"Author-specific home path remains in vendor file: {path}")
PY
python scripts/build-waybar-compat.py vendor/Lain-linux-rice/dotfiles/waybar/config "$tmp/waybar.json"
python -m json.tool "$tmp/waybar.json" >/dev/null
python scripts/build-hyprland-compat.py vendor/Lain-linux-rice/dotfiles/hypr/hyprland.conf "$tmp/hyprland.conf"
python scripts/build-sddm-compat.py vendor/Lain-linux-rice/sddm-theme/plasma-login-kawaiki "$tmp/sddm"
if grep -Eq '^[[:space:]]*monitor=|intel_backlight|brightnessctl -c backlight|/home/flexander|Garuda|garuda-' "$tmp/hyprland.conf"; then
    echo 'Hardware-specific or author-specific active Hyprland configuration found.' >&2; exit 1
fi
polkit_startup=$'\x7e/.config/hypr/scripts/start-polkit-agent.sh'
for service in 'waybar' 'hyprpaper -c' 'hypridle' 'mako' "$polkit_startup"; do
    [[ $(grep -Fc "exec-once = $service" "$tmp/hyprland.conf") -eq 1 ]] || {
        echo "Expected exactly one Hyprland startup entry for: $service" >&2; exit 1;
    }
done
if grep -Eq '^windowrulev2?[[:space:]]*=' "$tmp/hyprland.conf" || grep -Eq '^(layerrule = ignorezero|blurls =)|sudo yazi|60degr' "$tmp/hyprland.conf"; then
    echo 'Legacy or unsafe Hyprland syntax remains in generated config.' >&2; exit 1
fi
if grep -Eq '^bind.*exec, \.config/' "$tmp/hyprland.conf"; then
    echo 'Relative config path remains in a Hyprland binding.' >&2; exit 1
fi
if grep -Eq '"(backlight|battery|temperature|custom/crypto)"[[:space:]]*:' "$tmp/waybar.json"; then
    echo 'Hardware-specific Waybar module remains enabled.' >&2; exit 1
fi
[[ $(find 'vendor/Lain-linux-rice/wallpapers and backgrounds' -type f | wc -l) -eq 9 ]]
for file in Main.qml Components/LoginForm.qml Components/VirtualKeyboard.qml Backgrounds/background.png Assets/User.svgz theme.conf metadata.desktop COPYING; do
    [[ -s vendor/Lain-linux-rice/sddm-theme/plasma-login-kawaiki/$file ]]
done
grep -q 'width: config.ScreenWidth || Screen.width' "$tmp/sddm/Main.qml"
if grep -Eq '^Screen(Width|Height)=' "$tmp/sddm/theme.conf"; then
    echo 'Fixed display size remains in generated SDDM theme.' >&2; exit 1
fi
python - <<'PY'
import re
from pathlib import Path
manifest = {line.strip() for line in Path("packages/arch-official.txt").read_text().splitlines() if line.strip() and not line.startswith("#")}
theme = Path("vendor/Lain-linux-rice/sddm-theme/plasma-login-kawaiki")
imports = set()
for qml in theme.rglob("*.qml"):
    imports.update(re.findall(r"^import ([A-Za-z][\w.]*)\s", qml.read_text(encoding="utf-8"), re.M))
required = {
    "QtQuick": "qt5-declarative",
    "QtQuick.Layouts": "qt5-declarative",
    "QtQuick.Controls": "qt5-quickcontrols2",
    "QtQuick.VirtualKeyboard": "qt5-virtualkeyboard",
    "QtGraphicalEffects": "qt5-graphicaleffects",
    "SddmComponents": "sddm",
}
for module in imports:
    if module not in required:
        raise SystemExit(f"Unmapped SDDM QML import: {module}")
    if required[module] not in manifest:
        raise SystemExit(f"Missing package for SDDM QML import {module}: {required[module]}")
background = theme / "Backgrounds/background.png"
assert background.is_file()
assert all(package in manifest for package in required.values())
assert "InputMethod=qtvirtualkeyboard" in Path("installer/install-sddm.sh").read_text()
PY
python - <<'PY'
from pathlib import Path
import subprocess, tempfile
with tempfile.TemporaryDirectory() as d:
    root = Path(d)
    config = root / "sddm.conf"
    config.write_text("[General]\nHaltCommand=/usr/bin/systemctl poweroff\n\n[Theme]\nCurrent=breeze\nCursorTheme=Adwaita\n", encoding="utf-8")
    tx = root / "transaction"
    tx.mkdir()
    subprocess.run(["python", "scripts/prepare-sddm-config.py", str(tx), str(config)], check=True)
    updated = config.read_text(encoding="utf-8")
    assert "# LainOS backed up previous SDDM theme selector:" in updated
    assert "HaltCommand=/usr/bin/systemctl poweroff" in updated and "CursorTheme=Adwaita" in updated
    original, backup = (tx / "system/sddm-conflicts.list").read_text().strip().split("\t")
    assert Path(original).read_text(encoding="utf-8") == updated
    assert Path(backup).read_text(encoding="utf-8").endswith("Current=breeze\nCursorTheme=Adwaita\n")
PY
find . -type l -print0 | while IFS= read -r -d '' link; do
    [[ -e $link ]] || { echo "Broken symlink: $link" >&2; exit 1; }
done

# Exercise targeted replacement, repeated installs, and rollback in a disposable home.
export LAINOS_ROOT=$ROOT
LAINOS_TARGET_USER=$(id -un)
export LAINOS_TARGET_USER
source installer/common.sh
source installer/install-dotfiles.sh
source installer/transactions.sh
test_home="$tmp/home"
mkdir -p "$test_home/.config/hypr" "$test_home/.config/waybar" "$test_home/.config/gtk-3.0" "$test_home/.config/autostart" "$test_home/.config/systemd/user/default.target.wants" "$test_home/Documents"
printf old-hypr > "$test_home/.config/hypr/hyprland.conf"
printf old-bar > "$test_home/.config/waybar/config"
printf gtk-keep > "$test_home/.config/gtk-3.0/settings.ini"
printf '[Desktop Entry]\nExec=waybar\n' > "$test_home/.config/autostart/old-bar.desktop"
ln -s /usr/lib/systemd/user/hyprpaper.service "$test_home/.config/systemd/user/default.target.wants/hyprpaper.service"
printf keep > "$test_home/Documents/keep-file"
PREPARED_HOME=$test_home
PREPARED_CONFIG="$tmp/new-config"
mkdir -p "$PREPARED_CONFIG"/{hypr,waybar,rofi,mako,foot,kitty,fish,clipse}
printf new-hypr > "$PREPARED_CONFIG/hypr/hyprland.conf"
printf new-bar > "$PREPARED_CONFIG/waybar/config"
for dir in rofi mako foot kitty fish clipse; do printf '%s' "$dir" > "$PREPARED_CONFIG/$dir/config"; done
target_home() { printf '%s\n' "$PREPARED_HOME"; }
systemctl() { [[ $1 == --global && $2 == is-enabled ]] && { printf disabled; return 0; }; return 0; }
rsync() { cp -a "$3"/. "$4"/; }
chown() { :; }
export PREPARED_HOME PREPARED_CONFIG
TX_DIR="$tmp/tx1"; mkdir -p "$TX_DIR"/{home-config/present,home-extra/present,current-state,system}; printf '%s\n' "$test_home" > "$TX_DIR/home"; printf in-progress > "$TX_DIR/status"; export TX_DIR
discover_user_conflicts
[[ ${#USER_CONFIG_CONFLICTS[@]} -eq 2 && ${#AUTOSTART_CONFLICTS[@]} -eq 1 && ${#USER_UNIT_CONFLICTS[@]} -eq 1 ]]
replace_target_config >/dev/null
[[ -s $test_home/.config/hypr/hyprland.conf && $(<"$test_home/.config/hypr/hyprland.conf") == new-hypr ]]
[[ -s $test_home/.config/gtk-3.0/settings.ini && $(<"$test_home/.config/gtk-3.0/settings.ini") == gtk-keep ]]
[[ -s $test_home/Documents/keep-file ]]
[[ ! -e $test_home/.config/autostart/old-bar.desktop && ! -e $test_home/.config/systemd/user/default.target.wants/hyprpaper.service ]]
# A second deployment backs up the first LainOS state; rolling it back must
# restore that state before the original transaction is rolled back.
TX_DIR="$tmp/tx2"; mkdir -p "$TX_DIR"/{home-config/present,home-extra/present,current-state,system}; printf '%s\n' "$test_home" > "$TX_DIR/home"; printf in-progress > "$TX_DIR/status"; export TX_DIR
discover_user_conflicts
[[ ${#USER_CONFIG_CONFLICTS[@]} -eq 8 && ${#AUTOSTART_CONFLICTS[@]} -eq 0 && ${#USER_UNIT_CONFLICTS[@]} -eq 0 ]]
PREPARED_CONFIG="$tmp/new-config-2"
mkdir -p "$PREPARED_CONFIG"/{hypr,waybar,rofi,mako,foot,kitty,fish,clipse}
printf second-hypr > "$PREPARED_CONFIG/hypr/hyprland.conf"
printf second-bar > "$PREPARED_CONFIG/waybar/config"
for dir in rofi mako foot kitty fish clipse; do printf '%s-2' "$dir" > "$PREPARED_CONFIG/$dir/config"; done
export PREPARED_CONFIG
replace_target_config >/dev/null
[[ $(<"$test_home/.config/hypr/hyprland.conf") == second-hypr ]]
rollback_transaction
[[ $(<"$test_home/.config/hypr/hyprland.conf") == new-hypr ]]
[[ $(<"$test_home/.config/waybar/config") == new-bar ]]

TX_DIR="$tmp/tx1"; export TX_DIR
rollback_transaction
[[ $(<"$test_home/.config/hypr/hyprland.conf") == old-hypr ]]
[[ $(<"$test_home/.config/waybar/config") == old-bar ]]
[[ -s $test_home/.config/autostart/old-bar.desktop && -L $test_home/.config/systemd/user/default.target.wants/hyprpaper.service ]]
[[ $(<"$test_home/.config/gtk-3.0/settings.ini") == gtk-keep ]]

(cd vendor/Lain-linux-rice && sha256sum --check --quiet "$ROOT/checksums/vendor-sanitized.sha256")
echo 'PASS: Bash/Python syntax, generated config validation, bundled asset checks, sanitized vendor checksum, and config backup isolation.'
