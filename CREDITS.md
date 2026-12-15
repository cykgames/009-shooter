# Asset credits

Upstream engine/template and pre-existing art credits live in
[README.md](README.md#credits) (Godot-GameTemplate by nezvers, MIT; all
`addons/top_down/assets/**` sprites/sounds/music that shipped before this file
are the template author's work).

This file tracks **third-party or newly added media** so every file in the repo
has a licence trail.

## W6 polish pack (2026-12-15) — CC0

Every file below was **generated procedurally in this repository** by
[`tools/gen_w6_assets.py`](tools/gen_w6_assets.py) (pure Python, stdlib only, no
third-party image data, no downloaded archive). They are released under
**CC0 1.0 Universal (Public Domain)** - https://creativecommons.org/publicdomain/zero/1.0/ -
and no external source URL applies because nothing was downloaded.
All thumbnails are far below the 512 px cap (largest is 96 x 96).

| File | Size (px) | Purpose |
|------|-----------|---------|
| `addons/top_down/assets/images/vfx/muzzle_strip4.png` | 64 x 16 (4 frames) | muzzle flash frames |
| `addons/top_down/assets/images/vfx/spark_strip4.png` | 48 x 12 (4 frames) | bullet impact spark |
| `addons/top_down/assets/images/vfx/torch_flame_strip4.png` | 32 x 8 (4 frames) | torch flame flicker |
| `addons/top_down/assets/images/vfx/light_glow_32.png` | 32 x 32 | PointLight2D texture (torch, door glow) |
| `addons/top_down/assets/images/vfx/vignette_96.png` | 96 x 96 | low-health screen vignette |
| `addons/top_down/assets/images/props/prop_crate.png` | 16 x 16 | crate prop |
| `addons/top_down/assets/images/props/prop_barrel.png` | 12 x 16 | barrel prop |
| `addons/top_down/assets/images/props/prop_rock.png` | 12 x 10 | rock prop |
| `addons/top_down/assets/images/props/prop_bones.png` | 14 x 10 | bones prop |
| `addons/top_down/assets/images/props/prop_torch.png` | 8 x 18 | torch prop (carries the light) |
| `addons/top_down/assets/images/props/decal_crack_0.png` | 16 x 10 | floor crack decal variant 0 |
| `addons/top_down/assets/images/props/decal_crack_1.png` | 12 x 10 | floor crack decal variant 1 |
| `addons/top_down/assets/images/props/decal_stain_0.png` | 14 x 10 | floor stain decal |
| `addons/top_down/assets/images/misc/door_hint_strip2.png` | 16 x 8 (2 frames) | door approach chevron |

Regenerating them (byte-identical, deterministic):

```
python tools/gen_w6_assets.py
```

No audio, font, or model files were added in this pass.
