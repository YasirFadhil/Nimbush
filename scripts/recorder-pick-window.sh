#!/usr/bin/env bash
# Click a visible window; prints "WxH+X+Y" (gpu-screen-recorder region format).
# Needs: hyprctl, jq, slurp. Exit code != 0 if cancelled.
set -euo pipefail

ws=$(hyprctl monitors -j | jq -c '[.[].activeWorkspace.id]')

hyprctl clients -j \
  | jq -r --argjson ws "$ws" '
      .[]
      | select(.mapped and (.hidden | not) and (.workspace.id as $w | $ws | index($w) != null))
      | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' \
  | slurp -r -f '%wx%h+%x+%y' -b '#00000066' -c '#ffffffdd' -w 2
