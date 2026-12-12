#!/usr/bin/env python3
"""Draw the Otracker mark: a dot-matrix O with a target core.

Run from the repository root:
    python3 scripts/make-icon.py
"""

from pathlib import Path
from PIL import Image, ImageDraw

# '#' ink, 'o' accent, '.' empty. 12 x 12 dot grid.
PATTERN = [
    "............",
    "...######...",
    "..##....##..",
    ".##......##.",
    ".##......##.",
    ".##..oo..##.",
    ".##..oo..##.",
    ".##......##.",
    ".##......##.",
    "..##....##..",
    "...######...",
    "............",
]

INK = (250, 250, 250, 255)
ACCENT = (107, 143, 255, 255)
BG = (12, 12, 12, 255)

SIZE = 1024
SUPERSAMPLE = 4


def draw() -> Image.Image:
    s = SIZE * SUPERSAMPLE
    img = Image.new("RGBA", (s, s), BG)
    d = ImageDraw.Draw(img)

    rows = len(PATTERN)
    cols = len(PATTERN[0])
    grid = 0.72  # fraction of the canvas used by the dot grid
    cell = s * grid / cols
    dot = cell * 0.60
    origin_x = (s - cell * cols) / 2
    origin_y = (s - cell * rows) / 2

    for r, row in enumerate(PATTERN):
        for c, ch in enumerate(row):
            if ch == ".":
                continue
            cx = origin_x + cell * c + cell / 2
            cy = origin_y + cell * r + cell / 2
            color = ACCENT if ch == "o" else INK
            d.ellipse((cx - dot / 2, cy - dot / 2, cx + dot / 2, cy + dot / 2), fill=color)

    return img.resize((SIZE, SIZE), Image.LANCZOS)


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    icon = draw()
    targets = [
        root / "Otracker/Assets.xcassets/AppIcon.appiconset/icon-1024.png",
        root / "docs/icon.png",
    ]
    for path in targets:
        path.parent.mkdir(parents=True, exist_ok=True)
        icon.save(path)
        print(f"wrote {path}")


if __name__ == "__main__":
    main()
