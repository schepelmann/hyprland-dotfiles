#!/bin/bash
# Rofi wallpaper switcher: one "mode" per theme family (~/Pictures/Wallpaper/<Theme>/).
# Left/Right switches between theme families (rofi's mode-switcher).
# Up/Down rotates through that family's Dark+Light wallpapers (rofi's default
# cycle:true wraps at the ends). Enter applies the wallpaper + matching theme
# bundle and closes the picker.

set -euo pipefail

WALLPAPER_ROOT="$HOME/Pictures/Wallpaper"
SWITCHER_DIR="$HOME/.config/theme-switcher"
MODE_SCRIPT="$SWITCHER_DIR/wallpaper-mode.sh"

# Only list theme families that actually contain wallpapers, so empty
# placeholder folders don't show up as blank modes.
mapfile -t themes < <(
    find "$WALLPAPER_ROOT" -mindepth 3 -maxdepth 3 -type f \
        \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) \
        -printf '%P\n' | cut -d/ -f1 | sort -u
)

if [[ ${#themes[@]} -eq 0 ]]; then
    notify-send "No wallpaper themes found" "Add folders under $WALLPAPER_ROOT/<Theme>/{Dark,Light}/" 2>/dev/null || true
    exit 0
fi

modi=""
for t in "${themes[@]}"; do
    modi+="${modi:+,}$t:$MODE_SCRIPT $t"
done

# Left/Right are rofi's defaults for moving the text cursor; free them first,
# otherwise the mode-switcher bindings below silently lose the conflict.
# Control+b / Control+f still move the cursor in the filter box.
rofi -modi "$modi" -show "${themes[0]}" -show-icons \
    -kb-move-char-back "Control+b" -kb-move-char-forward "Control+f" \
    -kb-mode-next "Right" -kb-mode-previous "Left" \
    -theme "$HOME/.config/rofi/wallpaper.rasi"
