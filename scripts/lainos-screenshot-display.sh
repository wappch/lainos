#!/usr/bin/env bash
set -Eeuo pipefail
output_id=$(hyprctl -j monitors | jq -er '.[] | select(.focused) | .name')
grim -o "$output_id" - | swappy -f -
