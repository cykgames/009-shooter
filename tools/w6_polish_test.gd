extends Node
## W6 polish structural test for 009-shooter (visual / perf / room richness).
##
## Structural assertions only - no pixel comparisons. New W6 systems are looked
## up dynamically (autoload path / script file name) so that a missing feature
## reports a clean FAIL line instead of breaking this script's compilation.
##
## Sections:
##   1. SCRIPT_PARSE gate: load() + can_instantiate() for every .gd under
##      addons/top_down/scripts/ and every root-level *.gd.
##   2. ROOM DECORATION: each room carries a RoomDecorator that builds a
##      deterministic decoration fingerprint (prop instances + floor-detail
##      tiles + lights). Fingerprints must be non-trivial, reproducible and
##      DIFFERENT between rooms (different prop sets / layouts, not hue shifts).
##   3. POOLING: InstanceResource exposes pool reuse counters; a warm pool must
##      be reused instead of instantiating new scenes.
##   4. VFX BUDGET: the VfxBudget autoload caps concurrent effects (deny+release).
##   5. MUZZLE / IMPACT VFX: guns own a MuzzleFlash component that spawns on
##      shoot_event; bullets use a dedicated hit-spark impact effect.
##   6. HUD / DAMAGE FEEDBACK: red damage flash + low-health vignette react to
##      the real HealthResource. The vignette is checked three ways - effective
##      alpha (modulate * self_modulate), TextureRect geometry, and RENDERED
##      PIXELS sampled from a real-renderer child process (tools/w6_vignette_probe
##      .tscn), because asserting a property alone let a self_modulate=0 node pass.
##      HealthPanel is checked by source scan + is_processing(), not by a counter.
##   7. PER-FRAME ALLOCATION: while idle, node count and VFX spawn counters
##      must not grow (nothing is allocated / instantiated per frame).
##   8. DIFFICULTY GUARD: enemy / player stat resources stay at or below the
##      measured baseline (no difficulty creep, no forced-loss mechanics).
##   9. DOOR AFFORDANCE: a door shows its approach hint when the player stands
##      on it (room-to-room transition polish).
##
## W6 fix round 2 (critique follow-up) adds: section 0 boot-time budget state
## (F5/F6), 2b room_1 third-wing variety (MEDIUM-4), 3b pool cap/trim (F4),
## 6b ambient tint / additive VFX / HUD low-HP state / dead art (L-1..L-4,
## LOW-1), the time-sliced live decoration check (F2) and the door hint
## animation + arena-lock checks in section 9 (LOW-1/LOW-3).
##
## Run:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . \
##       res://tools/w6_polish_test.tscn
## Prints W6_POLISH_PASS / W6_POLISH_FAIL, exit code 0 / 1.

const ROOM_START_PATH := "res://addons/top_down/scenes/levels/room_start.tscn"
const ROOM_0_PATH := "res://addons/top_down/scenes/levels/room_0.tscn"
const ROOM_1_PATH := "res://addons/top_down/scenes/levels/room_1.tscn"
const BOOT_PRELOAD_PATH := "res://addons/top_down/resources/PreloadResource/boot_load_resource.tres"
const TRANSITION_MANAGER_SCRIPT := "res://addons/top_down/scripts/game/TransitionManager.gd"
const VFX_BUDGET_SCRIPT := "res://addons/top_down/scripts/vfx/VfxBudget.gd"
const MUZZLE_SCRIPT := "res://addons/top_down/scripts/vfx/MuzzleFlash.gd"
const IMPACT_SCRIPT := "res://addons/top_down/scripts/weapon_system/projectile/ProjectileImpact.gd"
const DOOR_SCENE_PATH := "res://addons/top_down/scenes/obstacles/door.tscn"
const MUZZLE_SCENE_PATH := "res://addons/top_down/scenes/vfx/muzzle_flash.tscn"
const HIT_SPARK_SCENE_PATH := "res://addons/top_down/scenes/vfx/hit_spark.tscn"
const DECAL_CRACK_SCENE_PATH := "res://addons/top_down/scenes/props/decal_crack.tscn"
## Dead art shipped in the APK (W6 scene critique LOW-1): unreferenced texture.
## Either delete it or reference it - this test fails while it exists AND is
## referenced by nothing.
const DEAD_ART_PATH := "res://addons/top_down/assets/images/props/decal_crack_1.png"
const ACTION_RES_PATH := "res://addons/top_down/resources/global_resources/action_resource.tres"
const PLAYER_REF_PATH := "res://addons/top_down/resources/ReferenceNodeResources/player_reference.tres"
const WEAPON_DB_PATH := "res://addons/top_down/resources/ItemCollectionResource/weapon_database.tres"
## The test equips and shoots the assault rifle, so the pooling section measures
## the resource that combat path actually uses (the W6 review noted the pistol's
## resource was the one being exercised).
const BULLET_RES_PATH := "res://addons/top_down/resources/InstanceResources/projectiles/assault_bullet_instance_resource.tres"
const BULLET_SCENE_PATH := "res://addons/top_down/scenes/projectiles/bullet.tscn"
## Every script directory the parse gate walks. The W6 review found a boot-time
## GDScript literal error in addons/great_games_library/testing/CykTest.gd that
## the old gate could not see because it only walked addons/top_down/scripts.
const SCRIPT_ROOTS: Array[String] = [
	"res://addons/top_down/scripts",
	"res://addons/great_games_library",
	"res://tools",
]
const HEALTH_PANEL_SCRIPT := "res://addons/top_down/scripts/ui/game_screen/HealthPanel.gd"
const PLAYER_HEALTH_PATH := "res://addons/top_down/resources/health_resource/player_health.tres"
const VIGNETTE_PROBE_SCENE := "res://tools/w6_vignette_probe.tscn"
const VIGNETTE_PROBE_IMAGE := "w6_vignette_probe.png"
const FLOOR_BASE_LAYER_PATH := "Background/FloorLayer"

## Baseline difficulty measured at HEAD 9d0f97c (must not creep upward).
const BASE_PLAYER_MAX_HP := 50.0
const BASE_PLAYER_MAX_SPEED := 60.0
const BASE_PLAYER_ACCEL := 200.0
const BASE_ZOMBIE_MAX_SPEED := 40.0
const BASE_ZOMBIE_ACCEL := 100.0

## Authored counts are 9 props / 14 floor tiles (room_start) and 12 / 18
## (room_0). The thresholds sit just under the authored values so a silent
## placement regression fails the run instead of quietly thinning the room.
const MIN_PROPS := 8
const MIN_PROP_KINDS := 3
const MIN_FLOOR_TILES := 12
const MAX_LIGHTS := 8
## A floor-detail tile must repaint at least this many pixels of its 32x32 cell
## compared with the base tile underneath it (the shipped W6 set managed 16-21).
const MIN_FLOOR_ART_DELTA := 60
## Two rooms may share props, but not most of them.
const MAX_SHARED_KIND_RATIO := 0.6

var _fails := 0
var _parse_checked := 0
var _parse_failed := 0
var _budget: Node = null


func _expect(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
		print("W6_FAIL: ", what)
	else:
		print("W6_OK: ", what)


func _info(what: String) -> void:
	print("W6_INFO ", what)


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _ready() -> void:
	get_tree().create_timer(180.0).timeout.connect(func() -> void:
		print("W6_POLISH_FAIL watchdog timeout")
		get_tree().quit(1))
	_run()


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------

func _collect_gd(base: String, out: Array[String]) -> void:
	var d := DirAccess.open(base)
	if d == null:
		return
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if n.begins_with("."):
			pass
		elif d.current_is_dir():
			_collect_gd(base.path_join(n), out)
		elif n.ends_with(".gd"):
			out.append(base.path_join(n))
		n = d.get_next()
	d.list_dir_end()


func _script_parse_gate() -> void:
	var files: Array[String] = []
	var root := DirAccess.open("res://")
	_expect(root != null, "res:// accessible")
	if root != null:
		root.list_dir_begin()
		var n := root.get_next()
		while n != "":
			if not root.current_is_dir() and n.ends_with(".gd"):
				files.append("res://" + n)
			n = root.get_next()
		root.list_dir_end()
	for root_path in SCRIPT_ROOTS:
		_collect_gd(root_path, files)
	_info("parse gate scripts=%d roots=%s" % [files.size(), ", ".join(SCRIPT_ROOTS)])
	for f in files:
		_parse_checked += 1
		var scr: Object = load(f)
		if scr == null:
			_parse_failed += 1
			print("W6_FAIL: script did not load (parse error): ", f)
			continue
		if scr is GDScript and not (scr as GDScript).can_instantiate():
			_parse_failed += 1
			print("W6_FAIL: script cannot instantiate: ", f)
	_expect(_parse_failed == 0, "SCRIPT_PARSE gate (%d scripts, %d failed)" % [_parse_checked, _parse_failed])


func _count_lights(node: Node) -> int:
	var total := 0
	if node is PointLight2D:
		total += 1
	for c in node.get_children():
		total += _count_lights(c)
	return total


func _iv(obj: Object, prop: String) -> int:
	# Safe int read: -1 when the property does not exist (missing counter is a
	# FAIL, but must not abort the run with an invalid int(null) conversion).
	if obj == null:
		return -1
	var v: Variant = obj.get(prop)
	return int(v) if v != null else -1


## Reads a res:// script file as text ("" when missing). Used by the source-scan
## assertions (typed budget refs, transition pool-trim wiring, hint animation).
func _read_script(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()


func _find_animation_player(root: Node, anim: StringName) -> AnimationPlayer:
	for c in root.get_children():
		if c is AnimationPlayer and (c as AnimationPlayer).has_animation(anim):
			return c as AnimationPlayer
		var found := _find_animation_player(c, anim)
		if found != null:
			return found
	return null


func _script_file(node: Node) -> String:
	var s: Script = node.get_script()
	return s.resource_path.get_file() if s != null else ""


func _find_by_script(node: Node, file_name: String) -> Node:
	if _script_file(node) == file_name:
		return node
	for c in node.get_children():
		var found := _find_by_script(c, file_name)
		if found != null:
			return found
	return null


func _collect_by_script(node: Node, file_name: String, out: Array[Node]) -> void:
	if _script_file(node) == file_name:
		out.append(node)
	for c in node.get_children():
		_collect_by_script(c, file_name, out)


## Builds a room OFF-TREE (no physics, no player spawn), runs its decorator and
## returns a structural fingerprint of the decoration.
func _decor_fingerprint(room_path: String) -> Dictionary:
	var room: Node = (load(room_path) as PackedScene).instantiate()
	var decor: Node2D = room.get_node_or_null("Decor")
	var floor_layer: TileMapLayer = room.get_node_or_null("Background/FloorDecorLayer")
	var decorator: Node = room.get_node_or_null("Decor/RoomDecorator")
	if decorator != null and decorator.has_method("build"):
		decorator.call("build")
	var props: Array[String] = []
	var kinds := {}
	if decor != null:
		for c in decor.get_children():
			if c.name == "RoomDecorator":
				continue
			var p: Vector2 = (c as Node2D).position
			var kind: String = c.scene_file_path.get_file()
			if kind.is_empty():
				kind = c.name
			kinds[kind] = int(kinds.get(kind, 0)) + 1
			props.append("%s|%d,%d" % [kind, roundi(p.x), roundi(p.y)])
	props.sort()
	var cells: Array[String] = []
	var base_conflicts := 0
	var min_art_delta := 1 << 30
	var negative_z := 0
	if decor != null:
		for c in decor.get_children():
			if c.name == "RoomDecorator":
				continue
			# A prop with a negative z_index is drawn behind the opaque floor
			# layer (the shipped decals used z_index=-1 and were invisible for
			# 44% of room_start's props).
			if (c as CanvasItem).z_index < 0:
				negative_z += 1
	if floor_layer != null:
		var base_layer: TileMapLayer = room.get_node_or_null(FLOOR_BASE_LAYER_PATH)
		for cell in floor_layer.get_used_cells():
			var atlas: Vector2i = floor_layer.get_cell_atlas_coords(cell)
			cells.append("%d,%d,a%d:%d" % [cell.x, cell.y,
				floor_layer.get_cell_source_id(cell), atlas.x * 100 + atlas.y])
			# A "detail" tile that repeats the tile already painted underneath it
			# is a silent no-op - room_start authored 14 details and 6 of them
			# changed nothing.
			if base_layer == null:
				continue
			if floor_layer.get_cell_source_id(cell) == base_layer.get_cell_source_id(cell) \
					and atlas == base_layer.get_cell_atlas_coords(cell):
				base_conflicts += 1
				continue
			min_art_delta = mini(min_art_delta, _tile_pixel_delta(
				floor_layer.tile_set, floor_layer.get_cell_source_id(cell), atlas,
				base_layer.tile_set, base_layer.get_cell_source_id(cell),
				base_layer.get_cell_atlas_coords(cell)))
	cells.sort()
	var min_spawn := 1.0e9
	var spawner: Node2D = room.get_node_or_null("PlayerSpawner")
	if decor != null and spawner != null:
		for c in decor.get_children():
			if c.name == "RoomDecorator":
				continue
			min_spawn = minf(min_spawn, (c as Node2D).position.distance_to(spawner.position))
	var lights := _count_lights(decor) if decor != null else 0
	# Placement mode + door targets are part of the fingerprint: the W6 scene
	# critique found the variety machinery (SCATTER/RING/GRID modes, per-door
	# scene targets) was authored but never exercised or asserted.
	var placement_mode := -1
	if decorator != null:
		placement_mode = int(decorator.get("placement_mode"))
	var doors := _door_targets(room)
	var fp := {
		"props": props,
		"cells": cells,
		"kinds": kinds.size(),
		"lights": lights,
		"min_spawn": min_spawn,
		"kind_set": Array(kinds.keys()),
		"base_conflicts": base_conflicts,
		"min_art_delta": min_art_delta,
		"negative_z": negative_z,
		"placement_mode": placement_mode,
		"doors": doors,
		"hash": str(props) + "#" + str(cells),
	}
	room.free()
	return fp


## tag -> scene_path of every door (SceneEntry) in a room's Behind layer.
func _door_targets(room: Node) -> Dictionary:
	var out := {}
	var behind: Node = room.get_node_or_null("Behind")
	if behind != null:
		for c in behind.get_children():
			var sp: Variant = c.get("scene_path")
			var tg: Variant = c.get("tag")
			if sp != null and tg != null:
				out[str(tg)] = str(sp)
	return out


## Reads a tile's 32x32 atlas region as an Image (null when the source cannot be
## read, e.g. a compressed texture without a CPU copy).
func _tile_image(ts: TileSet, source_id: int, atlas: Vector2i) -> Image:
	if ts == null or source_id < 0:
		return null
	var src: TileSetSource = ts.get_source(source_id)
	if not (src is TileSetAtlasSource):
		return null
	var atlas_src := src as TileSetAtlasSource
	if atlas_src.texture == null:
		return null
	var full: Image = atlas_src.texture.get_image()
	if full == null:
		return null
	var region: Rect2i = atlas_src.get_tile_texture_region(atlas, 0)
	if region.has_area() == false or region.end.x > full.get_width() or region.end.y > full.get_height():
		return null
	return full.get_region(region)


## Number of pixels a detail tile repaints compared with the tile underneath it.
## Counts only pixels the upper tile actually paints (alpha >= 0.5) whose colour
## differs from the lower one by more than a rounding step.
func _tile_pixel_delta(top_ts: TileSet, top_src: int, top_atlas: Vector2i,
		base_ts: TileSet, base_src: int, base_atlas: Vector2i) -> int:
	var top: Image = _tile_image(top_ts, top_src, top_atlas)
	var base: Image = _tile_image(base_ts, base_src, base_atlas)
	if top == null or base == null:
		return -1
	var w := mini(top.get_width(), base.get_width())
	var h := mini(top.get_height(), base.get_height())
	var differing := 0
	for y in range(h):
		for x in range(w):
			var t: Color = top.get_pixel(x, y)
			if t.a < 0.5:
				continue
			var b: Color = base.get_pixel(x, y)
			if b.a < 0.5:
				differing += 1
				continue
			if maxf(absf(t.r - b.r), maxf(absf(t.g - b.g), absf(t.b - b.b))) > 0.05:
				differing += 1
	return differing


func _kind_set(fp: Dictionary) -> Array:
	var arr: Array = fp["kind_set"].duplicate()
	arr.sort()
	return arr


## Pairwise prop-kind overlap between two fingerprints (shared / smaller set /
## ratio). Used by the three-room variety gate.
func _kind_overlap(fp_a: Dictionary, fp_b: Dictionary) -> Dictionary:
	var _shared := 0
	for k in _kind_set(fp_a):
		if _kind_set(fp_b).has(k):
			_shared += 1
	var _smaller := mini(_kind_set(fp_a).size(), _kind_set(fp_b).size())
	return {
		"shared": _shared,
		"smaller": _smaller,
		"ratio": float(_shared) / float(maxi(1, _smaller)),
	}


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

func _run() -> void:
	seed(20261215)

	# --- 1. parse gate -----------------------------------------------------
	_script_parse_gate()

	# --- 0. BOOT-TIME VFX BUDGET STATE (perf critique F5/F6) ----------------
	# Runs before any bullet / gun exists: the authored impact cap must already
	# be in effect at boot, not only after the first ProjectileImpact._ready().
	var _budget0: Node = get_node_or_null("/root/VfxBudget")
	_expect(_budget0 != null, "VfxBudget autoload present at boot")
	if _budget0 != null:
		var _impact_boot: int = int(_budget0.call("get_limit", &"impact"))
		_expect(_impact_boot == 12,
			"impact cap authored from boot, before any bullet exists (limit=%d, expect 12)" % _impact_boot)
		var _gcl: Array = ProjectSettings.get_global_class_list()
		var _vb_class := false
		for _e in _gcl:
			if str((_e as Dictionary).get("class")) == "VfxBudgetApi" \
					and str((_e as Dictionary).get("path")).ends_with("VfxBudget.gd"):
				_vb_class = true
		# NOTE: the global class is named VfxBudgetApi, NOT VfxBudget: Godot 4
		# rejects a class_name that hides an autoload singleton ("Class 'X' hides
		# an autoload singleton" parse error), and the autoload must stay named
		# VfxBudget (/root/VfxBudget). Typed dispatch is what this gate is for.
		_expect(_vb_class, "VfxBudgetApi is a registered global class (class_name, typed dispatch)")
		var _mf_src0 := _read_script(MUZZLE_SCRIPT)
		_expect(_mf_src0.contains("_budget:VfxBudgetApi"),
			"MuzzleFlash holds a typed VfxBudget reference (no dynamic .call dispatch)")
		var _pi_src0 := _read_script(IMPACT_SCRIPT)
		_expect(_pi_src0.contains("_budget:VfxBudgetApi"),
			"ProjectileImpact holds a typed VfxBudget reference (no dynamic .call dispatch)")

	# --- 2. room decoration richness / variety -----------------------------
	var fp_start_a: Dictionary = _decor_fingerprint(ROOM_START_PATH)
	var fp_start_b: Dictionary = _decor_fingerprint(ROOM_START_PATH)
	var fp_room0_a: Dictionary = _decor_fingerprint(ROOM_0_PATH)
	var fp_room0_b: Dictionary = _decor_fingerprint(ROOM_0_PATH)
	_info("room_start props=%d kinds=%d floor=%d lights=%d art_delta=%d noops=%d" % [
		fp_start_a["props"].size(), fp_start_a["kinds"], fp_start_a["cells"].size(), fp_start_a["lights"],
		int(fp_start_a["min_art_delta"]), int(fp_start_a["base_conflicts"])])
	_info("room_0     props=%d kinds=%d floor=%d lights=%d art_delta=%d noops=%d" % [
		fp_room0_a["props"].size(), fp_room0_a["kinds"], fp_room0_a["cells"].size(), fp_room0_a["lights"],
		int(fp_room0_a["min_art_delta"]), int(fp_room0_a["base_conflicts"])])

	_expect(fp_start_a["props"].size() >= MIN_PROPS,
		"room_start decorated (%d props >= %d)" % [fp_start_a["props"].size(), MIN_PROPS])
	_expect(fp_room0_a["props"].size() >= MIN_PROPS,
		"room_0 decorated (%d props >= %d)" % [fp_room0_a["props"].size(), MIN_PROPS])
	_expect(fp_start_a["kinds"] >= MIN_PROP_KINDS,
		"room_start prop variety (%d kinds >= %d)" % [fp_start_a["kinds"], MIN_PROP_KINDS])
	_expect(fp_room0_a["kinds"] >= MIN_PROP_KINDS,
		"room_0 prop variety (%d kinds >= %d)" % [fp_room0_a["kinds"], MIN_PROP_KINDS])
	_expect(fp_start_a["cells"].size() >= MIN_FLOOR_TILES,
		"room_start floor detail (%d tiles >= %d)" % [fp_start_a["cells"].size(), MIN_FLOOR_TILES])
	_expect(fp_room0_a["cells"].size() >= MIN_FLOOR_TILES,
		"room_0 floor detail (%d tiles >= %d)" % [fp_room0_a["cells"].size(), MIN_FLOOR_TILES])
	# Every detail tile must actually change the pixel under it, and repaint
	# enough of it to read (the shipped set was 16-21 px of 1024).
	_expect(int(fp_start_a["base_conflicts"]) == 0,
		"room_start floor detail never repeats the base tile (%d no-ops)" % int(fp_start_a["base_conflicts"]))
	_expect(int(fp_room0_a["base_conflicts"]) == 0,
		"room_0 floor detail never repeats the base tile (%d no-ops)" % int(fp_room0_a["base_conflicts"]))
	_expect(int(fp_start_a["min_art_delta"]) >= MIN_FLOOR_ART_DELTA,
		"room_start floor detail repaints %d px (>= %d)" % [int(fp_start_a["min_art_delta"]), MIN_FLOOR_ART_DELTA])
	_expect(int(fp_room0_a["min_art_delta"]) >= MIN_FLOOR_ART_DELTA,
		"room_0 floor detail repaints %d px (>= %d)" % [int(fp_room0_a["min_art_delta"]), MIN_FLOOR_ART_DELTA])
	_expect(int(fp_start_a["negative_z"]) == 0,
		"room_start props are not hidden behind the floor (%d with z_index<0)" % int(fp_start_a["negative_z"]))
	_expect(int(fp_room0_a["negative_z"]) == 0,
		"room_0 props are not hidden behind the floor (%d with z_index<0)" % int(fp_room0_a["negative_z"]))
	_expect(fp_start_a["lights"] >= 1 and fp_start_a["lights"] <= MAX_LIGHTS,
		"room_start lights in budget (%d)" % fp_start_a["lights"])
	_expect(fp_room0_a["lights"] >= 1 and fp_room0_a["lights"] <= MAX_LIGHTS,
		"room_0 lights in budget (%d)" % fp_room0_a["lights"])
	_expect(str(fp_start_a["hash"]) == str(fp_start_b["hash"]), "room_start decoration deterministic")
	_expect(str(fp_room0_a["hash"]) == str(fp_room0_b["hash"]), "room_0 decoration deterministic")
	_expect(str(fp_start_a["hash"]) != str(fp_room0_a["hash"]),
		"room fingerprints differ (structural variety)")
	_expect(_kind_set(fp_start_a) != _kind_set(fp_room0_a),
		"rooms use different prop sets %s vs %s" % [str(_kind_set(fp_start_a)), str(_kind_set(fp_room0_a))])
	# ... and not just a different *order*: the W6 review measured 4 of 5 kinds
	# shared, i.e. the "variety" was mostly the same props recoloured.
	var _shared := 0
	for k in _kind_set(fp_start_a):
		if _kind_set(fp_room0_a).has(k):
			_shared += 1
	var _smaller := mini(_kind_set(fp_start_a).size(), _kind_set(fp_room0_a).size())
	var _ratio := float(_shared) / float(maxi(1, _smaller))
	_info("prop kind overlap %d/%d = %.2f" % [_shared, _smaller, _ratio])
	_expect(_ratio <= MAX_SHARED_KIND_RATIO,
		"rooms do not share most prop kinds (%.2f <= %.2f)" % [_ratio, MAX_SHARED_KIND_RATIO])
	_expect(fp_start_a["min_spawn"] >= 14.0,
		"room_start decor keeps spawn clear (%.0f px)" % fp_start_a["min_spawn"])
	_expect(fp_room0_a["min_spawn"] >= 14.0,
		"room_0 decor keeps spawn clear (%.0f px)" % fp_room0_a["min_spawn"])

	# --- 2b. room_1: third arena wing (scene critique MEDIUM-4) -------------
	# The variety machinery (placement modes, per-room prop sets, door targets)
	# existed but only two rooms shipped. room_1 must be a real third room:
	# decorated, deterministic, structurally distinct, and reachable.
	var _room1_exists := FileAccess.file_exists(ROOM_1_PATH)
	_expect(_room1_exists, "room_1.tscn exists (third arena wing)")
	if _room1_exists:
		var fp_room1_a: Dictionary = _decor_fingerprint(ROOM_1_PATH)
		var fp_room1_b: Dictionary = _decor_fingerprint(ROOM_1_PATH)
		_info("room_1     props=%d kinds=%d floor=%d lights=%d art_delta=%d noops=%d mode=%d" % [
			fp_room1_a["props"].size(), fp_room1_a["kinds"], fp_room1_a["cells"].size(),
			fp_room1_a["lights"], int(fp_room1_a["min_art_delta"]),
			int(fp_room1_a["base_conflicts"]), int(fp_room1_a["placement_mode"])])
		_expect(fp_room1_a["props"].size() >= MIN_PROPS,
			"room_1 decorated (%d props >= %d)" % [fp_room1_a["props"].size(), MIN_PROPS])
		_expect(fp_room1_a["kinds"] >= MIN_PROP_KINDS,
			"room_1 prop variety (%d kinds >= %d)" % [fp_room1_a["kinds"], MIN_PROP_KINDS])
		_expect(fp_room1_a["cells"].size() >= MIN_FLOOR_TILES,
			"room_1 floor detail (%d tiles >= %d)" % [fp_room1_a["cells"].size(), MIN_FLOOR_TILES])
		_expect(int(fp_room1_a["base_conflicts"]) == 0,
			"room_1 floor detail never repeats the base tile (%d no-ops)" % int(fp_room1_a["base_conflicts"]))
		_expect(int(fp_room1_a["min_art_delta"]) >= MIN_FLOOR_ART_DELTA,
			"room_1 floor detail repaints %d px (>= %d)" % [int(fp_room1_a["min_art_delta"]), MIN_FLOOR_ART_DELTA])
		_expect(int(fp_room1_a["negative_z"]) == 0,
			"room_1 props are not hidden behind the floor (%d with z_index<0)" % int(fp_room1_a["negative_z"]))
		_expect(int(fp_room1_a["lights"]) <= MAX_LIGHTS,
			"room_1 lights in budget (%d)" % int(fp_room1_a["lights"]))
		_expect(str(fp_room1_a["hash"]) == str(fp_room1_b["hash"]), "room_1 decoration deterministic")
		_expect(str(fp_room1_a["hash"]) != str(fp_start_a["hash"])
				and str(fp_room1_a["hash"]) != str(fp_room0_a["hash"]),
			"room_1 fingerprint differs from both existing rooms")
		_expect(fp_room1_a["min_spawn"] >= 14.0,
			"room_1 decor keeps spawn clear (%.0f px)" % fp_room1_a["min_spawn"])
		# Pairwise kind overlap across ALL THREE rooms, not just one pair.
		var _pairs := [
			["start", "room_0", fp_start_a, fp_room0_a],
			["start", "room_1", fp_start_a, fp_room1_a],
			["room_0", "room_1", fp_room0_a, fp_room1_a],
		]
		for _pair in _pairs:
			var _ov := _kind_overlap(_pair[2], _pair[3])
			_info("kind overlap %s/%s %d/%d = %.2f" % [
				_pair[0], _pair[1], int(_ov["shared"]), int(_ov["smaller"]), float(_ov["ratio"])])
			_expect(float(_ov["ratio"]) <= MAX_SHARED_KIND_RATIO,
				"%s/%s do not share most prop kinds (%.2f <= %.2f)" % [
					_pair[0], _pair[1], float(_ov["ratio"]), MAX_SHARED_KIND_RATIO])
		# The placement-mode machinery must actually be exercised: room_1 uses
		# SCATTER (0) while room_start uses RING (1) and room_0 GRID (2).
		_expect(int(fp_room1_a["placement_mode"]) == 0,
			"room_1 exercises SCATTER placement (mode=%d, 0=SCATTER)" % int(fp_room1_a["placement_mode"]))
		# room_1 must be reachable: room_0's north door leads there and room_1's
		# south door leads back (arena loop), so the third room is not a museum.
		var _doors0: Dictionary = fp_room0_a["doors"]
		var _doors1: Dictionary = fp_room1_a["doors"]
		_expect(str(_doors0.get("north")) == ROOM_1_PATH,
			"room_0 north door leads to room_1 (got %s)" % str(_doors0.get("north")))
		_expect(str(_doors1.get("south")) == ROOM_0_PATH,
			"room_1 south door leads back to room_0 (got %s)" % str(_doors1.get("south")))
		# Boot preload must list the third room (it is shipped content).
		var _preload: Resource = load(BOOT_PRELOAD_PATH)
		var _packed: Array = [] if _preload == null else _preload.get("packed_scenes_list")
		_expect(_packed.size() >= 3 and _packed.has(ROOM_1_PATH),
			"boot preload lists %d rooms incl. room_1" % _packed.size())

	# --- live room for the gameplay-adjacent sections -----------------------
	var action_res: ActionResource = load(ACTION_RES_PATH)
	action_res.load_resource()
	_expect(InputMap.has_action(action_res.action_1_action), "actions registered (action_1)")

	var room: Node = load(ROOM_0_PATH).instantiate()
	add_child(room)
	# W6 fix round 2 (perf critique F2): the decoration must not land in a
	# single deferred frame (the shipped build() cost 11-14 ms at once). Sample
	# Decor growth per frame: props must appear across several frames and still
	# be complete well before the gameplay sections need the room.
	var _decor_live: Node = room.get_node_or_null("Decor")
	var _prev_props := 0
	var _growth_frames := 0
	var _max_per_frame := 0
	for _i in range(14):
		await _frames(1)
		var _n := 0
		if _decor_live != null:
			for _c in _decor_live.get_children():
				if _c.name != "RoomDecorator":
					_n += 1
		var _delta := maxi(0, _n - _prev_props)
		_prev_props = _n
		if _delta > 0:
			_growth_frames += 1
			_max_per_frame = maxi(_max_per_frame, _delta)
	var _live_props := _prev_props
	_info("live decoration: %d props over %d growth frames (max %d/frame)" % [
		_live_props, _growth_frames, _max_per_frame])
	_expect(_growth_frames >= 2,
		"room decoration is spread across frames (%d growth frames >= 2)" % _growth_frames)
	_expect(_max_per_frame < _live_props,
		"no single frame places the whole room (max %d of %d props)" % [_max_per_frame, _live_props])
	_expect(_live_props >= MIN_PROPS,
		"live room fully decorated within 14 frames (%d props >= %d)" % [_live_props, MIN_PROPS])

	var player_ref: ReferenceNodeResource = load(PLAYER_REF_PATH)
	var player: Node2D = player_ref.node
	_expect(player != null, "player spawned in room_0")
	if player == null:
		_finish()
		return
	var rn: ResourceNode = player.get_node("ResourceNode")
	var input_res: InputResource = rn.get_resource("input")
	var health: HealthResource = rn.get_resource("health")
	var weapon_manager: WeaponManager = player.get_node("WeaponManager")
	var db: ItemCollectionResource = load(WEAPON_DB_PATH)
	var inventory: ItemCollectionResource = rn.get_resource("weapons")
	inventory.append(db.list[2])
	await _frames(2)
	_expect(weapon_manager.current_weapon != null, "assault rifle equipped")
	if weapon_manager.current_weapon == null:
		_finish()
		return

	# --- 3. pooling counters ------------------------------------------------
	var bullet_ir: InstanceResource = load(BULLET_RES_PATH)
	_expect(_iv(bullet_ir, "pool_hits") >= 0 and _iv(bullet_ir, "pool_misses") >= 0,
		"InstanceResource exposes pool reuse counters")
	var hits0: int = _iv(bullet_ir, "pool_hits")
	var misses_cold: int = _iv(bullet_ir, "pool_misses")
	var spawned: Array[Node] = []
	for i in range(8):
		spawned.append(bullet_ir.instance())
	await _frames(2)
	for n in spawned:
		if is_instance_valid(n) and n.get_node_or_null("PoolNode") != null:
			n.get_node("PoolNode").pool_return()
	await _frames(4)
	var misses_warm: int = _iv(bullet_ir, "pool_misses")
	for i in range(8):
		bullet_ir.instance()
	await _frames(2)
	var hits_warm: int = _iv(bullet_ir, "pool_hits") - hits0
	var misses_warm2: int = _iv(bullet_ir, "pool_misses") - misses_warm
	_info("bullet pool: cold_misses=%d reuse=%d warm_misses=%d" % [misses_cold, hits_warm, misses_warm2])
	_expect(hits_warm >= 8, "warm pool reused for 8 bullets (reuse=%d)" % hits_warm)
	_expect(misses_warm2 == 0, "warm pool caused no new instantiation (misses=%d)" % misses_warm2)

	# --- 3b. pool cap + trim (perf critique F4) ------------------------------
	# Pools used to be retained for the whole process lifetime with no cap and
	# no trim path. A cap bounds retention; trim_pools() gives room transitions
	# a way to hand the memory back.
	_expect(bullet_ir.has_method("trim_pools"), "InstanceResource exposes trim_pools()")
	_expect(_iv(bullet_ir, "max_pool_size") > 0,
		"InstanceResource exposes a pool cap (max_pool_size=%d)" % _iv(bullet_ir, "max_pool_size"))
	if bullet_ir.has_method("trim_pools") and _iv(bullet_ir, "max_pool_size") > 0:
		bullet_ir.call("trim_pools")
		await _frames(2)
		var _pool0: Array = bullet_ir.get("pool_list")
		_expect(_pool0.size() == 0, "trim_pools empties the pool (%d left)" % _pool0.size())
		# Cap behaviour: with cap=2, returning 5 nodes keeps 2 and frees the rest.
		var _saved_cap: int = int(bullet_ir.get("max_pool_size"))
		bullet_ir.set("max_pool_size", 2)
		var _capped: Array[Node] = []
		for i in range(5):
			_capped.append(bullet_ir.instance())
		await _frames(2)
		for n in _capped:
			if is_instance_valid(n) and n.get_node_or_null("PoolNode") != null:
				n.get_node("PoolNode").pool_return()
		await _frames(4)
		var _pool1: Array = bullet_ir.get("pool_list")
		_expect(_pool1.size() == 2, "pool respects max_pool_size (%d == 2)" % _pool1.size())
		var _pooled: Array = _pool1.duplicate()
		bullet_ir.call("trim_pools")
		await _frames(2)
		var _all_freed := true
		for n in _pooled:
			if is_instance_valid(n):
				_all_freed = false
		_expect(_all_freed, "trim_pools frees the pooled nodes")
		bullet_ir.set("max_pool_size", _saved_cap)
		# Transition wiring: leaving a room must trim the shared pools, so a
		# long session cannot accumulate pooled nodes across every room.
		var _pr: Resource = load(BOOT_PRELOAD_PATH)
		_expect(_pr != null and _pr.has_method("trim_all_pools"),
			"PreloadResource exposes trim_all_pools()")
		var _tm_src := _read_script(TRANSITION_MANAGER_SCRIPT)
		_expect(_tm_src.contains("trim_all_pools"),
			"room transitions trim instance pools (TransitionManager wiring)")

	# --- 4. VFX budget cap --------------------------------------------------
	_budget = get_node_or_null("/root/VfxBudget")
	_expect(_budget != null, "VfxBudget autoload exists")
	if _budget != null:
		_budget.call("set_limit", &"w6test", 3)
		var acquired := 0
		for i in range(6):
			if bool(_budget.call("try_acquire", &"w6test")):
				acquired += 1
		_expect(acquired == 3, "VfxBudget denies beyond limit (acquired=%d)" % acquired)
		_expect(int(_budget.call("active_count", &"w6test")) == 3, "VfxBudget tracks 3 active")
		_expect(int(_budget.call("denied_count", &"w6test")) == 3, "VfxBudget counts 3 denials")
		_budget.call("release", &"w6test")
		_budget.call("release", &"w6test")
		_expect(bool(_budget.call("try_acquire", &"w6test")), "VfxBudget release frees a slot")
		_budget.call("reset_key", &"w6test")
		# Denial has to be observable on a *production* key too, not just the
		# synthetic one above - the W6 review found spawned_count / denied_count
		# had no reader anywhere in the repo.
		var impact_limit: int = int(_budget.call("get_limit", &"impact"))
		var impact_active0: int = int(_budget.call("active_count", &"impact"))
		var impact_spawned0: int = int(_budget.call("spawned_count", &"impact"))
		var impact_got := 0
		for i in range(impact_limit + 3):
			if bool(_budget.call("try_acquire", &"impact")):
				impact_got += 1
		_expect(impact_got == impact_limit - impact_active0,
			"impact key caps at its limit (%d acquired of %d attempts, limit %d)"
			% [impact_got, impact_limit + 3, impact_limit])
		_expect(int(_budget.call("denied_count", &"impact")) == impact_limit + 3 - impact_got,
			"impact key counts denials (%d)" % int(_budget.call("denied_count", &"impact")))
		_expect(int(_budget.call("spawned_count", &"impact")) == impact_spawned0 + impact_got,
			"impact key counts accepted spawns (%d)" % impact_got)
		for i in range(impact_got):
			_budget.call("release", &"impact")
		_expect(int(_budget.call("active_count", &"impact")) == impact_active0,
			"impact key returns to its baseline active count")
		_budget.call("reset_key", &"impact")
		_info("vfx budget snapshot=%s" % str(_budget.call("snapshot")))

		# attach() must reclaim a slot even when the node never reaches the scene
		# tree (InstanceResource.instance() only queues add_child, so a dead
		# room-scoped parent used to leak the slot for the whole session).
		var orphan := Node2D.new()
		_budget.call("set_limit", &"w6orphan", 1)
		_expect(bool(_budget.call("try_acquire", &"w6orphan")), "orphan probe acquired the only slot")
		_budget.call("attach", orphan, &"w6orphan")
		orphan.free()  # freed before it was ever added -> watchdog must release
		for i in range(6):
			await _frames(2)
		_expect(int(_budget.call("active_count", &"w6orphan")) == 0,
			"attach() releases the slot when an off-tree node is freed (%d active)"
			% int(_budget.call("active_count", &"w6orphan")))
		_expect(bool(_budget.call("try_acquire", &"w6orphan")),
			"slot is usable again after the orphan was freed")
		_budget.call("reset_key", &"w6orphan")

	# --- 5. muzzle flash + hit spark ---------------------------------------
	var muzzle: Node = weapon_manager.current_weapon.get_node_or_null("MuzzleFlash")
	_expect(muzzle != null, "gun owns a MuzzleFlash component")
	if muzzle != null and _budget != null:
		_expect(muzzle.get("flash_instance_resource") != null, "MuzzleFlash has an effect resource")
		var before: int = int(muzzle.get("flashes_spawned"))
		input_res.set_aim_direction(Vector2.RIGHT)
		Input.action_press(action_res.action_1_action)
		await _frames(40)
		Input.action_release(action_res.action_1_action)
		await _frames(2)
		var after: int = int(muzzle.get("flashes_spawned"))
		_expect(after > before, "muzzle flash spawned while shooting (%d -> %d)" % [before, after])
		var limit: int = int(_budget.call("get_limit", &"muzzle"))
		_expect(limit > 0, "muzzle flash has a budget limit (%d)" % limit)
		var active: int = int(_budget.call("active_count", &"muzzle"))
		_expect(active <= limit, "active muzzle flashes within budget (%d <= %d)" % [active, limit])
		await _frames(40)
		_expect(int(_budget.call("active_count", &"muzzle")) == 0,
			"muzzle flash budget released back (%d)" % int(_budget.call("active_count", &"muzzle")))
		# Denials must be visible on the component, not only inside the budget:
		# occupy the only slot by hand, keep firing, and the component's own
		# flashes_denied counter has to move (before this it had no reader).
		var saved_limit: int = int(_budget.call("get_limit", &"muzzle"))
		_budget.call("set_limit", &"muzzle", 1)
		var occupied: bool = bool(_budget.call("try_acquire", &"muzzle"))
		var denied0: int = int(muzzle.get("flashes_denied"))
		if occupied:
			input_res.set_aim_direction(Vector2.RIGHT)
			Input.action_press(action_res.action_1_action)
			await _frames(24)
			Input.action_release(action_res.action_1_action)
			await _frames(2)
		var denied1: int = int(muzzle.get("flashes_denied"))
		if occupied:
			_budget.call("release", &"muzzle")
		_budget.call("set_limit", &"muzzle", saved_limit)
		_expect(occupied and denied1 > denied0,
			"MuzzleFlash counts budget denials (%d -> %d)" % [denied0, denied1])
		input_res.set_aim_direction(Vector2.ZERO)

	var bullet_probe: Node = (load(BULLET_SCENE_PATH) as PackedScene).instantiate()
	var impact_node: Node = _find_by_script(bullet_probe, "ProjectileImpact.gd")
	_expect(impact_node != null, "bullet has a ProjectileImpact component")
	if impact_node != null:
		var ir: InstanceResource = impact_node.get("impact_instance_resource")
		_expect(ir != null and str(ir.scene_path).contains("hit_spark"),
			"bullet impact uses the dedicated hit spark (%s)" % (str(ir.scene_path) if ir else "null"))
	bullet_probe.free()

	# --- 6. HUD damage feedback --------------------------------------------
	var fx: CanvasLayer = room.get_node("ScreenEffects")
	var dmg_flash: ColorRect = fx.get_node_or_null("DamageFlash")
	_expect(dmg_flash != null, "ScreenEffects has a DamageFlash layer")
	if dmg_flash != null:
		var ap: AnimationPlayer = _find_animation_player(fx, &"red_flash")
		_expect(ap != null and ap.has_animation(&"red_flash"), "DamageFlash has a red_flash animation")
		health.add_hp(-8.0)
		await _frames(2)
		var playing := (ap != null and (ap.current_animation == &"red_flash" or ap.is_playing())) \
			or dmg_flash.color.a > 0.05
		_expect(playing, "taking damage triggers the red damage flash")

	var vignette: CanvasItem = fx.get_node_or_null("Vignette")
	_expect(vignette != null, "ScreenEffects has a low-health vignette")
	if vignette != null:
		# A CanvasItem's effective alpha is modulate * self_modulate. The shipped
		# scene carried self_modulate = Color(1, 1, 1, 0), which multiplied the
		# script-driven modulate.a straight back to zero - invisible in play, and
		# invisible to a test that only read modulate.a. Assert the product.
		_expect(vignette.self_modulate.a > 0.99,
			"vignette keeps an opaque self_modulate (%.2f)" % vignette.self_modulate.a)
		health.hp = health.max_hp
		health.add_hp(-(health.max_hp * 0.85))
		await _frames(20)
		var low_alpha: float = vignette.modulate.a * vignette.self_modulate.a
		health.add_hp(health.max_hp)
		await _frames(40)
		var full_alpha: float = vignette.modulate.a * vignette.self_modulate.a
		_info("vignette effective alpha low=%.2f full=%.2f" % [low_alpha, full_alpha])
		_expect(low_alpha > 0.05, "low HP shows the vignette (%.2f)" % low_alpha)
		_expect(full_alpha < 0.01, "full HP hides the vignette (%.2f)" % full_alpha)
		# Geometry: a tiled 96x96 gradient repeats over the screen instead of
		# darkening its edges once.
		var vig_rect := vignette as TextureRect
		if vig_rect != null:
			_expect(vig_rect.stretch_mode != TextureRect.STRETCH_TILE,
				"vignette is not tiled across the screen (stretch_mode=%d)" % vig_rect.stretch_mode)
			_expect(vig_rect.texture != null
					and vig_rect.texture.get_width() == vig_rect.texture.get_height(),
					"vignette texture is square (radial gradient stays circular)")
		# And the check that would have caught the original bug: real pixels.
		await _vignette_pixel_check()

	var hud_panel: Node = room.get_node_or_null("UI/VBoxContainer/HealthPanel")
	_expect(hud_panel != null, "HUD health panel present")
	if hud_panel != null:
		# The old assertion read a `tweens_created` counter that nothing ever
		# wrote, so it could not fail. Two falsifiable checks instead: the script
		# allocates no Tween at all, and its per-frame chase really does stop.
		var src_text := ""
		var f := FileAccess.open(HEALTH_PANEL_SCRIPT, FileAccess.READ)
		if f != null:
			# Scan the executable lines only - the file's own doc comment names
			# the API it deliberately avoids.
			while not f.eof_reached():
				var line: String = f.get_line().lstrip(" \t")
				if line.begins_with("#"):
					continue
				src_text += line + "\n"
			f.close()
		_expect(src_text.length() > 0, "HealthPanel source readable")
		_expect(not src_text.contains("create_tween("),
			"HealthPanel allocates no Tween per hit (source scan)")
		_expect(not hud_panel.is_processing(), "HealthPanel idle with processing off")
		for i in range(3):
			health.add_hp(-3.0)
			await _frames(2)
		_expect(hud_panel.is_processing(), "HealthPanel processes while the bars chase")
		await _frames(60)
		_expect(not hud_panel.is_processing(), "HealthPanel stops processing once settled")

	# --- 6b. ambient depth / additive VFX / HUD state / dead art ------------
	# L-1 (visual critique): the world canvas needs an ambient tint so the
	# torch / door lights read as light sources instead of flat overlays.
	var _ambient: CanvasModulate = room.get_node_or_null("AmbientModulate")
	_expect(_ambient != null, "room has an ambient CanvasModulate (depth cue)")
	if _ambient != null:
		_expect(_ambient.color.r < 0.95,
			"ambient modulate darkens the world (r=%.2f < 0.95)" % _ambient.color.r)
	# L-2 (visual critique): muzzle flash and hit spark are light, not paint -
	# they must render additive instead of alpha-blending grey over the floor.
	for _vfx_path in [MUZZLE_SCENE_PATH, HIT_SPARK_SCENE_PATH]:
		var _vfx_inst: Node = (load(_vfx_path) as PackedScene).instantiate()
		var _vfx_spr: Sprite2D = _vfx_inst.get_node_or_null("Sprite2D")
		# 1 == BLEND_MODE_ADD (Godot 4.7 exposes no CanvasItem.BLEND_MODE_* member;
		# the .tscn stores the same literal).
		var _additive: bool = _vfx_spr != null and _vfx_spr.material != null \
			and (_vfx_spr.material as CanvasItemMaterial).blend_mode == 1
		_expect(_additive, "%s renders additive" % _vfx_path.get_file())
		_vfx_inst.free()
	# L-4 (visual critique): the door hint must draw above actors, not behind
	# them (it lives under Behind, so relative z put it behind the Front layer).
	var _door_inst: Node = (load(DOOR_SCENE_PATH) as PackedScene).instantiate()
	var _hint_spr: Sprite2D = _door_inst.get_node_or_null("Hint")
	_expect(_hint_spr != null and not _hint_spr.z_as_relative and _hint_spr.z_index > 0,
		"door hint draws above actors (z_index=%d z_as_relative=%s)" % [
			_hint_spr.z_index if _hint_spr != null else -1,
			str(_hint_spr.z_as_relative) if _hint_spr != null else "?"])
	_door_inst.free()
	# L-3 (visual critique): the health label carries a low-HP state colour.
	# A colour swap is not a tween - the no-Tween-per-hit property is untouched.
	if hud_panel != null:
		var _hp_label: Label = hud_panel.get("label")
		_expect(_hp_label != null, "HealthPanel exposes its label")
		if _hp_label != null:
			health.add_hp(health.max_hp)
			await _frames(2)
			_expect(not _hp_label.has_theme_color_override("font_color"),
				"full-HP label carries no state override")
			health.add_hp(-(health.max_hp * 0.9))
			await _frames(2)
			_expect(_hp_label.has_theme_color_override("font_color"),
				"low HP tints the health label")
			var _lc: Color = _hp_label.get_theme_color("font_color")
			_info("low-HP label colour %s" % str(_lc))
			_expect(_lc.r > 0.8 and _lc.g < 0.6,
				"low-HP label reads as danger (r=%.2f g=%.2f)" % [_lc.r, _lc.g])
			health.add_hp(health.max_hp)
			await _frames(2)
			_expect(not _hp_label.has_theme_color_override("font_color"),
				"full-HP label override cleared again")
	# LOW-1 (scene critique): dead art must not ship in the APK. decal_crack_1
	# was unreferenced; either delete it or reference it from a scene.
	var _dead_exists := FileAccess.file_exists(DEAD_ART_PATH)
	if _dead_exists:
		var _crack_src := _read_script(DECAL_CRACK_SCENE_PATH)
		_expect(_crack_src.contains("decal_crack_1"),
			"decal_crack_1.png is referenced (dead art must not ship)")
	else:
		_expect(true, "decal_crack_1.png removed (dead art no longer ships)")

	# --- 7. per-frame allocation while idle ---------------------------------
	await _frames(30)
	var muzzle_idle_before: int = int(_budget.call("spawned_count", &"muzzle")) if _budget != null else 0
	var nodes_before: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	await _frames(60)
	var nodes_after: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var muzzle_idle_after: int = int(_budget.call("spawned_count", &"muzzle")) if _budget != null else 0
	_info("idle window: nodes %d -> %d, muzzle spawns %d -> %d" % [
		nodes_before, nodes_after, muzzle_idle_before, muzzle_idle_after])
	_expect(muzzle_idle_after == muzzle_idle_before, "idle frames spawn no muzzle VFX")
	_expect(nodes_after <= nodes_before,
		"idle frames allocate no nodes (%d -> %d)" % [nodes_before, nodes_after])

	# --- 8. difficulty guard ------------------------------------------------
	# Player mobility is asserted with EXACT equality: a nerf (max_speed 60 -> 20)
	# is a difficulty increase, and the old `<=` form printed "player speed
	# unchanged (20)" while passing. Enemy mobility keeps the one-directional
	# `<=` (a slower zombie is not a difficulty risk).
	var player_stats: Resource = load("res://addons/top_down/resources/ActorStatsResource/player_stats.tres")
	var zombie_stats: Resource = load("res://addons/top_down/resources/ActorStatsResource/zombie_stats.tres")
	_expect(absf(float(player_stats.get("max_speed")) - BASE_PLAYER_MAX_SPEED) < 0.001,
		"player speed unchanged (%.0f == %.0f)" % [float(player_stats.get("max_speed")), BASE_PLAYER_MAX_SPEED])
	_expect(absf(float(player_stats.get("acceleration")) - BASE_PLAYER_ACCEL) < 0.001,
		"player accel unchanged (%.0f == %.0f)" % [float(player_stats.get("acceleration")), BASE_PLAYER_ACCEL])
	_expect(float(zombie_stats.get("max_speed")) <= BASE_ZOMBIE_MAX_SPEED,
		"zombie speed not increased (%.0f <= %.0f)" % [float(zombie_stats.get("max_speed")), BASE_ZOMBIE_MAX_SPEED])
	_expect(float(zombie_stats.get("acceleration")) <= BASE_ZOMBIE_ACCEL,
		"zombie accel not increased (%.0f <= %.0f)" % [float(zombie_stats.get("acceleration")), BASE_ZOMBIE_ACCEL])
	# Authored resource first, then the live one: an earlier section of this test
	# damages the player, so reading only the runtime resource could mask a change
	# to the shipped baseline.
	var authored_health: HealthResource = load(PLAYER_HEALTH_PATH)
	_expect(authored_health != null and authored_health.max_hp >= BASE_PLAYER_MAX_HP,
		"authored player max HP not reduced (%.0f)" % (authored_health.max_hp if authored_health else -1.0))
	_expect(health.max_hp >= BASE_PLAYER_MAX_HP,
		"player max HP not reduced (%.0f)" % health.max_hp)

	# --- 9. door approach affordance ----------------------------------------
	# Free the spawner first: standing on a door would otherwise start a real
	# scene transition (PlayerSpawner listens to the transition signal).
	var spawner_node: Node = room.get_node_or_null("PlayerSpawner")
	if spawner_node != null:
		spawner_node.free()
	var affordances: Array[Node] = []
	_collect_by_script(room, "DoorAffordance.gd", affordances)
	_expect(affordances.size() > 0, "doors carry a DoorAffordance component (%d)" % affordances.size())
	var hinted := false
	var hinted_aff: Node = null
	for aff in affordances:
		var area: Node = aff.get("area")
		if area == null or not (area is Node2D):
			continue
		player.global_position = (area as Node2D).global_position
		for k in range(6):
			await _frames(3)
			if bool(aff.get("hint_visible")):
				hinted = true
				hinted_aff = aff
				break
		if hinted:
			break
	_expect(hinted, "standing on a door shows its approach hint")

	# LOW-1 (scene critique): the hint strip must actually animate - the shipped
	# door_hint_strip2.png frame 1 was authored but never displayed.
	if hinted and hinted_aff != null:
		var _hint_node: Node = hinted_aff.get("hint")
		var _hint_frames := {}
		if _hint_node != null:
			for k in range(50):
				await _frames(1)
				_hint_frames[int(_hint_node.get("frame"))] = true
		_info("door hint frames seen: %s" % str(_hint_frames.keys()))
		_expect(_hint_frames.size() >= 2,
			"door hint strip animates (%d distinct frames >= 2)" % _hint_frames.size())

	# LOW-3 (scene critique): the door affordance must respect the arena lock -
	# while the fight bool is true the exits are blocked, so the hint must not
	# promise an exit that does not exist.
	var _wired: Array[Node] = []
	for aff in affordances:
		if aff.get("fight_bool_resource") != null:
			_wired.append(aff)
	_expect(_wired.size() > 0,
		"arena doors wire the affordance to the fight bool (%d wired)" % _wired.size())
	if _wired.size() > 0:
		var _waff: Node = _wired[0]
		var _warea: Node = _waff.get("area")
		var _wfight: Resource = _waff.get("fight_bool_resource")
		if _warea != null and _wfight != null:
			player.global_position = (_warea as Node2D).global_position
			await _frames(4)
			_wfight.set_value(true)
			await _frames(8)
			_expect(not bool(_waff.get("hint_visible")),
				"arena lock suppresses the door hint while the player stands on it")
			_wfight.set_value(false)
			await _frames(8)
			_expect(bool(_waff.get("hint_visible")),
				"door hint returns when the arena unlocks")

	_finish()


## Renders the vignette in a child Godot process with a REAL renderer and samples
## the saved frame. This test itself runs --headless (dummy renderer, no pixels),
## which is exactly how a vignette that rendered nothing passed every property
## assertion in the W6 baseline.
func _vignette_pixel_check() -> void:
	var exe: String = OS.get_executable_path()
	if exe.is_empty():
		_info("vignette pixel check skipped (no engine executable path)")
		return
	var out_path: String = OS.get_user_data_dir().path_join(VIGNETTE_PROBE_IMAGE)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + VIGNETTE_PROBE_IMAGE))
	var args := PackedStringArray([
		"--path", ProjectSettings.globalize_path("res://"),
		"--fixed-fps", "60", "--rendering-driver", "opengl3",
		"--quit-after", "1800", VIGNETTE_PROBE_SCENE])
	var output := PackedStringArray()
	var code: int = OS.execute(exe, args, output, true)
	_info("vignette probe exit=%d %s" % [code, _probe_line(output)])
	if code != 0:
		_expect(false, "vignette probe rendered (exit=%d)" % code)
		return
	var img: Image = Image.load_from_file(out_path)
	if img == null:
		_expect(false, "vignette probe image readable at %s" % out_path)
		return
	# The probe clears to mid grey and the vignette colour is red, so the green /
	# blue channels carry the tint.
	var corner: Color = img.get_pixel(2, 2)
	var centre: Color = img.get_pixel(img.get_width() >> 1, img.get_height() >> 1)
	var corner_delta: float = absf(corner.g - 0.5) + absf(corner.b - 0.5)
	var centre_delta: float = absf(centre.g - 0.5) + absf(centre.b - 0.5)
	_info("vignette pixels corner=%s centre=%s" % [str(corner), str(centre)])
	_expect(corner_delta >= 0.10,
		"rendered frame darkens the corners (delta %.3f over grey)" % corner_delta)
	_expect(centre_delta <= 0.02,
		"rendered frame stays clear at the centre (delta %.3f)" % centre_delta)


func _probe_line(output: PackedStringArray) -> String:
	for line in output:
		if line.begins_with("W6_PROBE"):
			return line
	return "(no W6_PROBE line)"


func _finish() -> void:
	print("W6_SUMMARY parse_scripts=%d parse_failures=%d total_fails=%d" % [_parse_checked, _parse_failed, _fails])
	if _fails == 0:
		print("W6_POLISH_PASS")
	else:
		print("W6_POLISH_FAIL count=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)
