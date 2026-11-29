#!/usr/bin/env python3
"""Print the active Hyprland window's layout state for Waybar."""
import json
import subprocess

try:
    result = subprocess.run(
        ["hyprctl", "-j", "activewindow"], check=True, capture_output=True,
        text=True, timeout=2,
    )
    window = json.loads(result.stdout)
except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
    raise SystemExit(0)

states = []
for key, label in (("fullscreen", "fullscreen view"), ("pseudo", "pseudo view"), ("floating", "floating view")):
    if window.get(key):
        states.append(label)
print(" · ".join(states))
