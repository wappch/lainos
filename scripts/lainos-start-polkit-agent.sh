#!/usr/bin/env bash
set -Eeuo pipefail
systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP
systemctl --user start hyprpolkitagent.service
