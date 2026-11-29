#!/usr/bin/env bash
sleep 5
opening_video="$HOME/Videos/opening.mp4"
if [[ -f $opening_video ]] && command -v mpv >/dev/null 2>&1; then
    mpv --no-input-default-bindings --cursor-autohide=always --osc=no --fullscreen --on-all-workspaces "$opening_video"
fi
