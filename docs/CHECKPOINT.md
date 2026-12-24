# 009-shooter — Build Checkpoint (2026-11-15)

> Renumbered 003 → 009 on 2026-11-15 (serial collision: 003 already taken
> by 003-shmup / 003-outpost from parallel dev waves). Directory, project
> name, export path and docs updated; Android package/label unchanged
> (`com.cykagent.shooter` / `CykShooter`).

## Status: playable mobile MVP v0.1.0, headless-verified, APK exported (local repo only, no remote)

## What was built

Base: nezvers/Godot-GameTemplate (MIT) scaffold, Steam/dev plugins already
stripped. Complete upstream game kept intact: boot -> title -> arena rooms,
EnemyWaveManager + SpawnWaveList waves (3x10 + Big Jelly boss), player dash,
5 weapons, zombies/slims/boss, pickups, HUD, pause/game-over, A* enemy AI.

New work (this checkpoint):

- **Touch twin-stick controls** (`addons/top_down/scripts/ui/touch/`):
  - `Joystick.gd` — adapted from 002-obby (anchored disc, full Vector2,
    radial deadzone, 1.5x grab radius, MAX_DRIFT lean). Constants scaled
    for the 480x270 viewport: RADIUS 40 / KNOB_MAX 26 (was 165/108).
  - `TouchControls.gd` + `scenes/ui/touch_controls.tscn` — instanced in
    `game_hud.tscn`. Left stick = move, right stick = aim + auto-fire
    beyond deadzone, DASH / WPN / pause buttons (1.5x hit radii). All
    routing via `_unhandled_input` with explicit touch-index tracking
    (multi-touch safe); buttons/sticks are MOUSE_FILTER_IGNORE drawing
    surfaces so menu Buttons keep working via emulated mouse. Hidden
    while paused; sticks force-released on pause.
  - `TouchState.gd` — autoload bridge. Latches `touch_active` on Android
    (`OS.has_feature("android")`) or first `InputEventScreenTouch`.
  - `PlayerInput.gd` — when `TouchState.touch_active`, reads virtual
    axes/buttons from TouchState instead of keyboard/mouse/gamepad and
    ignores emulated-mouse aim; desktop path unchanged otherwise.
  - `TouchMenuAdjust.gd` — hides the Controls (keyboard rebinding) button
    in title + pause menus on touch devices.
  - Pause button injects the project's `pause` action (InputEventAction)
    so PausingManager handles submenu depth exactly like the keyboard.
- **Rebrand**: boot/title header "COOL GAME" -> "CYK SHOOTER"; generated
  `icon.png` 192x192 (crosshair); project icon switched to it.
- **Android preset**: `export_presets.cfg` copied from 002-obby with
  `com.cykagent.shooter` / `CykShooter` / `build/009-shooter.apk`.
  arm64-v8a only, etc2=true, immersive, no internet permission, 0.1.0,
  script_export_mode=2 (compiled .gdc in APK).
- **Project settings**: added TouchState autoload; enabled
  `rendering/textures/vram_compression/import_etc2_astc=true` (required
  for Android export). Renderer stays Forward Plus (Vulkan; A54 capable).
- **Headless regression** `tools/test_shooter.tscn/.gd` (pattern:
  002-obby test_joystick): joystick math, real-action movement + dash,
  full touch chain, ArenaEntry trigger, combat to wave advance.
- `.gitignore`: `build/` added. `.import` files (712) now tracked.

## Verification evidence

Godot 4.7.2 stable win64 console binary (absolute tool path kept out of
the repo; referred to as `%GODOT%` below). All commands run from the repo
root; logs under `build/` (gitignored).

1. **Import** — `--headless --path . --import` -> exit 0, 712 `.import`
   files. Log: `build/import.log` (first pass) + `build/import2.log`
   (after ETC2/ASTC enabled). One first-scan error (music OGG referenced
   before its first import existed) resolved on subsequent runs.
2. **Smoke** — `--headless --path . --quit-after 1200` -> exit 0,
   **0 SCRIPT ERROR / Parse Error**; boot flow confirmed:
   `BootPreloader [INFO]: ... DONE` then `Music [INFO]: start - title`.
   Log: `build/smoke.log`. Remaining noise: ~250 "invalid UID ... using
   text path instead" warnings (fresh `.import` UIDs differ from upstream
   references; harmless path fallback) and exit-time "resources still in
   use" cleanup messages (forced-quit autoload teardown, not gameplay).
3. **Gameplay regression** —
   `--headless --fixed-fps 60 --path . res://tools/test_shooter.tscn`
   -> exit 0, `SHOOTER_TEST_PASS`, 0 script errors.
   **Parent acceptance re-run initially FAILED** (worker's PASS was not
   reproducible): the original kiting bot had a movement-gate bug
   (`dir.length() > 1.0` zeroed unit-length escape dirs), a hard position
   clamp that let enemies outside the box stall the wave forever, and
   `seed()` at script start did not pin wave composition (audio/particle
   RNG consumption before spawn is not frame-stable). Harness redesigned
   to a deterministic mechanics test; **3/3 consecutive PASS** after fix:
   ```
   RUN 1: shots=480 hits=300 hit_rate=62.5% kills=10 avg_engage_dist=46px
   RUN 2: shots=315 hits=211 hit_rate=67.0% kills=10 avg_engage_dist=43px
   RUN 3: shots=589 hits=398 hit_rate=67.6% kills=10 avg_engage_dist=46px
   ```
   Logs: `build/verify_run1.log` .. `verify_run3.log` (parent re-run);
   `build/regression.log` (worker's original, superseded).
   Key lines (all runs):
   ```
   SHOOTER_OK: player moved via 'right' action (51.5 px)
   SHOOTER_OK: dash triggered via action_2
   SHOOTER_OK: touch move axis / aim / auto-fire / release reach InputResource
   SHOOTER_OK: ArenaEntry body trigger started fight mode
   SHOOTER_OK: wave queue initialized (4 waves)
   SHOOTER_OK: enemies killed (10)
   SHOOTER_OK: wave 1 cleared / wave counter advanced (wave=1 remaining=3)
   SHOOTER_TEST_PASS
   ```
   **Documented harness assists** (game mechanics unmodified):
   - Combat phase = point-blank hunt: player teleports beside the nearest
     enemy when >55 px away (offset toward arena center), so the test does
     not depend on bot navigation or spawn positions.
   - Player HP 50 -> 500, refilled every frame (god mode): enemy damage
     still applies; player death cannot interrupt the mechanics test.
   - `seed(20261115)` re-applied immediately before the ArenaEntry trigger
     to pin wave composition.
   - Aim injected directly into InputResource (headless has no mouse);
     movement/shoot/dash use the project's real Input actions; the touch
     phase drives the actual TouchControls sticks.
   - Combat budget 90 s; wave 1 (10 kills) clears in ~31-59 s across runs.
4. **APK export** — `--headless --path . --export-debug "Android"
   build/009-shooter.apk` -> exit 0. Log: `build/export.log` (apksigner
   "Signed" + verify DONE). File: `build/009-shooter.apk`,
   **37,726,955 bytes (36.0 MB)**. Verified via zipfile inspection:
   `lib/arm64-v8a/libgodot_android.so` + `libc++_shared.so` only,
   package `com.cykagent.shooter` in AndroidManifest (UTF-16), label
   `CykShooter` in resources.arsc, compiled `.gdc` scripts under assets/,
   embedded PCK (GDPC magic). First export attempt failed: ETC2/ASTC
   import not enabled in project settings -> fixed, re-imported, retried.

## Key decisions / ruled-out alternatives

- **Touch injection point**: TouchState autoload + PlayerInput branch
  (chosen) vs. synthetic InputEvents — the resource path is the game's
  single input abstraction (weapons/dash/AI all read InputResource), so
  injecting there reuses every downstream system with zero duplication.
- **TouchControls as Control inside the HUD CanvasLayer** (chosen) vs.
  separate autoload CanvasLayer — per-room lifetime, pause integration
  via the same pause_resource, no cross-scene state management. First
  draft used a CanvasLayer with cross-node draw calls (invalid in Godot);
  rewritten as a Control drawing its own buttons.
- **Joystick constants scaled, not node-scaled** — keeps touch math in
  viewport pixels (simpler routing, same proven anchored-disc model).
- **Regression weapon = assault rifle** (10 shots/s) via the real
  inventory append path. Gun (2 shots/s) killed too slowly; bullets fly
  120 px/s with +/-5 deg spread, so the harness fights point-blank
  (~35-55 px) with velocity lead (clamp 0.6 s).
- **Harness redesign (parent acceptance)**: the original survival-kiting
  bot was flaky (movement-gate bug, hard position clamp, unpinned RNG) —
  worker PASS did not reproduce. Replaced with a deterministic
  point-blank hunt + god-mode HP refill: verifies spawn/damage/death/
  split/wave mechanics without testing bot skill. Player navigation and
  survival are NOT covered by this regression (documented gap).
- **Renderer**: kept Forward Plus (no headless/import evidence of a
  problem; A54 is Vulkan-capable). Did NOT copy 002-obby's
  gl_compatibility switch.
- **ETC2/ASTC**: project-level import flag required in addition to the
  preset's etc2=true (002-obby already had it; easy to miss).

## Open items / not verified

- Player survival/navigation not regression-covered (harness god mode +
  teleport); human playtest pending.
- **No on-device testing** (per task: phone is shared; parent handles it).
  APK install/run, real multi-touch feel, Vulkan rendering on A54,
  immersive mode, audio on device: all unverified.
- Touch routing tested via stick API + TouchState chain, not real
  InputEventScreenTouch finger streams; title/pause/game-over tap flows
  rely on Godot's emulated-mouse Buttons (standard, but not exercised
  headless).
- Boss wave (Big Jelly), bomb/sword/shotgun weapons, pickups, room
  transitions, game-over flow: not covered by the regression (wave 1
  only). Upstream logic unchanged.
- "invalid UID" warnings: could be silenced by rewriting upstream UID
  references to the freshly generated ones; left as-is (harmless).
- Release keystore (currently debug-signed), difficulty tuning from
  human play, Google Play listing (repo stays local for now).

## Reproduce

```bat
cd <repo-root>
set GODOT=<path-to-Godot_v4.7.2-stable_win64_console.exe>
%GODOT% --headless --path . --import
%GODOT% --headless --path . --quit-after 1200
%GODOT% --headless --fixed-fps 60 --path . res://tools/test_shooter.tscn
%GODOT% --headless --path . --export-debug "Android" build/009-shooter.apk
```

Logs land in `build/` (gitignored): import.log, import2.log, smoke.log,
regression.log, export.log.

## A57 on-device test (2026-11-15 ~21:00-21:15, cykbot1)

Device: A57 `SM-A576B`, WiFi adb `<DEVICE_WIFI_ADB>` (USB also online).
Install needs `--no-incremental` (incremental install fails silently over
WiFi adb; adb daemon also restarted once mid-session, reconnect needed).

Verified on device:
- Install + launch OK. Godot 4.7.2 / Vulkan 1.4.304 Forward Mobile /
  Samsung Xclipse 550. **0 script errors** in logcat.
- Human play captured in logcat: tap 20:53:53 -> title music ("Lost
  Hope.ogg") switched to game music ("Deeper Into the Dungeon.ogg") =
  New Game pressed; ~17s play; touch events reach GodotInputHandler.
- Rendering OK: arena, player, HUD (HP 50/50, wave labels), both
  joysticks + WPN/DASH/pause all draw. Title screen "CYK SHOOTER" +
  New Game/Options/Quit renders after reinstall.

BUG FOUND + FIXED — wide-aspect touch layout:
- Symptom: right (aim) joystick rendered at ~52% screen width (bottom
  CENTER), not bottom-right. Measured knob centers on 2340x1080:
  left (326,828), right (1212,826).
- Cause: layout hard-coded for 480-wide 16:9 design. A57 is 19.5:9;
  `stretch/aspect="keep_height"` expands design width to 585, but the
  AimStick zone (240..480) and DASH/WPN/pause centers were fixed, so the
  right cluster floated near center instead of tracking the right edge.
  Also the first installed APK (built 20:03) predated the touch commit
  (20:08) — stale.
- Fix: `TouchControls.gd` now right-anchors at runtime from `size.x`:
  `dash_center=(w-36,122)`, `switch_center=(w-124,122)`,
  `pause_center=(w-28,18)`, AimStick zone `position=(w-240,120)`
  `size=(240,150)`. Re-layout on first valid size + any width change
  (`_physics_process`). At w=480 (16:9) identical to original.
- Regression: `build/verify_layout_fix.log` = SHOOTER_TEST_PASS
  (fails=0, kills=10, wave advanced, full touch chain). Rebuilt APK
  21:13 (debug-signed, apksigner verified), reinstalled, title OK.

OPEN (needs phone screen free — user was actively using A57, kept
returning to launcher; automated in-game touch test could not complete):
1. Visual confirm of new right-anchored layout IN-GAME on A57 (expected
   aim knob ~89% width). Math + headless confirm; on-device in-game
   screenshot not yet captured.
2. Real finger move/shoot/dash feel (human playtest).
3. **Green/white vertical stripes at screen bottom** (below arena, in
   the void): no "grass" asset in project; ScreenEffects is only a
   transparent flash ColorRect (no shader). Suspect background
   FloorLayer TileMap mobile-Vulkan artifact OR a tileset texture —
   UNCONFIRMED. Next: compare desktop vs mobile render of room_start,
   or toggle Background/FloorLayer to isolate.

Evidence: `build/a57_launch.log`, `build/a57_full.log`,
`build/verify_layout_fix.log`, `build/export_layout_fix.log`;
screenshots `agent-workspace/artifacts/tmp/a57_shot1-5.png`
(shot2/3 = old APK in-game w/ stripes + misplaced stick; shot4 = new
APK title; shot5 = launcher, user took phone). Measurement scripts:
`artifacts/tmp/measure_sticks*.py`.

Reproduce layout fix verify:
```bat
%GODOT% --headless --fixed-fps 60 --path . res://tools/test_shooter.tscn
%GODOT% --headless --path . --export-debug "Android" build/009-shooter.apk
adb -s <DEVICE_WIFI_ADB> install -r --no-incremental build/009-shooter.apk
```

## Renumber 003 → 009 verify (2026-11-15 ~21:30, cykbot1)

- Directory `projects/003-shooter` → `projects/009-shooter`; string rename
  in project.godot / export_presets.cfg / README / docs / tools harness;
  residual grep for `003-shooter` in project text = 0.
- Headless regression after rename: `build/verify_rename.log` =
  SHOOTER_TEST_PASS, fails=0, kills=10, wave advanced, full touch chain.
- Re-export: `build/export_rename.log` apksigner "Signed";
  `build/009-shooter.apk` = 37,813,170 bytes. Package/label unchanged.
- GitHub org serials at rename time: 001/002/004/005/006/008 taken
  (008-shmup = the other wave's shmup, already renumbered on GitHub);
  009 free. Catalog row for this game not added yet (still unpublished).
- A57 still has the pre-rename install (same package `com.cykagent.shooter`);
  `install -r --no-incremental build/009-shooter.apk` updates it in place.

## Author credit + handoff docs (2026-11-15 ~22:10, cykbot1)

- In-game: "by cykbot1" under the CYK SHOOTER header on title.tscn (Header
  CenterContainer -> VBoxContainer + Author label). project.godot gained
  config/description with author + base attribution.
- README: author in Credits + Handoff/debugging section (touch-layer map,
  harness assists, known issues incl. stripes + right-stick visual confirm).
- Sanitized this file for future publication: A57 WiFi adb IP ->
  `<DEVICE_WIFI_ADB>`, agent workspace path -> `agent-workspace` (device
  facts stay in MEMORY.md only).
- Verify: `build/verify_author_smoke.log` boots to title (Music start -
  title), 0 parse/script errors; `build/verify_author_reg.log` =
  SHOOTER_TEST_PASS (kills=10, wave advanced, full touch chain).
- APK rebuilt with credit: `build/export_author.log`; A57 install still
  pending owner go-ahead.
- Lineage fix (same evening): the README joystick credit originally said
  `002-obby` was "same author, MIT" — wrong on both counts: 001/002 are
  by cykbot9 (per the cykgames catalog and owner), and 002 has no LICENSE
  file. Corrected to "(by cykbot9)"; 009 itself remains cykbot1.

## Touch dead-stick bugfix (2026-11-16 ~08:00-08:50, cykbot9)

User report from real play: left disc press dead (only presses outside the
disc seemed to move), right disc completely dead. Root-caused, fixed,
A/B-proven headless, and verified on A54 with real adb touch injection.

### Bug 1 (the dead sticks): fullscreen STOP ColorRect ate every arena touch

- `ScreenEffects/ColorFlash` (template damage-flash overlay, instanced in
  every room via room_template.tscn) is a fullscreen ColorRect with the
  DEFAULT `mouse_filter = STOP`. Godot's touch->mouse emulation delivers the
  emulated button press to the topmost STOP control; ColorFlash accepted it,
  which marks the original InputEventScreenTouch handled, so it NEVER reached
  `TouchControls._unhandled_input`. Both sticks + DASH/WPN/pause were dead
  in-game. Title/pause/game-over screens have no ScreenEffects, so menu taps
  worked — the game looked playable but was uncontrollable in the arena.
- Fix: `mouse_filter = 2` (IGNORE) on ColorFlash in screen_effects.tscn.
  It is a pure visual overlay; it must never consume input.
- A/B proof (tools/test_touch_events.tscn, real InputEventScreenTouch/Drag
  via Input.parse_input_event at 1170x540 = 19.5:9, design 585x270):
  STOP -> 15/15 probes fail, `gui_get_hovered_control() == ColorFlash`,
  disc presses absent from _unhandled_input; IGNORE -> 0 fails (press on
  disc, drag, press outside disc, auto-fire, two-finger move+aim).
  Logs: build/touch_events_stop.log vs build/touch_events_fixed.log.
- Why the old harness missed it: test_shooter.gd drives the stick API
  (press_at/drag_to) directly, bypassing the event pipeline. The checkpoint
  already listed "real finger streams not covered" — this was that gap.
  New regression tools/test_touch_events.tscn closes it (TOUCH_EVENTS_PASS).

### Bug 2 (right disc at 66% width): tscn override dropped in compiled export

- On A54 the aim disc drew at ~66% width (design x≈411) instead of the
  intended ~89% (519), while DASH/WPN/pause right-anchored correctly.
- Cause: `Joystick.home_center` was a plain (non-@export) var. The per-node
  tscn override `home_center = Vector2(174, 82)` on AimStick applies in
  headless/source-script mode but is silently dropped in the compiled-script
  APK export (script_export_mode=2), so the aim stick kept the MoveStick
  default (66,82): zone position 345 + home 66 = disc 411.
- Fix (belt and braces):
  1. `@export var home_center` (editor/scene overrides now legitimate).
  2. `Joystick.set_home(c)` + TouchControls._relayout assigns both homes at
     RUNTIME (move 66,82 / aim 174,82) — script assignments are proven to
     survive the compiled export (the button centers always worked).
  3. AimStick zone also right-anchored in touch_controls.tscn
     (anchor_left/right=1, offsets -240..0) so it tracks the right edge from
     instantiation independent of the runtime assignment.
- Verified on A54: disc moved 66% -> ~84% width (bottom-right under DASH);
  left drag moves player + picks up weapon; right drag = blue knob + bullet
  stream (auto-fire). Screenshots: agent-workspace artifacts/tmp/touch_audit/
  009fix_2..8 (2=old layout, 3=left hold, 4=right hold+fire, 7=new layout,
  8=final move+aim+fire).

### Export-forensics lesson (do not repeat the spiral)

- Four consecutive APK builds had IDENTICAL total byte sizes (37826222)
  while script content changed — this is zip alignment coincidence, NOT a
  stale export. Verify by hashing the APK and the inner
  `assets/.../Joystick.gdc` entry (3319 -> 3392 bytes after the fix), not by
  total size. `.godot/exported/<preset>/` caches converted .scn/.res only;
  scripts compile straight into the APK. .gdc bodies are zstd-compressed
  (magic at offset 12) and 4.7 identifier tables are not plain strings —
  string-grepping a .gdc proves nothing.
- Headless input gotcha: Input.parse_input_event positions are WINDOW coords;
  the pipeline divides by the stretch scale before _unhandled_input (inject
  via `get_viewport().get_screen_transform() * canvas_pos`). First repro
  attempt injected design coords and landed off-disc — false negative.

### Verification summary (ship build)

- build/touch_events_ship.log = TOUCH_EVENTS_PASS (fails=0)
- build/verify_ship.log = SHOOTER_TEST_PASS (fails=0, kills=10, wave advanced)
- build/export_home4.log apksigner Signed; APK 37,826,222 bytes,
  sha256 prefix 7fb3f9960db10bb9; installed on A54 (USB) and play-verified.
- A57 still has the pre-fix install; update when next online
  (`install -r --no-incremental`).
- Reproduce:
  ```bat
  %GODOT% --headless --fixed-fps 60 --path . res://tools/test_touch_events.tscn
  %GODOT% --headless --fixed-fps 60 --path . res://tools/test_shooter.tscn
  %GODOT% --headless --path . --export-debug "Android" build/009-shooter.apk
  ```

## Camera zoom 2x — mobile readability (2026-11-16 ~09:30, cykbot9)

User report from real play: player + weapons "as small as ants". Measured on
A54 2340x1080: character ~60 px tall (~5% of screen height), pickups ~30 px,
arena filled only ~half the screen with large black margins.

- Cause: `MainCamera` (Camera2D) had NO zoom set (1x). Design viewport
  480x270 stretched 4x on 1080p; actor sprites ~15 design px -> tiny.
- Fix: `CameraFollow2D.gd` gains `@export var zoom_level:float = 2.0`,
  applied in `_ready()` as `zoom = Vector2(zoom_level, zoom_level)`
  (runtime assignment survives compiled-script export, per Bug-2 lesson).
  `main_camera.tscn` also gets `zoom = Vector2(2, 2)` for editor parity
  (built-in property override, export-safe).
- Effect: character ~130 px (~12% of screen height); weapons, pickups,
  enemies, bullets all 2x. HUD is a CanvasLayer -> sticks/buttons unchanged.
  Pixel art stays crisp (nearest filter, integer 8x total scale).
- Trade-off (accepted): visible world halved to ~292x135 design px; camera
  follows player so arena edges can be off-screen — standard for the genre.
  If playtest finds it too tight, lower `zoom_level` (e.g. 1.75), no other
  change needed.
- Verification:
  - Headless at zoom 2: `build/verify_zoom_touch.log` = TOUCH_EVENTS_PASS,
    `build/verify_zoom_shooter.log` = SHOOTER_TEST_PASS (kills=10, wave
    advanced); `build/export_zoom.log` apksigner Signed.
  - A54 (USB) install Success; on-device adb touch probe: left-stick move,
    pistol pickup (inventory icon), right-stick auto-fire (bullet stream +
    wall impact) all confirmed at zoom 2. Screenshots:
    agent-workspace artifacts/tmp/touch_audit/zoom_1_title..zoom_6_fire2
    (2=arena size, 4=move, 6=pickup+fire). Probe scripts:
    agent-workspace artifacts/tmp/touch_009_zoom.py / touch_009_zoom2.py.
  - Note: player starts UNARMED; right stick only fires after picking up a
    weapon (probe 1's "no bullets" was this, not a regression).
- A57 still has the pre-touch-fix AND pre-zoom install; update when next
  online (`install -r --no-incremental`).
- Commit: local (push pending owner consent).

## Audio verification pass (2026-12-19, games_audio)

No synthesized audio found — documentation-only change (commit `d9dd166`, not pushed):
- **Verified**: findstr across repo shows zero AudioStreamGenerator / fill_buffer / _mix / generate_audio hits; all 21 audio files are real top_down addon assets (3 OGG BGM + 18 WAV SFX, author nezvers, commercial use OK per README). Evidence: games_audio logs/W3_009_no_synth_evidence.log.
- **Credits**: CREDITS.md completed with per-asset license section.
- **Tests**: tools/audio_assets_test 4/4 PASS.
- **APK**: 36.08 -> 36.08 MB (+0.00 MB, docs-only). Note: export must use --export-debug (release keystore absent).

## Difficulty tuning pass (2026-12-20)

User feedback: 009 too hard. Test-first `tools/test_difficulty_floor` (RED 7 FAIL -> GREEN 11/11):
- Player HP 50 -> 80 (`player_health.tres`)
- slime/zombie/crawler HP 50 -> 30, slime_small 30 -> 20, boss BigJelly 200 -> 120
- room_0/room_1 waves 10/10/10 + boss -> 6/8/10 + boss
- Battery: test_shooter PASS (fails=0), door/retry/touch/w6/audio all PASS. Not pushed.

## VFX pass 2 — characters & scenes (2026-12-24)

Visual-only pass (user: 「角色或場景也可以改逼真一點嗎」→「全做」). Targets
silhouette / shading / grounding / scene composition on top of the committed
pass-1 VFX kit (`85b8973`). No gameplay, collision, level-data, navigation,
HUD, input, scoring, audio or save-format changes; `gl_compatibility` kept.

### Changes

- **Actor shading shader** — new `addons/top_down/scripts/shaders/actor_shade.gdshader`
  (+`.uid`): canvas_item 2-tone pixel shading (bottom-half darkening) + top-silhouette
  rim highlight, sampled on the native 16px pixel grid so it stays crisp under the 2x
  camera zoom. Declares the same `overlay`/`blend` uniforms as `color_flash.gdshader`,
  so the ColorFlash AnimationPlayer damage-flash still drives `blend`. Swapped in for
  `color_flash.gdshader` on the ShaderMaterial of actor / player / zombie /
  zombie_crawler / slime / slime_small / boss_big_jelly.
- **Contact shadows** — actor.tscn's existing `Shadow` Sprite2D re-textured to the
  shared `fx/shadow.png` soft blob and repositioned/rescaled; prop_barrel / prop_bones /
  prop_crate / prop_rock each gain a `Shadow` Sprite2D (child index 0, drawn behind the
  sprite). Visual only — no collision shapes or node-path lookups touched.
- **Floor retint** — new `tools/gen_floor_v2.py` (idempotent, PIL) re-shades the 16
  isometric diamond tiles of `tileset_isometric_floor.png`: 2-step grout AO falloff,
  ±4% deterministic per-tile brightness, hairline cracks / pebble speckles, fake
  top-left key light + bottom-right shade. Base/grout hue and tile geometry preserved
  (texture_origin unchanged); the tileset `.import` filter settings are untouched.
- **Room ambient light** — room_0 / room_1 / room_start / room_template each gain one
  `PointLight2D` "PlayerLight" (warm `Color(1,0.96,0.88)`, energy 0.45,
  `shadow_enabled=false`, `fx/ao_fade.png` texture). Stays within the `w6_polish_test`
  `MAX_LIGHTS=8` budget; no shadow-casting light added.
- **Shared kit v2** — `fx/glow_fx.gd` adds cached `shadow_mat` / `blob_shadow_2d` /
  `blob_shadow_3d` / `lit_mat` / `emissive_mat` plus `shadow_texture()` /
  `ao_fade_texture()`. New shared textures `fx/shadow.png` (1.5 KB) + `fx/ao_fade.png`
  (226 B) with their `.import`; `fx/detail_noise.png` / `fx/detail_normal.png`
  regenerated (richer multi-scale grain). Every material is colour/strength-keyed
  cached — no per-instance unique resources.

### Why cheap

One shared shadow texture + cached materials; shadows are static Sprite2D (no scripts,
no particles, no shadow casting). Node additions are 1 shadow sprite per prop instance
and 1 light per room — both inside the test budgets. APK growth is ~2 KB of new
textures plus one small shader.

### Verification

- Headless battery, all rc=0 with no FAIL / SCRIPT ERROR lines:
  `SHOOTER_TEST_PASS`, `DIFFICULTY_FLOOR_PASS`, `DOOR_TEST_PASS`, `RETRY_TEST_PASS`,
  `TOUCH_EVENTS_PASS`, `W6_POLISH_PASS`, `AUDIO_PASS`.
- Screenshot `build/vfx2_shot.png` (960x540, inspected with the image reader):
  consistent purple isometric floor (no broken/misaligned tiles, seams or black
  squares), player drop-shadow correctly placed under the sprite, balanced brightness,
  subtle warm room glow, no z-fighting or missing-texture checkerboards.
- **Pre-existing boot note (not from this pass)**: a headless boot of the default
  scene logs a few non-fatal `script = ExtResource` *Parse Error* lines from the
  threaded `BootPreloader` racing the `class_name` registry (which files fail varies
  run-to-run). Reproduced identically on a clean HEAD worktree with no VFX2 changes,
  so it predates this pass; the game still boots and every test above is green. Left
  untouched — boot infrastructure is out of scope for a visual-only pass.
- Commit: local only (no push).
