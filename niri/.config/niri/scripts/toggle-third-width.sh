#!/usr/bin/env bash
# Toggle the focused column between 1/3 and 2/3 of the output width.
#
# Bound to Mod+G, next to Mod+F's 50%/100%. A column at about 1/3 goes to 2/3;
# any other width (1/2, 2/3, full) goes to 1/3.

set -euo pipefail

focused=$(niri msg -j focused-window)
[ "$focused" != "null" ] || exit 0
# Column widths only apply to tiled windows.
[ "$(jq -r '.is_floating' <<<"$focused")" = "false" ] || exit 0

tile_width=$(jq -r '.layout.tile_size[0]' <<<"$focused")
output_width=$(niri msg -j focused-output | jq -r '.logical.width')

if awk -v t="$tile_width" -v o="$output_width" 'BEGIN { exit !(t / o < 0.42) }'; then
  niri msg action set-column-width "66.667%"
else
  niri msg action set-column-width "33.333%"
fi
