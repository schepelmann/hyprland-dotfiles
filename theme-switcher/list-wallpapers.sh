#!/bin/bash
# Lists wallpapers for the quickshell picker (quickshell/wallpaper/WallpaperPicker.qml)
# as TSV: <Theme> <Variant> <wallpaper path> <thumbnail path>
#
# Thumbnails are cached in ~/.cache/theme-switcher/thumbs and regenerated when
# the source file is newer; full-size 4K PNGs are too slow to decode on every open.

set -euo pipefail

WALLPAPER_ROOT="$HOME/Pictures/Wallpaper"
THUMB_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/theme-switcher/thumbs"
mkdir -p "$THUMB_DIR"

find "$WALLPAPER_ROOT" -mindepth 3 -maxdepth 3 -type f \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | sort |
while IFS= read -r f; do
    rel="${f#"$WALLPAPER_ROOT"/}"
    theme="${rel%%/*}"
    rest="${rel#*/}"
    variant="${rest%%/*}"

    thumb="$THUMB_DIR/$(printf '%s' "$f" | md5sum | cut -c1-32).jpg"
    if [[ ! -s "$thumb" || "$f" -nt "$thumb" ]]; then
        vipsthumbnail "$f" --size 768x432 --smartcrop centre -o "$thumb[Q=85]" 2>/dev/null || thumb="$f"
    fi

    printf '%s\t%s\t%s\t%s\n' "$theme" "$variant" "$f" "$thumb"
done
