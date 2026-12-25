"""Generate tinted 16x16 pixel-art sprite strips for the new campaign enemies.

Recolors existing strips (zombie / zombie_crawler / slime / slime_small) by
hue-shifting in HSV space, preserving alpha and per-pixel luminance shape.
All outputs are normalized to strip8 (128x16, 8 frames of 16x16) so they
share the zombie.tscn animation layout: idle frames 0-1, walk frames 2-7.

Sources (addons/top_down/assets/images/characters/):
  zombie_16x16_strip8.png            (128x16, 8 frames)
  zombie_crawler_16x16_strip6-sheet.png (96x16, 6 frames)
  slime_16x16_strip8.png             (128x16, 8 frames)
  slime_small_16x16_strip7.png       (112x16, 7 frames)

Outputs (addons/top_down/assets/images/characters/enemies/):
  runner_16x16_strip8.png    zombie base, green-yellow tint
  brute_16x16_strip8.png     crawler base, red-brown tint
  spitter_16x16_strip8.png   slime base, purple tint
  exploder_16x16_strip8.png  slime_small base, orange tint

Run: python tools/gen_enemy_sprites.py
Requires Pillow. Nearest-neighbour only (no resampling of frames).
"""

import colorsys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "addons" / "top_down" / "assets" / "images" / "characters"
OUT_DIR = SRC_DIR / "enemies"
FRAME = 16
OUT_FRAMES = 8

# (output_name, source_name, frame_map, hue_shift, sat_mult, val_mult)
# frame_map: output frame index -> source frame index.
SPECS = [
    ("runner_16x16_strip8.png",
     "zombie_16x16_strip8.png",
     [0, 1, 2, 3, 4, 5, 6, 7], -0.08, 1.15, 1.05),
    ("brute_16x16_strip8.png",
     "zombie_crawler_16x16_strip6-sheet.png",
     [0, 1, 0, 1, 2, 3, 4, 5], 0.02, 1.20, 0.85),
    ("spitter_16x16_strip8.png",
     "slime_16x16_strip8.png",
     [0, 1, 2, 3, 4, 5, 6, 7], 0.18, 1.25, 1.0),
    ("exploder_16x16_strip8.png",
     "slime_small_16x16_strip7.png",
     [0, 1, 2, 3, 4, 5, 6, 6], -0.12, 1.30, 1.10),
]


def tint_pixel(r, g, b, a, hue_shift, sat_mult, val_mult):
    if a == 0:
        return (0, 0, 0, 0)
    h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
    h = (h + hue_shift) % 1.0
    s = min(1.0, s * sat_mult)
    v = min(1.0, v * val_mult)
    r2, g2, b2 = colorsys.hsv_to_rgb(h, s, v)
    return (round(r2 * 255), round(g2 * 255), round(b2 * 255), a)


def build_strip(src_path, frame_map, hue_shift, sat_mult, val_mult):
    src = Image.open(src_path).convert("RGBA")
    src_frames = src.width // FRAME
    if src.height != FRAME:
        raise ValueError(f"{src_path}: expected height {FRAME}, got {src.height}")
    if max(frame_map) >= src_frames:
        raise ValueError(f"{src_path}: frame_map exceeds {src_frames} source frames")
    out = Image.new("RGBA", (FRAME * OUT_FRAMES, FRAME), (0, 0, 0, 0))
    for out_idx, src_idx in enumerate(frame_map):
        frame = src.crop((src_idx * FRAME, 0, (src_idx + 1) * FRAME, FRAME))
        px = frame.load()
        tinted = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
        tpx = tinted.load()
        for y in range(FRAME):
            for x in range(FRAME):
                tpx[x, y] = tint_pixel(*px[x, y], hue_shift, sat_mult, val_mult)
        out.paste(tinted, (out_idx * FRAME, 0))
    return out


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for out_name, src_name, frame_map, hue_shift, sat_mult, val_mult in SPECS:
        src_path = SRC_DIR / src_name
        if not src_path.exists():
            raise FileNotFoundError(f"missing source strip: {src_path}")
        strip = build_strip(src_path, frame_map, hue_shift, sat_mult, val_mult)
        dest = OUT_DIR / out_name
        strip.save(dest)
        print(f"{dest}  {strip.size} {strip.mode}  <- {src_name} map={frame_map}")


if __name__ == "__main__":
    main()
