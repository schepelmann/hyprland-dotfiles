#!/usr/bin/env python3
"""Builds GTK themes that no upstream ships by recoloring an installed one.

    make-gtk-variant.py [--force] [--dest DIR] [NAME ...]

Each variant in VARIANTS is a copy of a Fausto-Korpsvart theme from ~/.themes
(or /usr/share/themes) with its palette swapped, so it keeps the same widgets and
spacing as the other themes. Without NAME every variant is built. An existing
target is left alone unless --force is given. --dest builds somewhere else
(for testing); the default is ~/.themes.

Color replacement is one simultaneous pass, so mapped values aren't re-mapped.
Shades of the source accent (hover/pressed) are derived from the new accent by
keeping their lightness offset, unless the variant lists them in "shades".

Dark variants keep the source's lightness order: window bg < views < surfaces.
If the new accent is too light to carry light text ("dark_on_accent"), text on
accent backgrounds turns dark (crust), and so does the source's dark text, which
is its base color and too pale once base is recolored.
"""
import argparse
import colorsys
import re
import shutil
import sys
from pathlib import Path

# Source accent and its shades, shared by Catppuccin-Dark and the other Fausto themes.
DARK_ACCENT = "27a1b9"
DARK_SHADES = ["45adc2", "37a7be", "238fa4", "3dbdd6"]
LIGHT_ACCENT = "006a83"
LIGHT_SHADES = ["007f9d", "055e75", "0a5066"]

VARIANTS = {
    "Catppuccin-Frappe-Dark": {
        "src": "Catppuccin-Dark",
        "dark_on_accent": True,
        "base": "303446",
        "crust": "232634",
        "text": "c6d0f5",
        "accent": "8caaee",
        "colors": {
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
            "f38ba8": "e78284",  # red
            "f9e2af": "e5c890",  # yellow
            "a6e3a1": "a6d189",  # green
            "89b4fa": "8caaee",  # blue
            "fab387": "ef9f76",  # peach
            "cba6f7": "ca9ee6",  # mauve
        },
        "shades": {"45adc2": "8caaee", "37a7be": "85c1dc"},
    },
    "OneDark-Dark": {
        "src": "Catppuccin-Dark",
        "dark_on_accent": True,
        "base": "282c34",
        "crust": "181a1f",
        "text": "abb2bf",
        "accent": "61afef",
        "colors": {
            "1e1e2e": "282c34",  # window bg -> base
            "292c3c": "31353f",  # views/entries -> surface0
            "2b2b3a": "31353f",
            "313244": "3e4451",  # surface1
            "3d404f": "3e4451",
            "434553": "4b5263",  # surface2
            "484856": "4b5263",
            "181825": "21252b",  # mantle
            "11111b": "181a1f",  # crust
            "eff1f5": "abb2bf",  # text
            "e6e9ef": "9da5b4",  # subtext1
            "f38ba8": "e06c75",  # red
            "f9e2af": "e5c07b",  # yellow
            "a6e3a1": "98c379",  # green
            "89b4fa": "61afef",  # blue
            "fab387": "d19a66",  # peach
            "cba6f7": "c678dd",  # mauve
            "8fcbe8": "56b6c2",  # light blue (links) -> cyan
            "1e66f5": "4078f2",  # Latte blue/yellow used in light spots -> One Light's
            "df8e1d": "c18401",
        },
    },
    # Catppuccin-Light's views are darker than its window bg; that order is kept.
    "OneDark-Light": {
        "src": "Catppuccin-Light",
        "dark_on_accent": False,
        "accent": "4078f2",
        "colors": {
            "eff1f5": "fafafa",  # base, also light text on accent
            "e6e9ef": "f0f0f0",  # window bg -> mantle
            "dce0e8": "e5e5e6",  # views -> crust
            "ccd0da": "dbdbdc",  # surface1
            "c2c5cc": "c8c8ca",  # surface2
            "1e1e2e": "383a42",  # text (mostly as rgba with alpha)
            "11111b": "232429",
            "d20f39": "e45649",  # red
            "ea113f": "e45649",
            "df8e1d": "c18401",  # yellow
            "40a02b": "50a14f",  # green
            "1e66f5": "4078f2",  # blue
            "8839ef": "a626a4",  # mauve
            "fab387": "d19a66",  # Mocha colors used in dark spots -> One Dark's
            "f9e2af": "e5c07b",
            "8fcbe8": "56b6c2",
        },
    },
}

THEME_DIRS = [Path.home() / ".themes", Path("/usr/share/themes")]
RECOLOR_SUFFIXES = {".css", ".svg", ".rc", ".xml"}


def decimal(hex_color):
    return ", ".join(str(int(hex_color[i:i + 2], 16)) for i in (0, 2, 4))


def _hls(hex_color):
    return colorsys.rgb_to_hls(*(int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)))


def derive_shade(shade, src_accent, accent):
    """The new accent, as much lighter/darker as the shade is than the source accent."""
    hue, light, sat = _hls(accent)
    light += _hls(shade)[1] - _hls(src_accent)[1]
    rgb = colorsys.hls_to_rgb(hue, min(1, max(0, light)), sat)
    return "".join(f"{round(c * 255):02x}" for c in rgb)


class Recolorer:
    def __init__(self, variant):
        self.v = variant
        dark = variant["dark_on_accent"] or "base" in variant
        src_accent, shades = (DARK_ACCENT, DARK_SHADES) if dark else (LIGHT_ACCENT, LIGHT_SHADES)
        accent = variant["accent"]
        colors = {src_accent: accent}
        colors.update({s: derive_shade(s, src_accent, accent) for s in shades})
        colors.update(variant.get("shades", {}))
        colors.update(variant["colors"])
        self.colors = colors

        self.decimal = {decimal(k): decimal(v) for k, v in colors.items()}
        self.hex_re = re.compile(r"#(" + "|".join(colors) + r")\b", re.I)
        # rgb() and rgba() with any spacing after the commas.
        dec_alts = "|".join(d.replace(", ", r",\s*") for d in self.decimal)
        self.dec_re = re.compile(r"(rgba?\()(" + dec_alts + r")(?=\s*[,)])")

    def recolor(self, text):
        text = self.hex_re.sub(lambda m: "#" + self.colors[m.group(1).lower()], text)
        return self.dec_re.sub(
            lambda m: m.group(1) + self.decimal[re.sub(r",\s*", ", ", m.group(2))], text
        )

    # --- dark variants with a light accent -------------------------------------------

    def dark_text(self, css, gtk_css):
        v = self.v
        accent, crust, text, base = v["accent"], v["crust"], v["text"], v["base"]
        block_re = re.compile(r"\{[^{}]*\}")
        on_accent_re = re.compile(r"background(?:-color)?:\s*#" + accent + r"\b")
        # 'color:' as its own property, not background-color, border-color etc.
        text_re = re.compile(
            r"(?<![-\w])color:\s*(?:#" + text + r"\b|rgba\(" + re.escape(decimal(text)) + r",\s*([0-9.]+)\))"
        )

        def fix_text(m):
            return f"color: rgba({decimal(crust)}, {m.group(1)})" if m.group(1) else f"color: #{crust}"

        css = block_re.sub(
            lambda m: text_re.sub(fix_text, m.group(0)) if on_accent_re.search(m.group(0)) else m.group(0),
            css,
        )
        css = re.sub(
            r"(@define-color (?:theme_unfocused_)?(?:theme_)?selected_fg_color) #" + text + ";",
            lambda m: f"{m.group(1)} #{crust};",
            css,
        )
        if gtk_css:
            # The source's dark text is its base color.
            b = re.escape(decimal(base))
            css = re.sub(r"(?<![-\w])color:\s*rgba\(" + b + r", 0\.87\)", f"color: #{crust}", css)
            css = re.sub(
                r"(?<![-\w])color:\s*rgba\(" + b + r", ([0-9.]+)\)",
                lambda m: f"color: rgba({decimal(crust)}, {m.group(1)})",
                css,
            )
            css = re.sub(r"(?<![-\w])color:\s*#" + base + r"\b", f"color: #{crust}", css)
        return css


def find_source(name):
    for d in THEME_DIRS:
        if (d / name).is_dir():
            return d / name
    return None


def build(name, dest_root, force):
    variant = VARIANTS[name]
    dst = dest_root / name
    if dst.exists() and not force:
        print(f"{dst} already exists, skipped (--force rebuilds it)")
        return True
    src = find_source(variant["src"])
    if src is None:
        print(f"{variant['src']} not found: install that GTK theme first", file=sys.stderr)
        return False

    if dst.exists():
        shutil.rmtree(dst)
    shutil.copytree(src, dst, symlinks=True)
    r = Recolorer(variant)
    for path in dst.rglob("*"):
        if path.is_symlink() or not path.is_file():
            continue
        if path.suffix not in RECOLOR_SUFFIXES and path.name != "gtkrc":
            continue
        old = path.read_text(errors="surrogateescape")
        new = r.recolor(old)
        if variant["dark_on_accent"] and path.suffix == ".css":
            gtk_css = path.name == "gtk.css" and path.parent.name in {"gtk-3.0", "gtk-4.0"}
            new = r.dark_text(new, gtk_css)
        if new != old:
            path.write_text(new, errors="surrogateescape")

    index = dst / "index.theme"
    if index.exists():
        index.write_text(index.read_text().replace(variant["src"], name))
    print(f"built {dst}")
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("names", nargs="*", metavar="NAME", help=", ".join(VARIANTS))
    parser.add_argument("--force", action="store_true", help="rebuild existing themes")
    parser.add_argument("--dest", type=Path, default=Path.home() / ".themes")
    args = parser.parse_args()

    unknown = [n for n in args.names if n not in VARIANTS]
    if unknown:
        parser.error(f"unknown variant(s): {', '.join(unknown)}")
    args.dest.mkdir(parents=True, exist_ok=True)
    ok = [build(n, args.dest, args.force) for n in args.names or VARIANTS]
    sys.exit(0 if all(ok) else 1)


if __name__ == "__main__":
    main()
