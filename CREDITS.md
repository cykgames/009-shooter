# Asset credits

Upstream engine/template and pre-existing art credits live in
[README.md](README.md#credits) (Godot-GameTemplate by nezvers, MIT).
`addons/top_down/assets/**` and `addons/great_games_library/**` come from that
template, **except** the two sets listed under "Third-party media" below, which
upstream bundles but did not author.

This file tracks **third-party or newly added media** so every file in the repo
has a licence trail.

## Third-party media (bundled by the upstream template, not authored by it)

| Set | Files | Author | Licence | Trail |
|-----|-------|--------|---------|-------|
| `addons/top_down/assets/images/kenney_input_prompt/**` | 641 PNGs | Kenney (www.kenney.nl), "Input Prompts 1.1b", 2024-06-26 | CC0 1.0 — https://creativecommons.org/publicdomain/zero/1.0/ | `addons/top_down/assets/images/kenney_input_prompt/License.txt` (self-declared) |

Only ~161 of those PNGs are referenced (by
`addons/top_down/resources/ControlTextureResource/gamepad_textures_*.tres`,
`keyboard_textures.tres`, `scenes/ui/binding_button.tscn` and
`scenes/ui/screens/control_rebinding.tscn`); the rest ship because the export
preset uses `export_filter="all_resources"`. CC0 carries no attribution
requirement, so this is a trail entry, not a legal obligation.

## Modified upstream (MIT) files

Files taken from nezvers/Godot-GameTemplate that this repository has changed —
re-syncing upstream will overwrite them:

- `addons/great_games_library/resources/InstanceResource/InstanceResource.gd`
  — pool reuse counters (`pool_hits` / `pool_misses`) and the acquire-after-add
  parenting path used by the VFX budget.
- `addons/top_down/scripts/ui/game_screen/HealthPanel.gd` — tween-free bar chase.

## W6 polish pack (2026-12-15, revised 2026-12-16) — CC0

Every file below was **generated procedurally in this repository** by
[`tools/gen_w6_assets.py`](tools/gen_w6_assets.py). Every pixel is drawn by that
script — no third-party *image data* was copied in and nothing was downloaded —
but the script is **not** stdlib-only: it rasterises through
[Pillow](https://pillow.readthedocs.io/) (`from PIL import Image`), HPND/MIT-style
licence, pinned in [`requirements.txt`](requirements.txt) as `Pillow>=11,<14`.
The output is deterministic for a given Pillow major line (verified byte-identical
under 13.0.0); zlib/IDAT output is not guaranteed stable across majors, so the
pin is part of the recipe.

The assets are released under **CC0 1.0 Universal (Public Domain)** —
https://creativecommons.org/publicdomain/zero/1.0/ — and no external source URL
applies because nothing was downloaded. All thumbnails are far below the 512 px
cap (largest is 96 x 96).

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
| `addons/top_down/assets/images/tilesets/floor_detail_w6.png` | 128 x 32 (4 tiles) | floor detail tiles (source 2 of `tileset_isometric_floors.tres`) |

Legibility is asserted by the generator itself, not by eye. Each decal and each
detail tile is composited over the measured floor colour and must clear a 3:1
mean WCAG contrast ratio, and each detail tile must repaint enough of its cell
to read:

```
decal_crack_0     mean 3.19:1 over 53 px (33% coverage)
decal_crack_1     mean 3.20:1 over 39 px (32% coverage)
decal_stain_0     mean 3.55:1 over 71 px (51% coverage)
floor_detail tile 0  mean 3.28:1 over 115 px
floor_detail tile 1  mean 3.39:1 over  94 px
floor_detail tile 2  mean 3.18:1 over  84 px
floor_detail tile 3  mean 3.35:1 over  89 px
```

The first revision of this pack shipped decals at 1.29-1.58:1 and detail tiles
that changed 16-21 of 1024 pixels; both were invisible on the floor they marked,
which is why the numbers are now part of the generator.

Regenerating them (deterministic):

```
python -m pip install -r requirements.txt
python tools/gen_w6_assets.py
```

No audio, font, or model files were added in this pass.

## Audio assets (top_down template, author nezvers)

009-shooter ships **real** audio — it never had GDScript-synthesised sound, so
the 2026-12-19 audio pass **retained** these files rather than replacing them.
All audio lives under the top_down template and was made by the template author
(nezvers); per the upstream README these assets are "free to modify and use in
commercial products" and may not be sold as your own creation. The template
itself is MIT (see [LICENSE](LICENSE)). No audio was downloaded for this pass —
the files below were already present and are kept as-is.

### BGM (3 tracks, mode-differentiated)

| File | Role | Author | Licence / trail |
|------|------|--------|-----------------|
| `addons/top_down/assets/music/Lost Hope.ogg` | title screen | nezvers (top_down template) | free for commercial use per upstream README; template MIT |
| `addons/top_down/assets/music/Deeper Into the Dungeon.ogg` | gameplay | nezvers (top_down template) | free for commercial use per upstream README; template MIT |
| `addons/top_down/assets/music/Inevitable Demise.ogg` | game over | nezvers (top_down template) | free for commercial use per upstream README; template MIT |

The `Music` autoload (`addons/top_down/scenes/autoloads/music.tscn`) maps these
three tracks to the `title` / `game` / `game_over` states, so the music changes
with game mode.

### SFX (18 files)

`addons/top_down/assets/sounds/*.wav` — `button_pressed`, `damage_0`, `jump_1`,
`kill_0`, `kill_1`, `menu_back`, `misc_0`, `pickup_1`..`pickup_6`, `shoot_1`,
`shoot_4`, `slime_throw_1`, `split_1`, `stomp_1`. Same author and licence as the
BGM above (nezvers / top_down template, free for commercial use). Played through
the `SoundManager` autoload on the `Sounds` bus.
