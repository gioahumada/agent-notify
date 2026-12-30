#!/usr/bin/env python3

import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "App/Brand"
LOGO = ASSETS / "logo.svg"
ICON = ROOT / "App/AgentNotify/AppIcon.icon"
SIZE = 1024
KEYLINE = (672, 480)
INK = (0, 0, 1000, 740)

EDITIONS = {
    "prod": {
        "top": "#ffffff", "bottom": "#ececee", "glow": 0.0,
        "glass_top": "#3a3a3c", "glass_bottom": "#0b0b0c",
        "shadow": "#000000", "shadow_opacity": 0.22, "shine": 0.18, "rim": 0.35,
    },
}

def logo_shapes() -> tuple[str, tuple[float, float, float, float]]:
    text = LOGO.read_text()
    box = tuple(float(part) for part in re.search(r'viewBox="([^"]+)"', text).group(1).split())
    shapes = re.search(r"<svg[^>]*>(.*)</svg>", text, re.S).group(1).strip()
    shapes = re.sub(r'\s*fill="[^"]*"', "", shapes)
    return shapes, box

def placement(box) -> str:
    x, y, width, height = INK
    scale = min(KEYLINE[0] / width, KEYLINE[1] / height)
    left = (SIZE - width * scale) / 2 - x * scale
    top = (SIZE - height * scale) / 2 - y * scale
    return f"translate({left:.2f} {top:.2f}) scale({scale:.4f})"

def middle(colors) -> str:
    if "middle" not in colors:
        return ""
    return f'\n      <stop offset="0.55" stop-color="{colors["middle"]}"/>'

def logo_layer(shapes, box, colors) -> str:
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}">
  <defs>
    <linearGradient id="glass" x1="0" y1="0" x2="0.6" y2="1">
      <stop stop-color="{colors['glass_top']}"/>
      <stop offset="1" stop-color="{colors['glass_bottom']}"/>
    </linearGradient>
  </defs>
  <g transform="{placement(box)}" fill="url(#glass)">{shapes}</g>
</svg>
"""

def flat(shapes, box, colors) -> str:
    move = placement(box)
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}">
  <defs>
    <linearGradient id="fill" x1="0" y1="0" x2="0.35" y2="1">
      <stop stop-color="{colors['top']}"/>{middle(colors)}
      <stop offset="1" stop-color="{colors['bottom']}"/>
    </linearGradient>
    <radialGradient id="glow" cx="0.28" cy="0.12" r="0.75">
      <stop stop-color="#fff" stop-opacity="{colors['glow']}"/>
      <stop offset="1" stop-color="#fff" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="glass" x1="0" y1="0" x2="0.6" y2="1">
      <stop stop-color="{colors['glass_top']}" stop-opacity="0.98"/>
      <stop offset="1" stop-color="{colors['glass_bottom']}" stop-opacity="0.92"/>
    </linearGradient>
    <linearGradient id="shine" x1="0" y1="0" x2="0" y2="1">
      <stop stop-color="#fff" stop-opacity="0.9"/>
      <stop offset="0.45" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
    <linearGradient id="rim" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="#fff" stop-opacity="{colors['rim']}"/>
      <stop offset="0.5" stop-color="#fff" stop-opacity="{colors['rim'] * 0.15:.2f}"/>
      <stop offset="1" stop-color="#fff" stop-opacity="{colors['rim'] * 0.6:.2f}"/>
    </linearGradient>
    <filter id="shadow" x="-30%" y="-30%" width="160%" height="160%">
      <feGaussianBlur stdDeviation="3.2"/>
    </filter>
  </defs>
  <rect width="{SIZE}" height="{SIZE}" fill="url(#fill)"/>
  <rect width="{SIZE}" height="{SIZE}" fill="url(#glow)"/>
  <g transform="{move}">
    <g transform="translate(0 2.6)" fill="{colors['shadow']}" opacity="{colors['shadow_opacity']}" filter="url(#shadow)">{shapes}</g>
    <g fill="url(#glass)">{shapes}</g>
    <g fill="url(#shine)" opacity="{colors['shine']}">{shapes}</g>
    <g fill="none" stroke="url(#rim)" stroke-width="0.7">{shapes}</g>
  </g>
</svg>
"""

def bundle(glyph: Path, folder: Path, name: str, colors) -> None:
    target = folder / f"{name}.icon"
    shutil.rmtree(target, ignore_errors=True)
    subprocess.run(
        [
            "icon-composer", "create", str(glyph), str(folder),
            "--bundle-name", name, "--bg-color", colors["top"],
            "--glyph-scale", "1", "--no-split-layers",
            "--shadow-kind", "layer-color", "--shadow-opacity", "0.5",
            "--translucency-enabled", "--translucency-value", "0.35",
        ],
        check=True, stdout=subprocess.DEVNULL,
    )
    subprocess.run(
        [
            "icon-composer", "fill", str(target), "--type", "gradient",
            "--color", colors["top"], "--color2", colors["bottom"],
        ],
        check=True, stdout=subprocess.DEVNULL,
    )

def render(svg: Path, png: Path) -> None:
    subprocess.run(
        ["rsvg-convert", "-w", str(SIZE), "-h", str(SIZE), "-o", str(png), str(svg)],
        check=True,
    )

def main() -> int:
    shapes, box = logo_shapes()
    colors = EDITIONS["prod"]
    folder = ASSETS / "app-icon"
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "background.svg").unlink(missing_ok=True)
    (folder / "logo.svg").write_text(logo_layer(shapes, box, colors))
    bundle(folder / "logo.svg", ICON.parent, ICON.stem, colors)
    flat_svg = folder / "flat.svg"
    flat_svg.write_text(flat(shapes, box, colors))
    render(flat_svg, folder / "flat.png")
    flat_svg.unlink()
    print(f"icon: {ICON.relative_to(ROOT)}")
    return 0

if __name__ == "__main__":
    sys.exit(main())
