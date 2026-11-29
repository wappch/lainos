#!/usr/bin/env bash
set -Eeuo pipefail
geometry=$(hyprctl -j activewindow | jq -er '"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')
grim -g "$geometry" - | swappy -f -
