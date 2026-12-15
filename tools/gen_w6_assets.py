"""Generate the W6 polish pixel-art set for 009-shooter.

Everything written by this script is original work authored for this repository
and is released under CC0-1.0 (see CREDITS.md). Nothing is downloaded and no
third-party pixels are copied.

Colour choice is derived from the tones the rooms actually use: the isometric
tilesets are built from (91,83,125) floor / (57,41,70) mid / (36,20,44) wall, so
props use warm wood + cool stone values that sit *between* those values and stay
readable without leaving the art direction.

Usage:  python tools/gen_w6_assets.py [--repo <path>]
Idempotent: re-running reproduces byte-identical PNGs (no randomness).
"""

from __future__ import annotations

import argparse
import pathlib

from PIL import Image

# Curated palette (see module docstring).
WOOD_L = (150, 114, 80)
WOOD = (112, 82, 58)
WOOD_D = (70, 48, 36)
STONE_L = (140, 130, 166)
STONE = (104, 94, 130)
STONE_D = (58, 44, 66)
METAL = (158, 160, 178)
METAL_D = (96, 96, 116)
BONE = (222, 214, 190)
BONE_D = (168, 158, 136)
INK = (26, 22, 20)


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


def shade(c, f):
    return tuple(max(0, min(255, int(round(v * f)))) for v in c)  # type: ignore[return-value]


def put(img, x, y, c):
    if 0 <= x < img.width and 0 <= y < img.height:
        img.putpixel((x, y), c)


def rect(img, x0, y0, w, h, c):
    for y in range(y0, y0 + h):
        for x in range(x0, x0 + w):
            put(img, x, y, c)


def outline(img, x0, y0, w, h, c):
    for x in range(x0, x0 + w):
        put(img, x, y0, c)
        put(img, x, y0 + h - 1, c)
    for y in range(y0, y0 + h):
        put(img, x0, y, c)
        put(img, x0 + w - 1, y, c)


# --------------------------------------------------------------------------
# props
# --------------------------------------------------------------------------

def make_crate():
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    rect(img, 1, 3, 14, 12, rgba(WOOD))
    outline(img, 1, 3, 14, 12, rgba(WOOD_D))
    rect(img, 2, 4, 12, 1, rgba(WOOD_L))          # top highlight
    for y in (7, 11):
        rect(img, 2, y, 12, 1, rgba(WOOD_D))      # plank seams
    for i in range(11):                            # diagonal brace
        put(img, 2 + i, 5 + int(i * 0.72), rgba(WOOD_L))
        put(img, 2 + i, 6 + int(i * 0.72), rgba(WOOD_L))
    for cx, cy in ((2, 4), (13, 4), (2, 13), (13, 13)):
        put(img, cx, cy, rgba(METAL))              # rivets
    return img


def make_barrel():
    img = Image.new("RGBA", (12, 16), (0, 0, 0, 0))
    rect(img, 1, 2, 10, 13, rgba(WOOD))
    rect(img, 0, 4, 12, 9, rgba(WOOD))
    outline(img, 0, 4, 12, 9, rgba(WOOD_D))
    rect(img, 1, 1, 10, 2, rgba(WOOD_L))           # lid
    rect(img, 2, 2, 8, 1, rgba(WOOD_D))
    for y in (5, 6, 11, 12):
        rect(img, 0, y, 12, 1, rgba(METAL_D))      # hoops
    for y in range(7, 11):
        put(img, 2, y, rgba(WOOD_D))               # stave seam
        put(img, 8, y, rgba(WOOD_L))
    return img


def make_rock():
    img = Image.new("RGBA", (12, 10), (0, 0, 0, 0))
    rows = [(3, 6), (2, 8), (1, 10), (1, 10), (0, 12), (0, 12)]
    for i, (x0, w) in enumerate(rows):
        rect(img, x0, 1 + i, w, 1, rgba(STONE))
    rect(img, 3, 1, 5, 1, rgba(STONE_L))
    rect(img, 2, 2, 3, 1, rgba(STONE_L))
    for y in range(2, 7):
        put(img, 10, y, rgba(STONE_D))
        put(img, 1, y + 1, rgba(STONE_D))
    for i in range(4):                             # facet crack
        put(img, 3 + i, 3 + (i % 2), rgba(STONE_D))
    return img


def make_bones():
    img = Image.new("RGBA", (14, 10), (0, 0, 0, 0))
    for i in range(10):                            # two long bones
        put(img, 2 + i, 7 - int(i * 0.55), rgba(BONE))
        put(img, 2 + i, 8 - int(i * 0.55), rgba(BONE_D))
        put(img, 2 + i, 3 + int(i * 0.45), rgba(BONE))
    rect(img, 8, 0, 5, 4, rgba(BONE))              # skull
    rect(img, 9, 4, 3, 1, rgba(BONE_D))
    put(img, 9, 1, rgba(INK))
    put(img, 11, 1, rgba(INK))
    return img


def make_torch():
    img = Image.new("RGBA", (8, 18), (0, 0, 0, 0))
    rect(img, 3, 5, 2, 13, rgba(WOOD))
    for y in range(6, 18):
        put(img, 4, y, rgba(WOOD_D))
    rect(img, 2, 3, 4, 3, rgba(WOOD_D))            # bowl
    rect(img, 2, 3, 4, 1, rgba(METAL_D))
    rect(img, 2, 12, 4, 1, rgba(METAL_D))          # grip band
    return img


def make_flame_strip():
    """4 frames of an 8x8 looping flame."""
    strip = Image.new("RGBA", (32, 8), (0, 0, 0, 0))
    shapes = [
        [(3, 1), (4, 1), (2, 2), (3, 2), (4, 2), (5, 2), (2, 3), (3, 3), (4, 3), (5, 3), (3, 4), (4, 4)],
        [(3, 0), (4, 1), (2, 2), (3, 2), (4, 2), (5, 2), (3, 3), (4, 3), (5, 3), (2, 3), (3, 4), (4, 4)],
        [(4, 0), (3, 1), (4, 1), (2, 2), (3, 2), (4, 2), (5, 2), (2, 3), (3, 3), (4, 3), (3, 4), (4, 4)],
        [(3, 0), (3, 1), (4, 1), (2, 2), (3, 2), (4, 2), (5, 2), (4, 3), (5, 3), (3, 3), (3, 4), (4, 4)],
    ]
    outer = (252, 176, 66, 255)
    inner = (255, 236, 160, 255)
    for i, pts in enumerate(shapes):
        for x, y in pts:
            strip.putpixel((i * 8 + x, y), inner if y >= 3 else outer)
    return strip


# --------------------------------------------------------------------------
# vfx
# --------------------------------------------------------------------------

def make_muzzle_strip():
    """4 frames of a 16x16 directional muzzle flash pointing +x."""
    strip = Image.new("RGBA", (64, 16), (0, 0, 0, 0))
    hot = (255, 250, 214, 255)
    mid = (255, 206, 96, 255)
    cool = (236, 132, 48, 200)
    for i, (core, mid_r, spike) in enumerate([(3, 6, 9), (4, 7, 11), (3, 6, 8), (2, 4, 6)]):
        cx, cy = 5, 8
        for dx in range(-core, core + 1):
            for dy in range(-core, core + 1):
                if abs(dx) + abs(dy) <= core:
                    strip.putpixel((cx + dx, cy + dy), hot)
        for dx in range(-mid_r, mid_r + 1):
            for dy in range(-mid_r, mid_r + 1):
                d = abs(dx) + abs(dy)
                if core < d <= mid_r and abs(dx) + abs(dy * 2) <= mid_r * 2:
                    strip.putpixel((cx + dx, cy + dy), mid)
        for s in range(mid_r, spike):
            strip.putpixel((cx + s, cy), mid)
            strip.putpixel((cx + s - 1, cy - 1), cool)
            strip.putpixel((cx + s - 1, cy + 1), cool)
        strip.putpixel((cx + spike, cy), cool)
    return strip


def make_spark_strip():
    """4 frames of a 12x12 impact spark burst."""
    strip = Image.new("RGBA", (48, 12), (0, 0, 0, 0))
    bright = (255, 246, 210, 255)
    warm = (255, 190, 110, 230)
    dust = (196, 150, 110, 150)
    for i, (core, arm, tip) in enumerate([(1, 3, 4), (2, 4, 6), (2, 5, 8), (1, 3, 6)]):
        cx = cy = 6
        for dx in range(-core, core + 1):
            for dy in range(-core, core + 1):
                if abs(dx) + abs(dy) <= core:
                    strip.putpixel((i * 12 + cx + dx, cy + dy), bright)
        for d in range(core + 1, arm + 1):
            for sx, sy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                strip.putpixel((i * 12 + cx + sx * d, cy + sy * d), warm)
        for sx, sy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
            strip.putpixel((i * 12 + cx + sx * (tip // 2), cy + sy * (tip // 2)), dust)
    return strip


def make_glow(size=32):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    c = (size - 1) / 2.0
    for y in range(size):
        for x in range(size):
            d = (((x - c) ** 2 + (y - c) ** 2) ** 0.5) / (size / 2.0)
            a = max(0.0, 1.0 - d)
            img.putpixel((x, y), (255, 226, 168, int(round(255 * a * a))))
    return img


def make_vignette(size=96):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    c = size / 2.0
    for y in range(size):
        for x in range(size):
            dx = (x - c) / c
            dy = (y - c) / c
            d = (dx * dx + dy * dy) ** 0.5
            a = max(0.0, min(1.0, (d - 0.45) / 0.75))
            img.putpixel((x, y), (128, 16, 16, int(round(255 * a * a))))
    return img


# --------------------------------------------------------------------------
# decals + door hint
# --------------------------------------------------------------------------

def make_crack(w, h, phase):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    dark = rgba(INK, 200)
    soft = rgba(INK, 110)
    x, y = 0, h // 2
    while x < w:
        put(img, x, y, dark)
        put(img, x, min(h - 1, y + 1), soft)
        x += 1
        if (x + phase) % 3 == 0:
            y = max(0, min(h - 1, y + (1 if (x + phase) % 2 else -1)))
    bx, by = w // 2, y
    for i in range(1, max(2, w // 4)):
        put(img, min(w - 1, bx + i), max(0, min(h - 1, by - i)), rgba(INK, 150))
    return img


def make_stain(w, h):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    col = (96, 24, 24, 150)
    edge = (64, 16, 16, 110)
    c = (w / 2.0, h / 2.0)
    for y in range(h):
        for x in range(w):
            dx = (x - c[0]) / (w / 2.0)
            dy = (y - c[1]) / (h / 2.0)
            d = (dx * dx + dy * dy) ** 0.5
            if d < 0.72:
                img.putpixel((x, y), col)
            elif d < 1.0 and (x * 7 + y * 3) % 3 == 0:
                img.putpixel((x, y), edge)
    return img


def make_door_hint():
    """2 frames of an 8x8 upward chevron (door affordance hint)."""
    strip = Image.new("RGBA", (16, 8), (0, 0, 0, 0))
    lit = (226, 240, 255, 255)
    dim = (120, 168, 210, 220)
    for i, off in enumerate((0, 1)):
        for k in range(4):
            strip.putpixel((i * 8 + 1 + k, 4 - k + off), lit)
            strip.putpixel((i * 8 + 7 - k, 4 - k + off), lit)
            strip.putpixel((i * 8 + 1 + k, 5 - k + off), dim)
            strip.putpixel((i * 8 + 7 - k, 5 - k + off), dim)
    return strip


# --------------------------------------------------------------------------
# writer
# --------------------------------------------------------------------------

def save(img: Image.Image, path: pathlib.Path) -> int:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, "PNG", optimize=True)
    return path.stat().st_size


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default=str(pathlib.Path(__file__).resolve().parents[1]))
    args = ap.parse_args()
    repo = pathlib.Path(args.repo)
    images = repo / "addons/top_down/assets/images"

    jobs = [
        (images / "vfx/muzzle_strip4.png", make_muzzle_strip()),
        (images / "vfx/spark_strip4.png", make_spark_strip()),
        (images / "vfx/torch_flame_strip4.png", make_flame_strip()),
        (images / "vfx/light_glow_32.png", make_glow(32)),
        (images / "vfx/vignette_96.png", make_vignette(96)),
        (images / "props/prop_crate.png", make_crate()),
        (images / "props/prop_barrel.png", make_barrel()),
        (images / "props/prop_rock.png", make_rock()),
        (images / "props/prop_bones.png", make_bones()),
        (images / "props/prop_torch.png", make_torch()),
        (images / "props/decal_crack_0.png", make_crack(16, 10, 0)),
        (images / "props/decal_crack_1.png", make_crack(12, 10, 1)),
        (images / "props/decal_stain_0.png", make_stain(14, 10)),
        (images / "misc/door_hint_strip2.png", make_door_hint()),
    ]
    total = 0
    for path, img in jobs:
        if max(img.size) > 512:
            raise SystemExit("thumbnail too large: %s" % path)
        size = save(img, path)
        total += size
        print("wrote %-58s %2dx%-2d %5d B" % (
            path.relative_to(repo).as_posix(), img.width, img.height, size))
    print("TOTAL new asset bytes:", total)


if __name__ == "__main__":
    main()
