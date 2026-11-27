#!/usr/bin/env bash
#
# Creates a simple gradient wallpaper for every theme/variant folder that has no
# wallpaper yet, in that theme's own colors, so the theme picker (SUPER+T) works
# right after installing. Replace them with your own wallpapers any time:
#     ~/Pictures/Wallpaper/<Theme>/<Dark|Light>/<image>
#
# Colors come from each bundle's waybar.css. Needs `vips` (libvips, with SVG support).

set -euo pipefail

BUNDLE_ROOT=~/.config/theme-switcher/themes
WALLPAPER_ROOT=~/Pictures/Wallpaper

# color <waybar.css> <name>  ->  #rrggbb
color() { sed -n "s/^@define-color[[:space:]]\+$2[[:space:]]\+\(#[0-9a-fA-F]\{6\}\).*/\1/p" "$1" | head -n1; }

has_image() {
    [[ -n $(find "$1" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -print -quit 2>/dev/null) ]]
}

made=0
for bundle in "$BUNDLE_ROOT"/*/*/; do
    bundle=${bundle%/}
    variant=$(basename "$bundle")
    theme=$(basename "$(dirname "$bundle")")
    css=$bundle/waybar.css
    target=$WALLPAPER_ROOT/$theme/$variant

    mkdir -p "$target"
    has_image "$target" && continue
    [[ -f $css ]] || continue

    base=$(color "$css" base)
    deep=$(color "$css" crust); deep=${deep:-$base}
    a1=$(color "$css" blue)
    a2=$(color "$css" mauve)
    a3=$(color "$css" teal)
    [[ -n $base && -n $a1 && -n $a2 && -n $a3 ]] || { echo "skipping $theme/$variant: colors missing" >&2; continue; }

    # Light themes get softer glows so the background stays light.
    glow=0.55; [[ $variant == Light ]] && glow=0.35

    svg=$(mktemp --suffix=.svg)
    cat >"$svg" <<EOF
<svg xmlns="http://www.w3.org/2000/svg" width="3840" height="2160" viewBox="0 0 3840 2160">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="$base"/>
      <stop offset="1" stop-color="$deep"/>
    </linearGradient>
    <radialGradient id="g1"><stop offset="0" stop-color="$a1" stop-opacity="$glow"/><stop offset="1" stop-color="$a1" stop-opacity="0"/></radialGradient>
    <radialGradient id="g2"><stop offset="0" stop-color="$a2" stop-opacity="$glow"/><stop offset="1" stop-color="$a2" stop-opacity="0"/></radialGradient>
    <radialGradient id="g3"><stop offset="0" stop-color="$a3" stop-opacity="$glow"/><stop offset="1" stop-color="$a3" stop-opacity="0"/></radialGradient>
  </defs>
  <rect width="3840" height="2160" fill="url(#bg)"/>
  <ellipse cx="900"  cy="1700" rx="1700" ry="1200" fill="url(#g1)"/>
  <ellipse cx="3100" cy="500"  rx="1600" ry="1100" fill="url(#g2)"/>
  <ellipse cx="2300" cy="1900" rx="1100" ry="800"  fill="url(#g3)"/>
</svg>
EOF
    out="$target/${theme,,}-${variant,,}-gradient.png"
    if vips copy "$svg" "$out" 2>/dev/null; then
        echo "  created $out"
        made=$((made + 1))
    else
        echo "  couldn't render $out (is libvips installed with SVG support?)" >&2
    fi
    rm -f "$svg"
done

echo "$made placeholder wallpaper(s) created."
