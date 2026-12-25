# 009-shooter Campaign Design Tables

**Status:** W4 deliverable — design reference only. All numbers derived from
`scripts/campaign/LevelConfig.gd` (authoritative). If LevelConfig.gd changes,
regenerate this table.

---

## 1. Full 100-level table

Formulas (from `LevelConfig.build()`):

- `theme_id = (lv-1)//12 % 8` → themes cycle every 12 levels; levels 97–100 wrap back to theme 0 (basement).
- `wave_count = clamp(3 + (lv-1)//8, 3, 8)` — total waves **including** the boss wave on boss levels (boss levels run `wave_count-1` normal waves + 1 boss wave).
- Boss every 10 levels: L10–20 `big_jelly`, L30–40 `jelly_king`, L50–60 `toxic_jelly`, L70–80 `void_jelly`, L90 `toxic_jelly` (fast variant), L100 `void_jelly` (final).
- `hp_scale = 1 + (lv-1)*0.06`, `speed_scale = 1 + (lv-1)*0.008`, `damage_scale = 1 + (lv-1)*0.03`, `drop_chance = clamp(0.30 + lv*0.002, 0.30, 0.50)`.
- `room = (22 + (lv*3)%4*3) x (16 + (lv*5)%3*3)` tiles; `obstacle_density = 0.10 + fmod(lv*0.37, 0.12)`.
- Enemy mix abbreviations: **Z**=zombie, **S**=slime, **C**=crawler, **R**=runner, **P**=spitter, **B**=brute, **E**=exploder. Pool unlocks: L1 ZS, L5 +C, L11 +R, L21 +P, L31 +B, L41 +E. Every normal wave spawns the full pool, `count = clamp(clamp(4+lv/2, 4, 14) + wave_index, 4, 16)` enemies.

| level | theme_id | theme | waves | mix | boss | hp_scale | speed_scale | damage_scale | drop_chance | room (tiles) | obstacle_density |
|------:|---------:|-------|------:|-----|------|---------:|------------:|-------------:|------------:|-------------:|-----------------:|
| 1 | 0 | basement | 3 | ZS | - | 1.00 | 1.000 | 1.00 | 0.302 | 31x22 | 0.110 |
| 2 | 0 | basement | 3 | ZS | - | 1.06 | 1.008 | 1.03 | 0.304 | 28x19 | 0.120 |
| 3 | 0 | basement | 3 | ZS | - | 1.12 | 1.016 | 1.06 | 0.306 | 25x16 | 0.130 |
| 4 | 0 | basement | 3 | ZS | - | 1.18 | 1.024 | 1.09 | 0.308 | 22x22 | 0.140 |
| 5 | 0 | basement | 3 | ZSC | - | 1.24 | 1.032 | 1.12 | 0.310 | 31x19 | 0.150 |
| 6 | 0 | basement | 3 | ZSC | - | 1.30 | 1.040 | 1.15 | 0.312 | 28x16 | 0.160 |
| 7 | 0 | basement | 3 | ZSC | - | 1.36 | 1.048 | 1.18 | 0.314 | 25x22 | 0.170 |
| 8 | 0 | basement | 3 | ZSC | - | 1.42 | 1.056 | 1.21 | 0.316 | 22x19 | 0.180 |
| 9 | 0 | basement | 4 | ZSC | - | 1.48 | 1.064 | 1.24 | 0.318 | 31x16 | 0.190 |
| 10 | 0 | basement | 4 | ZSC | big_jelly | 1.54 | 1.072 | 1.27 | 0.320 | 28x22 | 0.200 |
| 11 | 0 | basement | 4 | ZSCR | - | 1.60 | 1.080 | 1.30 | 0.322 | 25x19 | 0.210 |
| 12 | 0 | basement | 4 | ZSCR | - | 1.66 | 1.088 | 1.33 | 0.324 | 22x16 | 0.220 |
| 13 | 1 | sewer | 4 | ZSCR | - | 1.72 | 1.096 | 1.36 | 0.326 | 31x22 | 0.110 |
| 14 | 1 | sewer | 4 | ZSCR | - | 1.78 | 1.104 | 1.39 | 0.328 | 28x19 | 0.120 |
| 15 | 1 | sewer | 4 | ZSCR | - | 1.84 | 1.112 | 1.42 | 0.330 | 25x16 | 0.130 |
| 16 | 1 | sewer | 4 | ZSCR | - | 1.90 | 1.120 | 1.45 | 0.332 | 22x22 | 0.140 |
| 17 | 1 | sewer | 5 | ZSCR | - | 1.96 | 1.128 | 1.48 | 0.334 | 31x19 | 0.150 |
| 18 | 1 | sewer | 5 | ZSCR | - | 2.02 | 1.136 | 1.51 | 0.336 | 28x16 | 0.160 |
| 19 | 1 | sewer | 5 | ZSCR | - | 2.08 | 1.144 | 1.54 | 0.338 | 25x22 | 0.170 |
| 20 | 1 | sewer | 5 | ZSCR | big_jelly | 2.14 | 1.152 | 1.57 | 0.340 | 22x19 | 0.180 |
| 21 | 1 | sewer | 5 | ZSCRP | - | 2.20 | 1.160 | 1.60 | 0.342 | 31x16 | 0.190 |
| 22 | 1 | sewer | 5 | ZSCRP | - | 2.26 | 1.168 | 1.63 | 0.344 | 28x22 | 0.200 |
| 23 | 1 | sewer | 5 | ZSCRP | - | 2.32 | 1.176 | 1.66 | 0.346 | 25x19 | 0.210 |
| 24 | 1 | sewer | 5 | ZSCRP | - | 2.38 | 1.184 | 1.69 | 0.348 | 22x16 | 0.220 |
| 25 | 2 | cemetery | 6 | ZSCRP | - | 2.44 | 1.192 | 1.72 | 0.350 | 31x22 | 0.110 |
| 26 | 2 | cemetery | 6 | ZSCRP | - | 2.50 | 1.200 | 1.75 | 0.352 | 28x19 | 0.120 |
| 27 | 2 | cemetery | 6 | ZSCRP | - | 2.56 | 1.208 | 1.78 | 0.354 | 25x16 | 0.130 |
| 28 | 2 | cemetery | 6 | ZSCRP | - | 2.62 | 1.216 | 1.81 | 0.356 | 22x22 | 0.140 |
| 29 | 2 | cemetery | 6 | ZSCRP | - | 2.68 | 1.224 | 1.84 | 0.358 | 31x19 | 0.150 |
| 30 | 2 | cemetery | 6 | ZSCRP | jelly_king | 2.74 | 1.232 | 1.87 | 0.360 | 28x16 | 0.160 |
| 31 | 2 | cemetery | 6 | ZSCRPB | - | 2.80 | 1.240 | 1.90 | 0.362 | 25x22 | 0.170 |
| 32 | 2 | cemetery | 6 | ZSCRPB | - | 2.86 | 1.248 | 1.93 | 0.364 | 22x19 | 0.180 |
| 33 | 2 | cemetery | 7 | ZSCRPB | - | 2.92 | 1.256 | 1.96 | 0.366 | 31x16 | 0.190 |
| 34 | 2 | cemetery | 7 | ZSCRPB | - | 2.98 | 1.264 | 1.99 | 0.368 | 28x22 | 0.200 |
| 35 | 2 | cemetery | 7 | ZSCRPB | - | 3.04 | 1.272 | 2.02 | 0.370 | 25x19 | 0.210 |
| 36 | 2 | cemetery | 7 | ZSCRPB | - | 3.10 | 1.280 | 2.05 | 0.372 | 22x16 | 0.100 |
| 37 | 3 | lab | 7 | ZSCRPB | - | 3.16 | 1.288 | 2.08 | 0.374 | 31x22 | 0.110 |
| 38 | 3 | lab | 7 | ZSCRPB | - | 3.22 | 1.296 | 2.11 | 0.376 | 28x19 | 0.120 |
| 39 | 3 | lab | 7 | ZSCRPB | - | 3.28 | 1.304 | 2.14 | 0.378 | 25x16 | 0.130 |
| 40 | 3 | lab | 7 | ZSCRPB | jelly_king | 3.34 | 1.312 | 2.17 | 0.380 | 22x22 | 0.140 |
| 41 | 3 | lab | 8 | ZSCRPBE | - | 3.40 | 1.320 | 2.20 | 0.382 | 31x19 | 0.150 |
| 42 | 3 | lab | 8 | ZSCRPBE | - | 3.46 | 1.328 | 2.23 | 0.384 | 28x16 | 0.160 |
| 43 | 3 | lab | 8 | ZSCRPBE | - | 3.52 | 1.336 | 2.26 | 0.386 | 25x22 | 0.170 |
| 44 | 3 | lab | 8 | ZSCRPBE | - | 3.58 | 1.344 | 2.29 | 0.388 | 22x19 | 0.180 |
| 45 | 3 | lab | 8 | ZSCRPBE | - | 3.64 | 1.352 | 2.32 | 0.390 | 31x16 | 0.190 |
| 46 | 3 | lab | 8 | ZSCRPBE | - | 3.70 | 1.360 | 2.35 | 0.392 | 28x22 | 0.200 |
| 47 | 3 | lab | 8 | ZSCRPBE | - | 3.76 | 1.368 | 2.38 | 0.394 | 25x19 | 0.210 |
| 48 | 3 | lab | 8 | ZSCRPBE | - | 3.82 | 1.376 | 2.41 | 0.396 | 22x16 | 0.220 |
| 49 | 4 | factory | 8 | ZSCRPBE | - | 3.88 | 1.384 | 2.44 | 0.398 | 31x22 | 0.110 |
| 50 | 4 | factory | 8 | ZSCRPBE | toxic_jelly | 3.94 | 1.392 | 2.47 | 0.400 | 28x19 | 0.120 |
| 51 | 4 | factory | 8 | ZSCRPBE | - | 4.00 | 1.400 | 2.50 | 0.402 | 25x16 | 0.130 |
| 52 | 4 | factory | 8 | ZSCRPBE | - | 4.06 | 1.408 | 2.53 | 0.404 | 22x22 | 0.140 |
| 53 | 4 | factory | 8 | ZSCRPBE | - | 4.12 | 1.416 | 2.56 | 0.406 | 31x19 | 0.150 |
| 54 | 4 | factory | 8 | ZSCRPBE | - | 4.18 | 1.424 | 2.59 | 0.408 | 28x16 | 0.160 |
| 55 | 4 | factory | 8 | ZSCRPBE | - | 4.24 | 1.432 | 2.62 | 0.410 | 25x22 | 0.170 |
| 56 | 4 | factory | 8 | ZSCRPBE | - | 4.30 | 1.440 | 2.65 | 0.412 | 22x19 | 0.180 |
| 57 | 4 | factory | 8 | ZSCRPBE | - | 4.36 | 1.448 | 2.68 | 0.414 | 31x16 | 0.190 |
| 58 | 4 | factory | 8 | ZSCRPBE | - | 4.42 | 1.456 | 2.71 | 0.416 | 28x22 | 0.200 |
| 59 | 4 | factory | 8 | ZSCRPBE | - | 4.48 | 1.464 | 2.74 | 0.418 | 25x19 | 0.210 |
| 60 | 4 | factory | 8 | ZSCRPBE | toxic_jelly | 4.54 | 1.472 | 2.77 | 0.420 | 22x16 | 0.100 |
| 61 | 5 | rooftop | 8 | ZSCRPBE | - | 4.60 | 1.480 | 2.80 | 0.422 | 31x22 | 0.110 |
| 62 | 5 | rooftop | 8 | ZSCRPBE | - | 4.66 | 1.488 | 2.83 | 0.424 | 28x19 | 0.120 |
| 63 | 5 | rooftop | 8 | ZSCRPBE | - | 4.72 | 1.496 | 2.86 | 0.426 | 25x16 | 0.130 |
| 64 | 5 | rooftop | 8 | ZSCRPBE | - | 4.78 | 1.504 | 2.89 | 0.428 | 22x22 | 0.140 |
| 65 | 5 | rooftop | 8 | ZSCRPBE | - | 4.84 | 1.512 | 2.92 | 0.430 | 31x19 | 0.150 |
| 66 | 5 | rooftop | 8 | ZSCRPBE | - | 4.90 | 1.520 | 2.95 | 0.432 | 28x16 | 0.160 |
| 67 | 5 | rooftop | 8 | ZSCRPBE | - | 4.96 | 1.528 | 2.98 | 0.434 | 25x22 | 0.170 |
| 68 | 5 | rooftop | 8 | ZSCRPBE | - | 5.02 | 1.536 | 3.01 | 0.436 | 22x19 | 0.180 |
| 69 | 5 | rooftop | 8 | ZSCRPBE | - | 5.08 | 1.544 | 3.04 | 0.438 | 31x16 | 0.190 |
| 70 | 5 | rooftop | 8 | ZSCRPBE | void_jelly | 5.14 | 1.552 | 3.07 | 0.440 | 28x22 | 0.200 |
| 71 | 5 | rooftop | 8 | ZSCRPBE | - | 5.20 | 1.560 | 3.10 | 0.442 | 25x19 | 0.210 |
| 72 | 5 | rooftop | 8 | ZSCRPBE | - | 5.26 | 1.568 | 3.13 | 0.444 | 22x16 | 0.100 |
| 73 | 6 | hell | 8 | ZSCRPBE | - | 5.32 | 1.576 | 3.16 | 0.446 | 31x22 | 0.110 |
| 74 | 6 | hell | 8 | ZSCRPBE | - | 5.38 | 1.584 | 3.19 | 0.448 | 28x19 | 0.120 |
| 75 | 6 | hell | 8 | ZSCRPBE | - | 5.44 | 1.592 | 3.22 | 0.450 | 25x16 | 0.130 |
| 76 | 6 | hell | 8 | ZSCRPBE | - | 5.50 | 1.600 | 3.25 | 0.452 | 22x22 | 0.140 |
| 77 | 6 | hell | 8 | ZSCRPBE | - | 5.56 | 1.608 | 3.28 | 0.454 | 31x19 | 0.150 |
| 78 | 6 | hell | 8 | ZSCRPBE | - | 5.62 | 1.616 | 3.31 | 0.456 | 28x16 | 0.160 |
| 79 | 6 | hell | 8 | ZSCRPBE | - | 5.68 | 1.624 | 3.34 | 0.458 | 25x22 | 0.170 |
| 80 | 6 | hell | 8 | ZSCRPBE | void_jelly | 5.74 | 1.632 | 3.37 | 0.460 | 22x19 | 0.180 |
| 81 | 6 | hell | 8 | ZSCRPBE | - | 5.80 | 1.640 | 3.40 | 0.462 | 31x16 | 0.190 |
| 82 | 6 | hell | 8 | ZSCRPBE | - | 5.86 | 1.648 | 3.43 | 0.464 | 28x22 | 0.200 |
| 83 | 6 | hell | 8 | ZSCRPBE | - | 5.92 | 1.656 | 3.46 | 0.466 | 25x19 | 0.210 |
| 84 | 6 | hell | 8 | ZSCRPBE | - | 5.98 | 1.664 | 3.49 | 0.468 | 22x16 | 0.220 |
| 85 | 7 | void | 8 | ZSCRPBE | - | 6.04 | 1.672 | 3.52 | 0.470 | 31x22 | 0.110 |
| 86 | 7 | void | 8 | ZSCRPBE | - | 6.10 | 1.680 | 3.55 | 0.472 | 28x19 | 0.120 |
| 87 | 7 | void | 8 | ZSCRPBE | - | 6.16 | 1.688 | 3.58 | 0.474 | 25x16 | 0.130 |
| 88 | 7 | void | 8 | ZSCRPBE | - | 6.22 | 1.696 | 3.61 | 0.476 | 22x22 | 0.140 |
| 89 | 7 | void | 8 | ZSCRPBE | - | 6.28 | 1.704 | 3.64 | 0.478 | 31x19 | 0.150 |
| 90 | 7 | void | 8 | ZSCRPBE | toxic_jelly | 6.34 | 1.712 | 3.67 | 0.480 | 28x16 | 0.160 |
| 91 | 7 | void | 8 | ZSCRPBE | - | 6.40 | 1.720 | 3.70 | 0.482 | 25x22 | 0.170 |
| 92 | 7 | void | 8 | ZSCRPBE | - | 6.46 | 1.728 | 3.73 | 0.484 | 22x19 | 0.180 |
| 93 | 7 | void | 8 | ZSCRPBE | - | 6.52 | 1.736 | 3.76 | 0.486 | 31x16 | 0.190 |
| 94 | 7 | void | 8 | ZSCRPBE | - | 6.58 | 1.744 | 3.79 | 0.488 | 28x22 | 0.200 |
| 95 | 7 | void | 8 | ZSCRPBE | - | 6.64 | 1.752 | 3.82 | 0.490 | 25x19 | 0.210 |
| 96 | 7 | void | 8 | ZSCRPBE | - | 6.70 | 1.760 | 3.85 | 0.492 | 22x16 | 0.220 |
| 97 | 0 | basement | 8 | ZSCRPBE | - | 6.76 | 1.768 | 3.88 | 0.494 | 31x22 | 0.110 |
| 98 | 0 | basement | 8 | ZSCRPBE | - | 6.82 | 1.776 | 3.91 | 0.496 | 28x19 | 0.120 |
| 99 | 0 | basement | 8 | ZSCRPBE | - | 6.88 | 1.784 | 3.94 | 0.498 | 25x16 | 0.130 |
| 100 | 0 | basement | 8 | ZSCRPBE | void_jelly | 6.94 | 1.792 | 3.97 | 0.500 | 22x22 | 0.140 |

---

## 2. Enemy design notes (for W1 sprite work)

All regular enemies are 16x16 pixel-art strips (idle 2 frames, walk 6 frames),
transparent background, nearest filtering. Colour language must read at a
glance against the 8 theme tints — keep enemy hues saturated and distinct from
floor tints.

### Regular enemies

| type | silhouette | colour language | behaviour tell | threat role |
|------|-----------|-----------------|----------------|-------------|
| **zombie** (existing) | Upright humanoid, slouched shoulders, arms forward | Desaturated grey-green flesh, dark torn clothes | Slow steady shamble; wind-up pause before slash | Baseline chip damage; fills the screen, teaches spacing |
| **slime** (existing) | Round blob, low dome, no limbs | Translucent green with lighter highlight blob | Squash-and-stretch hop cycle | Zone control; on death splits into 2 slime_small — killing carelessly is punished |
| **slime_small** (existing) | Half-size blob, simpler shading | Same green, brighter/more saturated than parent | Erratic quick hops | Swarm pressure; dies in one hit, rewards clean AoE |
| **crawler** (existing, L5) | Low crawling quadruped pose, elongated body | Brown-grey, dirt/moss tones | Skittering darting gait, sudden lunges | Early pressure spike; fast low target that punishes slow aim |
| **runner** (L11) | Lean sprinting humanoid, forward-leaning, thin | Green-yellow tint on zombie strip, visibly faster animation cadence | Sprint bursts, overshoots then snaps back | Speed assassin; forces target priority changes, punishes tunnel vision |
| **spitter** (L21) | Hooded humanoid, hunched, no visible arms (hidden under hood) | Purple tint on slime strip; hood rim highlighted | Holds 48–96px range, strafes; visible "inflate" tell ~0.4s before projectile | Ranged harass; creates crossfire with melee chasers, must be killed first |
| **brute** (L31) | Bulky oversized crawler/humanoid, massive shoulders, tiny head | Red-brown, darker outline, 1.5–2x sprite scale | Slow deliberate steps, screen-shake footfalls; knockback-resistant | Mobile wall; soaks DPS, high contact damage, blocks corridors |
| **exploder** (L41) | Small round body like slime_small but inflated, visible inner glow | Orange tint, pulsing brightness synced to a "fuse" rhythm | Reckless fast charge with no self-preservation; glow pulses faster when close | Area denial; death explosion (r≈28, dmg 15 after 0.3s fuse) punishes killing it in crowds |

### Bosses (scaled copies of `boss_big_jelly.tscn`)

| type | levels | silhouette | colour language | behaviour tell | threat role |
|------|--------|-----------|-----------------|----------------|-------------|
| **big_jelly** | L10–20 | Giant slime dome, 3–4x player height, visible core | Base green, bright core | Slow hop-chase, occasional slam; spawns slimes | Tutorial boss: teaches boss HP bar, kiting, add management |
| **jelly_king** | L30–40 | Same dome but crowned/ridged, larger, more saturated | Deep green + gold crown highlight | Faster chase, spawns more slimes, adds a lunge | DPS check + add control; escalation of big_jelly |
| **toxic_jelly** | L50–60, L90 | Dome with dripping bulges, bubbling surface | Acid green-yellow, darker speckles | Faster projectiles, higher projectile damage; bubbles pop before shots | Ranged boss fight; forces cover usage (obstacle density matters) |
| **void_jelly** | L70–80, L100 | Dome with unstable edges, floating shards orbiting | Magenta/violet, black core, starfield speckles | Teleports near player periodically (JumpMove), ranged + melee mix | Final-tier: teleport punishes static positioning; L100 is the campaign climax — most saturated magenta, strongest VFX |

**Sprite-worker guidance:** the four jellies should share one base dome shape
with palette + accessory deltas (crown / bubbles / shards) so they read as a
family. Regular enemies should read by silhouette alone in greyscale — if two
types look identical when desaturated, push the silhouette further apart.

---

## 3. Object/prop design notes per theme (for W2)

Props are visual-only (no collision), 16x16 or 32x32 pixel art, transparent
background, each with a shadow sprite; torch-type props may carry a
PointLight2D. 2–3 props per theme, matching `ThemeConfig` tints:

| theme_id | theme | tint / mood | prop ideas |
|---------:|-------|-------------|------------|
| 0 | basement | purple-grey, warm light | Cracked pillar, stacked crates, wall torch (PointLight2D) |
| 1 | sewer | green, sickly | Sewer grate (floor decal-style), mossy pipe segment, dripping slime bucket |
| 2 | cemetery | cold blue-grey, pale moon | Stone cross, leaning headstone, bone pile |
| 3 | lab | cyan-white, clinical | Glowing canister (PointLight2D), specimen console, floor vent grate |
| 4 | factory | orange-rust, amber | Rusty barrel, gear assembly, warning-stripe crate stack |
| 5 | rooftop | night blue, open sky | AC/vent unit, antenna mast, water tower legs (small base) |
| 6 | hell | red, lava glow | Brazier with flame (PointLight2D), cracked obsidian spike, skull totem |
| 7 | void | dark magenta, violet | Floating void crystal (PointLight2D), rune monolith, star-shard cluster |

Rules of thumb: props sit on the floor plane (y-sort), never block sightlines
to the player at 480x270, and each theme's props should reuse one shared
palette (3–5 colours) so a room reads as one biome. Light-emitting props
(torch/canister/brazier/crystal) give each theme a distinct light signature
matching its ThemeConfig `light_color`.

---

## 4. Variation discussion — why no two consecutive levels feel the same

Five independent structural axes vary between levels; consecutive levels differ
on **all** of them simultaneously:

1. **Layout seed** — `room_seed = lv*7919 + 13`. 7919 is prime and larger than
   any room dimension, so consecutive seeds are maximally uncorrelated: the
   obstacle placement RNG produces a completely different layout every level.
   No two levels ever share a room topology.
2. **Room size** — width cycles `22/25/28/31` (period 4 in lv), height cycles
   `16/19/22` (period 3). Combined period is 12, so the size *pattern* repeats
   only every 12 levels — exactly one theme block — and within a block every
   level has a different (w,h) pair except none repeat consecutively. Room
   area ranges from 352 to 682 tiles (~2x), changing kiting room and fight
   pacing.
3. **Obstacle density** — `0.10 + fmod(lv*0.37, 0.12)` sweeps 0.10→0.22 with
   an irrational-ish step (0.37 mod 0.12), so density jumps unpredictably
   level to level rather than monotonically. A level can be dense-maze or open
   arena regardless of its neighbours, changing cover availability (which also
   modulates how dangerous spitters/toxic_jelly projectiles are).
4. **Enemy mix & wave load** — the pool grows at L5/11/21/31/41 (2→7 types),
   `wave_count` grows 3→8 (every 8 levels), and per-wave count grows
   `clamp(4+lv/2,4,14)+w` capped at 16. Between unlock milestones the mix is
   constant, but axes 1–3 still differentiate; at milestones the *composition*
   changes outright (new behaviour to learn: ranged spitter at L21, tanky brute
   at L31, suicide exploder at L41).
5. **Boss schedule & scaling** — every 10th level swaps the entire finale for a
   different boss family (big_jelly → jelly_king → toxic_jelly → void_jelly →
   toxic_jelly-fast → void_jelly-final), and continuous hp/speed/damage scales
   (×6.94 / ×1.80 / ×3.97 at L100) make even repeat-structure levels feel
   escalating. Theme changes at L13/25/37/49/61/73/85 repaint the whole room.

One deliberate quirk: `theme_id` wraps at L97–100 back to **basement** — the
final boss (void_jelly, L100) fights in the game's original look. Treat this
as a feature ("return to the beginning for the final stand"); if the parent
wants void visuals for the finale, change the modulo, not the table.

---

## 5. Star rating rules

Parent's rule is adopted unchanged — it is simple, legible, and already
communicates itself on the LevelClear screen:

- ★★★ — level cleared with **no life lost**
- ★★☆ — level cleared with **exactly one life lost**
- ★☆☆ — level cleared (2+ lives lost)

Considered and rejected refinements: time-based bonus stars (punishes
learning layouts, conflicts with replay-for-stars), no-damage-taken stars
(too strict with exploders/spitters at range), and score-threshold stars
(duplicates the existing score display). If a refinement is ever wanted, the
cheapest one is a cosmetic "PERFECT" badge on 3-star clears — no rule change.
