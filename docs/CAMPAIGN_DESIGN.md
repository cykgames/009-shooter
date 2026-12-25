# 009-shooter Campaign Design & Worker Contracts

**Status:** living document — parent agent (cyk) owns this file.
**Goal:** turn the 2-room arena shooter into a 100-level campaign with
health/lives mechanics, level-clear flow, richer enemies and scenes.

---

## 1. Architecture overview

```
Title ──> LevelSelect (100 levels) ──> CampaignRoom (procedural, per level)
                                            │
            waves cleared ──> ExitDoor opens ──> LevelClear (stars) ──> next
                                            │
            player dies ──> lives > 0 ? respawn at entrance : CampaignGameOver
```

- **Campaign** (autoload, `scripts/campaign/Campaign.gd`): persistent progress
  (unlocked level, lives, stars, best scores), JSON save at `user://campaign_save.json`.
- **LevelConfig** (`scripts/campaign/LevelConfig.gd`): deterministic
  `build(level) -> LevelConfig` — theme, room seed/size, obstacle density,
  wave composition, enemy scaling, boss schedule.
- **ThemeConfig** (`scripts/campaign/ThemeConfig.gd`): per-theme visual
  resource (tints, lights, props). 8 themes, `theme_id = (level-1)//12 % 8`.
- **LevelRoomBuilder** (parent builds, `scripts/campaign/LevelRoomBuilder.gd`):
  constructs the room Node2D at runtime from a LevelConfig — floor/obstacle
  TileMapLayers, spawn points, ArenaEntry, ExitDoor, EnemyManager with a
  generated SpawnQueueResource, theme application, RoomDecorator props.
- **CampaignFlow** (parent builds, `scripts/campaign/CampaignFlow.gd`):
  room controller — wave-clear detection, door opening, death/respawn,
  level-clear, score/stars.
- **CampaignHud / LevelSelect / LevelClear / CampaignGameOver** (W3):
  new UI scenes, all under `scenes/ui/` + `scripts/ui/campaign/`.

### Key existing systems reused (do NOT modify)
- `actor.tscn` + `ResourceNode` (health/stats/damage/input) — enemy base.
- `enemy_ai.tscn` (TileNavigationGetter + TargetDirection + BotInput).
- `EnemyManager/EnemyWaveManager/EnemySpawner/DropManager` — wave spawning.
  Waves are `SpawnQueueResource { waves: Array[SpawnWaveList] }`, each
  `SpawnWaveList { is_boss, count, instance_list: Array[InstanceResource] }`.
- `InstanceResource.instance(callback)` — pooled spawning; enemies get
  `parent_reference_resource = ysort_reference.tres`.
- `ArenaEntry` (ArenaStarter) — fight_mode starts when player enters area.
- `RoomDecorator` — deterministic prop/floor-detail placement (theme_id+seed).
- `TileNavigationSetter` (floor) + `TileAstargridObstacle` (obstacle layer,
  baked into `obstacle_layer.tscn`) — A* navigation.
- Global arena resources (shared singletons, one room active at a time):
  `fight_mode_resource`, `wave_number_resource`, `remaining_wave_count_resource`,
  `enemy_count_resource`, `spawn_point_resource`, `obstacle_astargrid_resource`.

---

## 2. File ownership map (HARD RULE — no cross-ownership edits)

| Worker | Owns (create only) |
|--------|--------------------|
| **parent (cyk)** | `scripts/campaign/*`, `scenes/campaign/*`, `project.godot` (autoload), `addons/top_down/scenes/ui/screens/title.tscn` (campaign button), `tools/test_campaign*`, `docs/CAMPAIGN_DESIGN.md` |
| **W1 enemies** | `addons/top_down/scenes/actors/{runner,brute,spitter,exploder,jelly_king,toxic_jelly,void_jelly}.tscn`, `addons/top_down/scripts/actor/bots/{runner,brute,spitter,exploder,jelly_king,toxic_jelly,void_jelly}*.gd`, `addons/top_down/resources/ActorStatsResource/{runner,brute,spitter,exploder,jelly_king,toxic_jelly,void_jelly}_stats.tres`, `addons/top_down/resources/InstanceResources/actors/{runner,brute,spitter,exploder,jelly_king,toxic_jelly,void_jelly}_instance_resource.tres`, `tools/gen_enemy_sprites.py`, `addons/top_down/assets/images/characters/enemies/*` |
| **W2 themes** | `tools/gen_themes.py`, `addons/top_down/resources/themes/*`, `addons/top_down/scenes/props/themes/*`, `addons/top_down/assets/images/props/themes/*` |
| **W3 UI** | `scenes/ui/campaign_hud.tscn`, `scripts/ui/campaign/campaign_hud.gd`, `scenes/ui/screens/level_select.tscn`, `scripts/ui/campaign/level_select.gd`, `scenes/ui/screens/level_clear.tscn`, `scripts/ui/campaign/level_clear.gd`, `scenes/ui/screens/campaign_game_over.tscn`, `scripts/ui/campaign/campaign_game_over.gd` |
| **W4 design** | `docs/CAMPAIGN_TABLES.md` only |
| **W5 balance** | `tools/balance_sim.py`, `docs/BALANCE_REPORT.md` only |

**Nobody else edits these. Parent integrates everything afterwards.**

---

## 3. W1 — Enemy roster contract

Create 4 new regular enemies + 3 new bosses. Each regular enemy scene MUST
follow `zombie.tscn` structure (instance of `actor.tscn`):

- Root: instance of `res://addons/top_down/scenes/actors/actor.tscn`,
  `collision_layer = 4`, `collision_mask = 5`.
- `ResourceNode` with sub-resources: `health` (HealthResource), `stats`
  (ActorStatsResource: acceleration, max_speed), `damage` (DamageResource),
  `input` (InputResource), `dash`/`hole` (BoolResource) — copy zombie.tscn.
- `Sprite2D` with a 16x16 pixel-art strip texture (generate tinted variants
  of existing strips with PIL via `tools/gen_enemy_sprites.py`; nearest
  filtering, keep the existing animation frame layout).
- `enemy_ai.tscn` instance for AI (melee chasers).
- Attack: melee enemies reuse `zombie_attack.tscn`-style slash; spitter gets
  a ranged attack (see below).
- `ActiveEnemy` node (listen_node=ActorDamage, signal `actor_died`).
- `PoolNode` (animation_player_list + listen_node=ActorDamage/actor_died).
- `CriticalDamageReplace` only if the enemy splits (none of the new ones do,
  except optionally exploder — keep it simple: no split).

### New enemies (stats are baseline; LevelConfig scales hp/speed/damage)

| type | scene | sprite | behaviour | baseline stats |
|------|-------|--------|-----------|----------------|
| runner | runner.tscn | tinted zombie strip (fast, lean, green-yellow) | chases, speed 1.6x zombie, HP 0.6x | accel 140, max_speed 64 |
| brute | brute.tscn | scaled-up crawler strip (bulky, red-brown) | slow tank, HP 3x, high contact damage, knockback resist | accel 70, max_speed 28 |
| spitter | spitter.tscn | tinted slime strip (purple, hooded) | keeps distance 48-96px, fires projectile every ~2s, projectile speed ~90, damage 8 | accel 90, max_speed 36 |
| exploder | exploder.tscn | tinted slime_small strip (orange, pulsing) | chases fast, on death (actor_died) spawns explosion Area2D (radius ~28, damage 15) after 0.3s fuse; reuse explosion VFX | accel 120, max_speed 56 |

### New bosses (instance/copy of `boss_big_jelly.tscn`, scaled)

| type | scene | tier | changes |
|------|-------|------|---------|
| jelly_king | jelly_king.tscn | L30-40 | HP 2.5x big_jelly, faster chase, spawns more slimes |
| toxic_jelly | toxic_jelly.tscn | L50-60, L90 | faster projectiles, higher projectile damage, green tint |
| void_jelly | void_jelly.tscn | L70-100 | teleports near player periodically (reuse JumpMove), magenta tint, ranged + melee |

### Instance resources (contract — LevelConfig.ENEMY_INSTANCE_PATHS)

Each new enemy gets `resources/InstanceResources/actors/<type>_instance_resource.tres`:
```
[gd_resource type="Resource" script_class="InstanceResource" load_steps=3 format=3]
[ext_resource type="Resource" uid="uid://d1ck1axrd4kd4" path="res://addons/top_down/resources/RoomResources/ysort_reference.tres" id="1"]
[ext_resource type="Script" path="res://addons/great_games_library/resources/InstanceResource/InstanceResource.gd" id="2"]
[resource]
resource_name = "<Type> instance resource"
script = ExtResource("2")
scene_path = "res://addons/top_down/scenes/actors/<type>.tscn"
parent_reference_resource = ExtResource("1")
```
File names MUST be exactly: `runner_instance_resource.tres`,
`brute_instance_resource.tres`, `spitter_instance_resource.tres`,
`exploder_instance_resource.tres`, `jelly_king_instance_resource.tres`,
`toxic_jelly_instance_resource.tres`, `void_jelly_instance_resource.tres`.

### Rules
- Do NOT run Godot on the project dir (parent validates). PIL/Python OK.
- Do NOT edit any file outside your ownership list.
- Pixel art: 16x16 frames, transparent background, save PNG with PIL,
  `nearest` filter, import flags handled by Godot on first open.
- Keep sprite strips frame-compatible with zombie.tscn animations
  (idle 2 frames, walk 6 frames) so CharacterAnimator libraries copy over.

---

## 4. W2 — Theme/prop contract

8 themes (theme_id 0..7). For each: a `ThemeConfig` .tres at
`addons/top_down/resources/themes/theme_<n>.tres` + 2-3 new themed prop
scenes + generated textures.

| id | name | tint (floor_tint) | light | mood |
|----|------|-------------------|-------|------|
| 0 | basement | (0.78,0.76,0.88) purple-grey | warm | current look |
| 1 | sewer | (0.62,0.78,0.66) green | sickly green | mossy, wet |
| 2 | cemetery | (0.66,0.70,0.82) cold blue-grey | pale moon | fog, bones |
| 3 | lab | (0.72,0.84,0.92) cyan-white | clinical white | clean, techy |
| 4 | factory | (0.86,0.72,0.58) orange-rust | amber | industrial |
| 5 | rooftop | (0.58,0.62,0.80) night blue | cool blue | open sky |
| 6 | hell | (0.88,0.60,0.52) red | fiery orange | lava glow |
| 7 | void | (0.74,0.62,0.86) dark magenta | violet | cosmic |

### Props
- New prop scenes under `addons/top_down/scenes/props/themes/`, each a
  `Node2D` root with `Sprite2D` (generated texture) + `Shadow` sprite
  (copy `prop_rock.tscn` structure: root Node2D y_sort_enabled, Sprite2D,
  Shadow Sprite2D with shadow texture, optional PointLight2D for torch-type).
- Generate textures with PIL (`tools/gen_themes.py`): 16x16 or 32x32 pixel
  art, transparent bg, themed per biome (sewer grate, lab canister, hell
  brazier, void crystal, cemetery cross, factory barrel, rooftop vent, ...).
- Prop scenes carry NO collision (RoomDecorator props are visual only).

### ThemeConfig .tres
- `script = ExtResource(".../scripts/campaign/ThemeConfig.gd")` (by path).
- Fill theme_name, floor_tint, ambient_color, background_color, light_color,
  light_energy, prop_scenes (the new props), music_track="game".
- floor_tileset/wall_tileset: leave null (parent reuses base tilesets + tint).

### Rules
- Do NOT run Godot. PIL/Python OK.
- Do NOT edit files outside your ownership list.
- `scripts/campaign/ThemeConfig.gd` already exists — read it, do not edit.

---

## 5. W3 — UI contract

All new files. Read the `Campaign` autoload API in
`scripts/campaign/Campaign.gd` (do not edit it).

### CampaignHud (`scenes/ui/campaign_hud.tscn` + `scripts/ui/campaign/campaign_hud.gd`)
- Instantiated at runtime by CampaignFlow as a child of the room's `UI` node.
- Shows: level badge "LV n" (top-right), lives as heart icons (left, under
  health panel), wave progress "Wave w/N" (top-right under level), boss HP
  bar (bottom-center, visible only during boss wave).
- Reads: `Campaign` autoload (lives, current_level), global resources
  `wave_number_resource`, `remaining_wave_count_resource`,
  `enemy_count_resource` (load by path from
  `addons/top_down/resources/arena_resources/*.tres`), player health via
  `player_reference.tres` -> ResourceNode -> "health".
- `mouse_filter = MOUSE_FILTER_IGNORE` on root; no buttons except optional
  pause (do not add — pause already exists in game_hud).
- Must not overlap game_hud elements: game_hud has ScoreLabel+HealthPanel
  top-left, WaveLabel top-center (boss), WeaponInventory bottom-left.
  Place: level badge top-right, lives under health panel (left, y~40),
  wave progress top-right under badge, boss bar bottom-center.

### LevelSelect (`scenes/ui/screens/level_select.tscn` + `scripts/ui/campaign/level_select.gd`)
- Full-screen Control, 10x10 grid of 100 level buttons (ScrollContainer if
  needed for 480x270 viewport — buttons ~24x24px).
- Each button: level number, stars (★★☆ or empty), theme colour stripe
  (theme_for_level -> a representative colour), locked = dimmed + "🔒".
- Current level highlighted (border pulse or brighter).
- Back button -> title screen (`res://addons/top_down/scenes/ui/screens/title.tscn`).
- On level button press (if unlocked): `Campaign.current_level = n`, then
  transition to `res://scenes/campaign/campaign_room.tscn` via
  `get_tree().change_scene_to_file(...)` (or TransitionManager if simple).
- Viewport is 480x270 (see project.godot) — design for that, scale up.

### LevelClear (`scenes/ui/screens/level_clear.tscn` + `scripts/ui/campaign/level_clear.gd`)
- Shows "LEVEL n CLEAR", animated stars (1-3), score, buttons:
  Next Level / Replay / Menu.
- On show: `Campaign.complete_level(level, score, stars)` (parent's
  CampaignFlow passes score/stars via a public method or autoload field).
- Next -> campaign_room with current_level; Replay -> same level; Menu -> title.

### CampaignGameOver (`scenes/ui/screens/campaign_game_over.tscn` + `scripts/ui/campaign/campaign_game_over.gd`)
- "GAME OVER", buttons: Retry (Campaign.refill_lives() + replay current
  level) / Menu (title).

### Rules
- Do NOT run Godot. Do NOT edit files outside your ownership list.
- Use the project's theme/fonts if present (check `resources/theme/`),
  else default Label/Button styling with outline for readability.
- All text in English (game language).

---

## 6. W4 — Design tables doc

Produce `docs/CAMPAIGN_TABLES.md`:
- Full 100-level table: level, theme, wave_count, enemy mix, boss (type),
  hp/speed/damage scale, drop chance. Derive from `LevelConfig.gd` formulas
  (read it) — present as markdown tables (can be generated by a Python
  script you write inline, but the .md is the deliverable).
- Enemy design notes: silhouette, colour language, behaviour tells for each
  of the 9 enemy types + 4 bosses (for W1 sprite work).
- Object/prop design notes per theme (for W2).
- Variation discussion: how levels differ structurally (layout, density,
  enemy mix, boss schedule) — argue why no two consecutive levels feel same.
- Star rating rules proposal (parent uses: 3 stars = no life lost, 2 = one
  life lost, 1 = cleared; refine if you have a better idea, but keep simple).

Do NOT edit code. Deliverable is the .md only.

---

## 7. W5 — Balance simulation

Produce `tools/balance_sim.py` (pure Python, no Godot) + `docs/BALANCE_REPORT.md`:
- Re-implement LevelConfig formulas in Python (read `LevelConfig.gd`).
- Model the player: HP 80 (+medkits), DPS per weapon (assume assault ~30
  dps, shotgun ~45 close, sword ~40, bomb ~60 aoe — read
  `resources/ItemCollectionResource/weapon_database.tres` if parseable,
  else assume), dash i-frames, out-of-combat regen (parent adds ~2hp/s after
  5s), lives (3, +1/5 levels).
- Model enemies: baseline HP/damage/speed per type (read W1 stats .tres if
  present, else use contract table), scaled by level.
- Simulate each level 1..100: expected time-to-clear, player HP remaining,
  death probability (simple Markov or Monte Carlo), stars outcome.
- Output: difficulty curve table + verdict per 10-level block + recommended
  scaling constant tweaks (hp_scale slope, damage_scale slope, drop_chance)
  so that: L1-10 easy (95%+ clear), L11-50 moderate (70-90%), L51-90 hard
  (40-70%), L91-100 very hard (20-40%) WITH lives+regen+medkits.
- The report must state concrete recommended constants for parent to apply.

Do NOT edit Godot code. Deliverables: the .py + the .md.

---

## 8. Integration (parent, after workers)

1. Register `Campaign` autoload in project.godot.
2. Build `LevelRoomBuilder.gd` + `CampaignFlow.gd` + `campaign_room.tscn`
   (minimal scene: just a root Node with CampaignFlow that builds the room).
3. Add Campaign button to title.tscn -> LevelSelect.
4. Enemy scaling: CampaignEnemyScaler polls ActiveEnemy.active_instances,
   applies hp/speed/damage scale once per new enemy.
5. Health/lives: medkit drop rate from LevelConfig.drop_chance; out-of-combat
   regen; respawn with invulnerability; +1 life/5 levels (Campaign.complete_level).
6. Headless tests: `tools/test_campaign.tscn` (level configs 1..100 valid,
   room builds, waves spawn, door opens, clear screen, death/respawn, save/load).
7. Run full existing test battery (must stay green).
8. Screenshots + APK export + install to A57 if connected.
