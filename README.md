# LainOS

LainOS is an Arch Linux desktop setup built around Hyprland, Waybar, and the Lain Linux Rice visual theme. It provides an installer and configuration package; it is not an Arch ISO or a separate distribution. The project targets standard x86_64 Arch Linux and uses packages from enabled official repositories.

## Screenshots

These are upstream reference screenshots included to show the project’s visual style. They are not runtime captures from the current repaired package.

### LainOS login screen

![LainOS Login Screen](assets/screenshots/login-screen.png)

### LainOS desktop

![LainOS Desktop](assets/screenshots/desktop.png)

## Features

- Hyprland Wayland session with portable monitor and input defaults.
- Waybar, Rofi, Mako, Hyprpaper, Hypridle, and Hyprlock integration.
- Lain-themed SDDM login screen and bundled wallpaper collection.
- Thunar, Kitty, Foot, Fish, clipboard helpers, screenshots, PipeWire audio, NetworkManager, and Bluetooth controls.
- Targeted configuration deployment with timestamped backups and a rollback command.

The upstream configuration and artwork are retained under `vendor/Lain-linux-rice/`. Compatibility generators adjust current Hyprland, Waybar, wallpaper, and SDDM integration while preserving the visual theme. Device-specific settings such as fixed monitor names and Intel backlight controls are not enabled by default.

## Requirements and Arch compatibility

- A standard, bootable x86_64 Arch Linux installation with a regular user account.
- Internet access, `sudo`, and enough disk space for the Arch package set and fonts (allow at least 3 GB).
- A supported graphics stack and display hardware capable of running Hyprland/Wayland. Driver setup depends on the GPU and is not automated.
- Systemd and pacman, as provided by Arch Linux.

The dependency manifest is [`packages/arch-official.txt`](packages/arch-official.txt). The installer checks each package against the machine’s enabled official repositories and stops if a package is unavailable. It refreshes and upgrades the system before installing packages because Arch Linux does not support partial upgrades. No AUR packages are used. SDDM uses its Qt 6 greeter with Qt 5 compatibility enabled for the bundled theme’s imports.

## Installation

Extract the archive, open the project directory, and run the installer as the intended regular user:

```sh
cd LainOS
chmod +x install.sh
./install.sh
```

The installer requests sudo only for system package and service changes. Review the displayed replacement plan and type `APPLY LAINOS` to continue. It backs up and replaces only the named LainOS app directories that already exist: `hypr`, `waybar`, `rofi`, `mako`, `foot`, `kitty`, `fish`, and `clipse`. It also backs up matching desktop autostart entries and user service/timer/target files, and disables inactive competing display managers. Unrelated files such as GTK, browser, and office application settings remain untouched.

The transaction data is stored under `/var/lib/lainos/transactions/<user>/<timestamp>/`, including original snapshots and the install plan. The installer sets SDDM as the display manager and the graphical boot target after verifying the theme and Hyprland session. Log out or reboot to start the graphical session.

The installer checks that `~/.config` itself is not a symlink. Run it from the same regular account whose desktop should be configured. It does not create a privileged desktop session.

## Recovery and rollback

From the extracted project directory, restore the most recent installation snapshot with:

```sh
sudo ./rollback.sh
```

The rollback asks for `ROLLBACK LAINOS`. It restores the targeted config folders, matching autostart/service files, SDDM selectors, LainOS system assets, service enablement, and boot target recorded by that transaction. Current LainOS files are retained in that transaction’s `current-state` directory. To remove LainOS integration and restore the latest transaction, run `sudo ./uninstall.sh` and confirm `REMOVE LAINOS`. Installed packages are left in place.

## Troubleshooting

- **SDDM does not start:** switch to a TTY and inspect `systemctl status sddm` and `journalctl -u sddm -b`. Confirm `/usr/share/wayland-sessions/hyprland.desktop` exists.
- **SDDM theme is missing or blank:** inspect `/etc/sddm.conf.d/zz-lainos.conf`, the theme under `/usr/share/sddm/themes/lainos-kawaiki`, and the Qt 5 QML dependencies in the package manifest.
- **Wallpaper is missing:** check `~/.config/hypr/hyprpaper.conf`, confirm the listed wallpaper exists under `/usr/share/backgrounds/lainos`, and inspect the Hyprland session log.
- **Waybar does not start:** from a Hyprland terminal try `waybar -c ~/.config/waybar/config -s ~/.config/waybar/style.css`; check `journalctl --user -b` for command and module errors.
- **Audio is unavailable:** check `systemctl --user status pipewire.socket pipewire-pulse.socket wireplumber.service` and `wpctl status`.
- **Network or Bluetooth controls are unavailable:** check `systemctl status NetworkManager bluetooth`, then `nmcli` or `bluetoothctl show`.
- **Unexpected old desktop components appear:** review the install plan and transaction’s backed-up matching autostart and user-unit files. Roll back if needed before editing those files.

## Testing and audit

Run `./tests/run.sh` for shell and Python syntax checks, generated Waybar JSON validation, compatibility output checks, QML import/package mapping, asset and symlink checks, vendor checksums, and isolated installation/rollback simulations. `AUDIT-REPORT.md` records the findings and test limits.

Graphical runtime checks require an Arch system with a GPU, display server, and SDDM. The repair environment did not provide a running Arch installation or a Wayland session, so visual login/session behavior is not claimed as runtime tested here.

## Credits and license

The upstream Lain Linux Rice project and its authors retain credit for the included themes, configurations, and artwork. The bundled SDDM theme includes its own author and license files. LainOS integration scripts and compatibility files are licensed under the MIT license in [`LICENSE`](LICENSE).
