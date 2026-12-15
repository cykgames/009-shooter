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
# Chipped-edge / dust highlight. Deliberately far above the floor value: the
# rooms are lit with a dark isometric floor (91,83,125), and a decal drawn only
# in INK averages 1.6:1 against it, i.e. it is invisible in play. Every decal
# below pairs its dark marks with this value so the covered-pixel mean contrast
# clears 3:1 (asserted in check_contrast()).
CHIPPED = (206, 200, 224)
FLOOR_BASE = (91, 83, 125)
FLOOR_MID = (57, 41, 70)
DETAIL_INK = (18, 12, 26)
DETAIL_LIT = (200, 192, 222)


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
    """Floor crack: a dark fissure with a chipped light edge.

    The highlight is not cosmetic polish - on the (91,83,125) floor an ink-only
    decal measures 1.58:1 mean contrast and cannot be seen while the camera
    moves, which is what the W6 review reported. Pairing every dark run with a
    CHIPPED pixel lifts the covered-pixel mean above 3:1.
    """
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    dark = rgba(INK)
    lit = rgba(CHIPPED)
    x, y = 0, h // 2
    while x < w:
        put(img, x, y, dark)
        put(img, x, y + 1, dark)
        put(img, x, y + 2, lit)
        x += 1
        if (x + phase) % 3 == 0:
            y = max(0, min(h - 3, y + (1 if (x + phase) % 2 else -1)))
    bx, by = w // 2, y
    for i in range(1, max(2, w // 4)):
        put(img, min(w - 1, bx + i), max(0, by - i), dark)
        put(img, min(w - 1, bx + i), max(0, by - i) + 1, lit)
    return img


def make_stain(w, h):
    """Pale dried-fluid blotch with a mid-tone splash ring.

    Same contrast rule as make_crack(): a dark red stain on a dark floor is a
    1.29:1 no-op, so the body is a pale dust tone and only the ring sits lower
    (still above the floor value).
    """
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    col = (206, 198, 216, 230)
    edge = (160, 152, 182, 255)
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
# floor detail (TileDecorLayer tiles, 32x32 atlas region, transparent except
# the marks so the base floor shows through)
# --------------------------------------------------------------------------

def iso_diamond_span(y, w=32, cell_h=16):
    """(x0, x1) exclusive span of the isometric floor diamond on row y.

    Follows the room tileset's 32x16 cell metrics (row width grows 4 px per row:
    4*min(y, 16-y) + 2, capped at the tile width). These are tile *metrics* - no
    pixel data is read out of any existing art.
    """
    if y > cell_h:
        return None
    width = min(w, 4 * min(y, cell_h - y) + 2)
    x0 = (w - width) // 2
    return (x0, x0 + width)


def _paint(img, x, y, c):
    span = iso_diamond_span(y)
    if span is not None and span[0] <= x < span[1]:
        img.putpixel((x, y), c)


def make_floor_detail(variant):
    """One 32x32 floor-detail tile.

    The W6 review measured the previous detail set (atlas row 3 of the room
    tileset) at 16-21 differing pixels per 32x32 tile - a 1-2% tint patch that
    only read as a grid artefact, and partly a literal no-op because the palette
    contained the base tile itself. Every variant here carries a real value step
    (dark marks + a lit chipped edge, clipped to the floor diamond) and is
    verified by check_contrast() below.
    """
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    if variant == 0:  # long crack with a branch, running across the tile
        y = 8
        for x in range(1, 31):
            if x % 6 == 0:
                y += 1
            elif x % 7 == 0:
                y -= 1
            y = max(3, min(12, y))
            for dy in (0, 1):
                _paint(img, x, y + dy, DETAIL_INK)
            for dy in (2, 3):
                _paint(img, x, y + dy, DETAIL_LIT)
        bx, by = 19, y
        for i in range(1, 8):
            for dy in (0, 1):
                _paint(img, bx + i, by - i + dy, DETAIL_INK)
            _paint(img, bx + i, by - i - 1, DETAIL_LIT)
    elif variant == 1:  # two crossing iso-axis cracks
        for t in range(-6, 7):
            x, y = 16 + t * 2, 7 + t
            for dx in (0, 1):
                _paint(img, x + dx, y, DETAIL_INK)
                _paint(img, x + dx, y + 1, DETAIL_INK)
                _paint(img, x + dx, y + 2, DETAIL_LIT)
                _paint(img, x + dx, y + 3, DETAIL_LIT)
        for t in range(-5, 6):
            x, y = 16 - t * 2, 10 + t
            for dx in (0, 1):
                _paint(img, x + dx, y, DETAIL_INK)
                _paint(img, x + dx, y + 1, DETAIL_LIT)
    elif variant == 2:  # grout shadow along the two lower cell edges
        for x in range(0, 17):
            y = 8 + x // 2
            _paint(img, x, y, DETAIL_INK)
            _paint(img, x, y - 1, DETAIL_INK)
            _paint(img, x, y - 2, DETAIL_LIT)
        for x in range(16, 32):
            y = 24 - x // 2
            _paint(img, x, y, DETAIL_INK)
            _paint(img, x, y - 1, DETAIL_INK)
            _paint(img, x, y - 2, DETAIL_LIT)
    else:  # pockmarked / pitted surface
        pits = [(8, 8), (12, 6), (16, 10), (20, 7), (24, 9), (10, 11),
                (18, 12), (14, 8), (22, 12), (26, 7), (6, 10), (16, 5)]
        for px, py in pits:
            for dx in range(2):
                for dy in range(2):
                    _paint(img, px + dx, py + dy, DETAIL_INK)
            for dx in range(2):
                _paint(img, px + dx, py + 2, DETAIL_LIT)
                _paint(img, px + 2, py + dx, DETAIL_LIT)
    return img


def make_floor_detail_strip():
    strip = Image.new("RGBA", (128, 32), (0, 0, 0, 0))
    for v in range(4):
        strip.paste(make_floor_detail(v), (v * 32, 0))
    return strip


# --------------------------------------------------------------------------
# legibility gate
# --------------------------------------------------------------------------

def _wcag_lum(c):
    def chan(v):
        s = v / 255.0
        return s / 12.92 if s <= 0.04045 else ((s + 0.055) / 1.055) ** 2.4
    r, g, b = (chan(v) for v in c[:3])
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def _over(fg, bg):
    a = fg[3] / 255.0
    return tuple(fg[i] * a + bg[i] * (1.0 - a) for i in range(3))


def _ratio(l1, l2):
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def check_contrast(name, img, tile=None, min_mean=3.0, min_px=30, min_fraction=0.0):
    """Fail the build if a decal / floor-detail sheet stops reading on the floor.

    Mean WCAG contrast is taken over the covered (alpha > 0) pixels after
    compositing onto FLOOR_BASE - the same metric the W6 visual review used, so
    the numbers quoted in CREDITS.md can be re-measured with the same tool.
    Coverage is checked as a fraction of the sheet (a 12x10 decal and a 32x32
    tile cannot share an absolute pixel floor).
    """
    box = (0, 0, img.width, img.height) if tile is None else (tile * 32, 0, tile * 32 + 32, 32)
    bg_l = _wcag_lum(FLOOR_BASE)
    total = 0.0
    covered = 0
    for y in range(box[1], box[3]):
        for x in range(box[0], box[2]):
            px = img.getpixel((x, y))
            if px[3] == 0:
                continue
            covered += 1
            total += _ratio(_wcag_lum(_over(px, FLOOR_BASE)), bg_l)
    mean = total / covered if covered else 0.0
    area = (box[2] - box[0]) * (box[3] - box[1])
    if covered < min_px or covered < min_fraction * area:
        raise SystemExit("%s: only %d covered px of %d (need >= %d px / %.0f%%)"
                         % (name, covered, area, min_px, min_fraction * 100))
    if mean < min_mean:
        raise SystemExit("%s: mean contrast %.2f:1 over %d px (need >= %.1f:1)"
                         % (name, mean, covered, min_mean))
    print("legible %-34s mean %.2f:1 over %d px (%.0f%% coverage)"
          % (name, mean, covered, 100.0 * covered / area))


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
        (images / "tilesets/floor_detail_w6.png", make_floor_detail_strip()),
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

    # Legibility gate: the W6 review measured the previous decal / floor-detail
    # set at 1.29-1.58:1 against the room floor (i.e. invisible in motion). Keep
    # that from silently coming back.
    check_contrast("decal_crack_0.png", make_crack(16, 10, 0), min_fraction=0.25)
    check_contrast("decal_crack_1.png", make_crack(12, 10, 1), min_fraction=0.25)
    check_contrast("decal_stain_0.png", make_stain(14, 10), min_fraction=0.25)
    strip = make_floor_detail_strip()
    for v in range(4):
        check_contrast("floor_detail_w6.png tile %d" % v, strip, tile=v,
                       min_mean=3.0, min_px=80)


if __name__ == "__main__":
    main()
