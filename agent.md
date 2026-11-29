# LainOS Project Guide

## What this project is

LainOS is an installation and configuration project for a customized Arch Linux desktop. It combines Hyprland on Wayland with the Lain visual theme, Waybar, Rofi, Mako, Hyprpaper, SDDM, and related desktop tools. It is not an ISO or a separate Linux distribution.

The intended target is a standard x86_64 Arch Linux installation using pacman and systemd. The installer checks package availability on the target machine. GPU drivers and hardware-specific setup remain the user's responsibility, so support for every Arch system is not guaranteed.

## Project layout

- `install.sh` is the main entry point. It checks prerequisites, shows the changes planned, installs packages, stages configuration, creates a transaction snapshot, installs assets, configures services, and verifies key files.
- `installer/` contains the staged install steps, package/service setup, config deployment, preflight checks, and transaction backup/rollback logic.
- `rollback.sh` and `uninstall.sh` restore the most recent recorded transaction. Installed packages are intentionally left installed.
- `configs/compat/` contains LainOS compatibility defaults for Hyprland, Hyprpaper, Hypridle, Hyprlock, Rofi, Foot, and Fish.
- `scripts/` contains config generators and desktop helpers, including screenshot, power, Bluetooth, and Polkit startup scripts.
- `packages/arch-official.txt` is the package manifest. The installer verifies package availability through the enabled official repositories on the target Arch system.
- `vendor/Lain-linux-rice/` contains upstream configuration, theme, and wallpaper resources used by LainOS. Keep its attribution and included license files intact.
- `assets/screenshots/` contains reference screenshots displayed in the README; they are not runtime screenshots from the repaired package.
- `tests/run.sh` performs static checks and isolated config deploy/repeated-install/rollback simulations.
- `README.md` is the user installation guide. `AUDIT-REPORT.md` records findings, verification, and limitations.

## Configuration replacement and recovery

The installer replaces only the managed directories `hypr`, `waybar`, `rofi`, `mako`, `foot`, `kitty`, `fish`, and `clipse` beneath the target user's `~/.config`. It also backs up matching desktop autostart entries and user systemd units that conflict with the LainOS startup. Unrelated application settings are left alone.

Backups are stored in timestamped transactions under `/var/lib/lainos/transactions/<user>/`. Rollback restores the snapshot for the selected transaction. Review the installer plan before confirming, and use the rollback command if the desktop does not behave as expected.

## Development and validation

When changing generated configs, update the relevant source/template and generator together. Keep user paths and hardware assumptions portable. Do not add broad permissions or run the desktop as root. Keep installer changes idempotent and record any system changes in the transaction so rollback can restore them.

Run these checks from the project directory:

```sh
bash tests/run.sh
shellcheck install.sh uninstall.sh rollback.sh installer/*.sh scripts/*.sh tests/*.sh
```

These checks do not replace a real Arch login test. A booted Arch system is required to validate SDDM authentication, QML rendering, Hyprland, Waybar, wallpaper display, and hardware integration.
