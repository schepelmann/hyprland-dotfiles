#!/bin/bash
# Rofi script-mode for a single theme family: lists its Dark+Light wallpapers
# flattened into one list. Invoked by rofi as:
#   wallpaper-mode.sh <ThemeName>                       -- list entries
#   wallpaper-mode.sh <ThemeName> <selected-rel-path>    -- apply selection

set -euo pipefail

WALLPAPER_ROOT="$HOME/Pictures/Wallpaper"
SWITCHER_DIR="$HOME/.config/theme-switcher"

theme="$1"
selection="${2:-}"

if [[ -n "$selection" ]]; then
    # Anything on stdout is parsed by rofi as a list entry, and rofi only quits
    # when the script returns *no* entries. Send apply-theme.sh's chatter to
    # stderr so the picker closes instead of showing the log line as a row.
    "$SWITCHER_DIR/apply-theme.sh" "$WALLPAPER_ROOT/$theme/$selection" >&2
    exit 0
fi

printf '\0prompt\x1f%s\n' "$theme"

find "$WALLPAPER_ROOT/$theme" -mindepth 2 -maxdepth 2 -type f \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) | sort |
while IFS= read -r f; do
    rel="${f#"$WALLPAPER_ROOT/$theme"/}"
    printf '%s\0icon\x1f%s\n' "$rel" "$f"
done
