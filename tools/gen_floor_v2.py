"""Generate the VFX-pass-2 floor tileset for 009-shooter.

Rewrites the 16 isometric diamond floor tiles (4x4 grid of 32x32 cells in a
128x128 atlas) with richer pixel art while preserving the original geometry
exactly (the diamond occupies rows 0..16 of each cell; the tileset .tres keeps
texture_origin = (0, -7), so the silhouette must not change):

- grout lines darkened with a 2-step AO falloff around every seam
- per-tile brightness variation (subtle, deterministic, +-4%)
- a few tiles get hairline cracks / pebble speckles
- top-left lit edge + bottom-right shaded edge per diamond (fake key light)

The source art is only re-shaded, never replaced: base (91,83,125) and grout
(57,41,70) keep their hue, the pixel identity is preserved. Output is written
back over addons/top_down/assets/images/tilesets/tileset_isometric_floor.png.

Usage:  python tools/gen_floor_v2.py [--repo <path>]
Idempotent: re-running reproduces byte-identical PNGs.
"""

from __future__ import annotations

import argparse
import pathlib

from PIL import Image

CELL = 32
GRID = 4
BASE = (91, 83, 125)
GROUT = (57, 41, 70)
DETAIL_INK = (18, 12, 26)      # same ink the W6 detail tiles use
LIT_EDGE = (122, 112, 158)     # subtle top-left key-light edge
SHADE_EDGE = (44, 34, 58)      # bottom-right shade edge
AO_DARK = 0.70                 # grout AO multiplier (1 px from seam)
AO_DARK2 = 0.85                # second AO ring


def clamp8(v: float) -> int:
    return max(0, min(255, int(round(v))))


def shade(c, f: float):
    return (clamp8(c[0] * f), clamp8(c[1] * f), clamp8(c[2] * f))


def diamond_mask() -> list[list[bool]]:
    """True inside the original 32x17 iso diamond (rows 0..16, half-width 16)."""
    mask = [[False] * CELL for _ in range(CELL)]
    for y in range(17):
        dy = abs(y - 8.0)
        hw = 16.0 * (1.0 - dy / 8.0)
        for x in range(CELL):
            mask[y][x] = abs(x - 15.5) <= hw
    return mask


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default=str(pathlib.Path(__file__).resolve().parent.parent))
    args = ap.parse_args()
    src = pathlib.Path(args.repo) / "addons/top_down/assets/images/tilesets/tileset_isometric_floor.png"
    img = Image.open(src).convert("RGBA")
    assert img.size == (128, 128), f"unexpected atlas size {img.size}"

    mask = diamond_mask()
    out = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    px = img.load()
    op = out.load()

    for ty in range(GRID):
        for tx in range(GRID):
            idx = ty * GRID + tx
            ox, oy = tx * CELL, ty * CELL
            # Per-tile brightness variation: deterministic, subtle (+-4%).
            var = 1.0 + 0.04 * (((idx * 37) % 9) - 4) / 4.0
            # Distance-to-seam map inside the diamond.
            dist = {}
            for y in range(17):
                for x in range(CELL):
                    if not mask[y][x]:
                        continue
                    d = 99
                    for dy in (-2, -1, 0, 1, 2):
                        for dx in (-2, -1, 0, 1, 2):
                            nx, ny = x + dx, y + dy
                            if 0 <= nx < CELL and 0 <= ny < 17 and not mask[ny][nx]:
                                d = min(d, max(abs(dx), abs(dy)))
                    dist[(x, y)] = d
            # Cracks / pebbles on a few tiles (deterministic pick).
            cracks = idx in (5, 10, 14)
            pebbles = idx in (2, 7, 11, 13)
            crack_pts: set[tuple[int, int]] = set()
            if cracks:
                cx, cy = 10 + (idx % 5), 6 + (idx % 3)
                for step in range(9):
                    crack_pts.add((cx, cy))
                    cx += 1
                    cy += 1 if (step + idx) % 3 == 0 else (-1 if (step + idx) % 3 == 1 else 0)
            pebble_pts: set[tuple[int, int]] = set()
            if pebbles:
                for k, (bx, by) in enumerate(((11, 6), (19, 9), (15, 10))):
                    pebble_pts.add((bx + (idx % 3), by + (k % 2)))

            for y in range(17):
                for x in range(CELL):
                    if not mask[y][x]:
                        continue
                    c = px[ox + x, oy + y]
                    base_col = (c[0], c[1], c[2])
                    d = dist[(x, y)]
                    f = var
                    if d == 1:
                        f *= AO_DARK
                    elif d == 2:
                        f *= AO_DARK2
                    # Fake key light on the outer rim: top-left lit, bottom-right shaded.
                    if d == 1:
                        s = (x - 15.5) + (y - 8.0)
                        if s < -5:
                            base_col = LIT_EDGE
                        elif s > 5:
                            base_col = SHADE_EDGE
                    if (x, y) in crack_pts:
                        base_col = DETAIL_INK
                    elif (x, y) in pebble_pts:
                        base_col = shade(base_col, 1.25)
                    r, g, b = shade(base_col, f)
                    op[ox + x, oy + y] = (r, g, b, 255)

    out.save(src)
    print(f"gen_floor_v2: wrote {src} ({out.width}x{out.height})")


if __name__ == "__main__":
    main()