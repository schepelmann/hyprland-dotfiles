#!/usr/bin/env python3
"""Builds ~/.themes/Catppuccin-Frappe-Dark from the Mocha-based Catppuccin-Dark.

No Frappe GTK theme is available from the same source, so this recolors a copy
and leaves the original alone. Replaces nothing: exits if the target exists.

Color replacement is one simultaneous pass, so mapped values aren't re-mapped.
The original's lightness order is kept: window bg < views < surfaces. Frappe's
blue is too light to carry the original's light text, so text on it turns dark.
"""
import re
import shutil
import sys
from pathlib import Path

SRC = Path.home() / ".themes/Catppuccin-Dark"
DST = Path.home() / ".themes/Catppuccin-Frappe-Dark"

COLORS = {
    "1e1e2e": "303446",  # window bg -> base
    "292c3c": "414559",  # views/entries, lighter than bg -> surface0
    "313244": "51576d",
    "2b2b3a": "414559",
    "434553": "626880",
    "484856": "626880",
    "181825": "292c3c",  # mantle
    "11111b": "232634",  # crust
    "eff1f5": "c6d0f5",  # text
    "e6e9ef": "b5bfe2",
    "27a1b9": "8caaee",  # accent -> blue
    "f38ba8": "e78284",  # red
    "f9e2af": "e5c890",  # yellow
    "a6e3a1": "a6d189",  # green
    "89b4fa": "8caaee",  # blue
    "fab387": "ef9f76",  # peach
    "cba6f7": "ca9ee6",  # mauve
}
CRUST = "232634"
ACCENT = "8caaee"
# Shades of the old accent that aren't in COLORS' source palette.
STRAY_ACCENTS = {"45adc2": ACCENT, "37a7be": "85c1dc"}


def decimal(hex_color):
    return ", ".join(str(int(hex_color[i:i + 2], 16)) for i in (0, 2, 4))


DECIMAL = {decimal(k): decimal(v) for k, v in COLORS.items()}
HEX_RE = re.compile(r"#(" + "|".join(COLORS) + r")\b", re.I)
DECIMAL_RE = re.compile(r"rgba\((" + "|".join(map(re.escape, DECIMAL)) + r")")
BLOCK_RE = re.compile(r"\{[^{}]*\}")
ON_ACCENT_RE = re.compile(r"background(?:-color)?:\s*#" + ACCENT + r"\b")
# 'color:' as its own property, not background-color, border-color etc.
TEXT_RE = re.compile(
    r"(?<![-\w])color:\s*(?:#c6d0f5|rgba\(" + re.escape(decimal("c6d0f5")) + r",\s*([0-9.]+)\))"
)
LIGHT_TEXT_RE = re.compile(r"(?<![-\w])color:\s*#c6d0f5\b")
SELECTED_FG_RE = re.compile(
    r"(@define-color (?:theme_unfocused_)?(?:theme_)?selected_fg_color) #c6d0f5;"
)


def recolor(text):
    text = HEX_RE.sub(lambda m: "#" + COLORS[m.group(1).lower()], text)
    return DECIMAL_RE.sub(lambda m: "rgba(" + DECIMAL[m.group(1)], text)


def dark_text_on_accent(css):
    def fix_text(match):
        if match.group(1):
            return f"color: rgba({decimal(CRUST)}, {match.group(1)})"
        return f"color: #{CRUST}"

    def fix_block(match):
        block = match.group(0)
        return TEXT_RE.sub(fix_text, block) if ON_ACCENT_RE.search(block) else block

    css = BLOCK_RE.sub(fix_block, css)
    return SELECTED_FG_RE.sub(lambda m: f"{m.group(1)} #{CRUST};", css)


def refine_gtk_css(css):
    """The original's dark text is its base color, too pale once base is Frappe's."""
    base = re.escape(decimal("303446"))
    css = re.sub(r"(?<![-\w])color:\s*rgba\(" + base + r", 0\.87\)", f"color: #{CRUST}", css)
    css = re.sub(
        r"(?<![-\w])color:\s*rgba\(" + base + r", ([0-9.]+)\)",
        lambda m: f"color: rgba({decimal(CRUST)}, {m.group(1)})",
        css,
    )
    css = re.sub(r"(?<![-\w])color:\s*#303446\b", f"color: #{CRUST}", css)
    for old, new in STRAY_ACCENTS.items():
        css = re.sub(rf"#{old}\b", f"#{new}", css)
    return BLOCK_RE.sub(
        lambda m: LIGHT_TEXT_RE.sub(f"color: #{CRUST}", m.group(0))
        if ON_ACCENT_RE.search(m.group(0))
        else m.group(0),
        css,
    )


def main():
    if DST.exists():
        print(f"{DST} already exists, nothing to do")
        return
    if not SRC.is_dir():
        sys.exit(f"{SRC} not found: install the Catppuccin GTK theme first")

    shutil.copytree(SRC, DST, symlinks=True)
    for path in DST.rglob("*"):
        if path.is_symlink() or not path.is_file():
            continue
        if path.suffix not in {".css", ".svg", ".rc", ".xml"} and path.name != "gtkrc":
            continue
        old = path.read_text(errors="surrogateescape")
        new = recolor(old)
        if path.suffix == ".css":
            new = dark_text_on_accent(new)
        if path.name == "gtk.css" and path.parent.name in {"gtk-3.0", "gtk-4.0"}:
            new = refine_gtk_css(new)
        if new != old:
            path.write_text(new, errors="surrogateescape")

    index = DST / "index.theme"
    index.write_text(index.read_text().replace("Catppuccin-Dark", "Catppuccin-Frappe-Dark"))
    print(f"built {DST}")


if __name__ == "__main__":
    main()
