# LainOS Audit Report

Audit date: 2026-11-28

## Summary

The project now deploys a portable Hyprland desktop to standard x86_64 Arch Linux using targeted configuration replacement and recoverable transactions. Static, generated-config, package-manifest, and isolated-home checks pass. This work environment is Android/Termux rather than Arch Linux, so live Arch installation and GUI behavior could not be exercised.

## Issues found and fixes

- **Configuration replacement was destructive and overbroad.** The previous installer moved or removed the entire `~/.config` tree. The revised flow inventories and replaces only `hypr`, `waybar`, `rofi`, `mako`, `foot`, `kitty`, `fish`, and `clipse`, plus matching desktop autostart entries and user service/timer/target files. Other app settings are retained. Replacements are backed up to timestamped root-owned transactions under `/var/lib/lainos/transactions/<user>/`.
- **No recovery path existed.** `rollback.sh` and `uninstall.sh` restore the newest transaction’s user config, identified conflicting startup files, SDDM selector edits, LainOS assets, previous service enablement, and boot target. Repeated installs each create their own transaction. Rollback preserves the replaced current state inside the transaction.
- **Old desktop startup could compete with LainOS.** The installer identifies named Waybar, wallpaper, idle, notification, and Polkit autostarts and user units. It backs them up and stops detected user services. Globally enabled competing bar/wallpaper units are masked only for the target user. Inactive competing display managers are disabled with their prior state recorded; active alternatives stop installation with instructions to stop them first.
- **SDDM theme selection could be overridden by older configuration.** Conflicting `Current=` selectors are backed up and commented while preserving the rest of each SDDM config; a final `zz-lainos.conf` selects the bundled theme and Qt virtual keyboard. The theme compatibility build removes the fixed 1920×1080 assumption and corrects its screen-width fallback. Theme and Hyprland session paths are verified before enabling SDDM.
- **Hyprpaper configuration used the obsolete preload/assignment format.** The generated config now uses the current `wallpaper { monitor, path, fit_mode }` block format with bundled image paths. The daemon is launched once from Hyprland.
- **Hyprland configuration contained legacy rules, machine-specific hardware settings, and fragile startup paths.** The compatibility generator converts legacy window rules to current matcher syntax, omits machine-bound monitor/backlight rules, fixes script paths and unsupported commands, and emits one `exec-once` entry for each required desktop component.
- **Waybar config had unsupported mode values and hardware-specific modules.** Its JSON generator normalizes the mode and omits device-bound backlight, battery, temperature, and crypto modules while retaining the visual bar and general-purpose modules. Custom actions use installed or bundled commands and are included in isolated validation.
- **Polkit and dependency integration were inconsistent.** The Arch `hyprpolkitagent` package is used and launched through a user service with Wayland environment import. The package list includes the required applications, fonts, icons, and Qt 5 QML imports for the theme. The installer checks package names against enabled official repositories before installation.
- **Shared-storage mode bits and home paths were unreliable.** Installation normalizes staged config modes and assigns the deployed files to the target regular user. Scripts use the selected user’s home rather than an author-specific path. No root desktop, broad `777` permissions, unrestricted sudoers entry, or password logging was introduced.
- **Project documentation and screenshots were missing or inaccurate.** README now displays local login and desktop screenshots and documents clean Arch setup, targeted replacements, rollback, and limitations. The included screenshots are upstream reference images, not captures from runtime testing of this repaired package; identifying host/user strings have been obscured.

## Changed files

- Documentation and assets: `README.md`, `agent.md`, `AUDIT-REPORT.md`, `assets/screenshots/login-screen.png`, `assets/screenshots/desktop.png`.
- Installer and transaction logic: `install.sh`, `uninstall.sh`, `rollback.sh`, `installer/transactions.sh`, `installer/install-dotfiles.sh`, `installer/install-sddm.sh`, `installer/install-wallpapers.sh`, `installer/verify.sh`.
- Compatibility and runtime helpers: `configs/compat/hyprpaper.conf`, `configs/compat/fish-config.fish`, `scripts/build-hyprland-compat.py`, `scripts/prepare-sddm-config.py`, `scripts/lainos-start-polkit-agent.sh`.
- Dependency and validation updates: `packages/arch-official.txt`, `tests/run.sh`.
- Upstream configs and artwork remain bundled; author-local paths previously found in the vendor tree are sanitized and validated by the recorded checksum manifests.

## Tests performed

- `bash tests/run.sh` — passed: project and vendor Bash syntax, Python compilation, vendor JSON parse, generated Waybar JSON, Hyprland compatibility checks and startup uniqueness, SDDM QML import/package mapping, wallpaper/theme assets, symlink integrity, sanitized vendor checksum, SDDM selector backup behavior, and disposable-home configuration transaction scenarios.
- The disposable-home test applies two successive config replacements, rolls back the second, then rolls back the first; it checks that prior configs and matching autostarts return while unrelated GTK preferences and Documents content remain intact.
- `shellcheck install.sh uninstall.sh rollback.sh installer/*.sh scripts/*.sh tests/*.sh` — passed after correcting reported shell-pattern issues.
- Extracted `lainos-final.zip` into a disposable directory and reran `tests/run.sh` and ShellCheck from the extracted project — passed.
- Generated Hyprland, Waybar, and SDDM compatibility outputs were inspected and structurally validated. Shell and Python scripts were syntax checked.
- Final ZIP integrity (`unzip -t`), expected entries, exclusion rules, and executable mode metadata are checked during packaging.

## Not run and known limitations

- The environment is Android/Termux on shared storage, with no Arch Linux host, pacman, running systemd, SDDM, Hyprland, Waybar, QML compiler, Wayland compositor, or GPU display session. The installer was not run against the host. Login authentication, graphical rendering, wallpaper display, Waybar runtime behavior, and audio/network/Bluetooth integration remain unverified at runtime.
- No disposable Arch VM/container was available. Package existence is checked by the installer at runtime using `pacman -Si`; selected package names were cross-checked against Arch package listings, but the full dependency transaction was not run here. Hardware driver setup is intentionally left to the Arch user.
- CSS parsing and QML compilation could not be run because the validators are unavailable. QML import declarations and matching dependencies were checked statically.
- The test verifies config deployment and repeat/rollback behavior in a disposable home using service-command stubs; it does not simulate all privileged file writes, actual systemd behavior, or an SDDM login.
- Installation performs a full `pacman -Syu`, changes the boot target, and enables SDDM, NetworkManager, Bluetooth, and global PipeWire sockets. Each prior setting is recorded for rollback. Do not treat the archive as runtime-certified for every GPU or monitor configuration.

## Security and packaging

- User desktop components run as the regular target user. Only package installation, system configuration, assets, and service changes require sudo.
- Replacement is limited to named LainOS config directories and detected related startup files. Backups are timestamped, access-restricted transaction records; unrelated home configuration is not recursively removed.
- ZIP packaging excludes `.git`, caches, temporary test files, and the ZIP itself. Script executable modes are explicitly recorded in the archive and ZIP integrity is verified.
