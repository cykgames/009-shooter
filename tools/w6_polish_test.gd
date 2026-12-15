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
##      the real HealthResource; HealthPanel reuses its tweens (no per-hit
##      Tween allocation).
##   7. PER-FRAME ALLOCATION: while idle, node count and VFX spawn counters
##      must not grow (nothing is allocated / instantiated per frame).
##   8. DIFFICULTY GUARD: enemy / player stat resources stay at or below the
##      measured baseline (no difficulty creep, no forced-loss mechanics).
##   9. DOOR AFFORDANCE: a door shows its approach hint when the player stands
##      on it (room-to-room transition polish).
##
## Run:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . \
##       res://tools/w6_polish_test.tscn
## Prints W6_POLISH_PASS / W6_POLISH_FAIL, exit code 0 / 1.

const ROOM_START_PATH := "res://addons/top_down/scenes/levels/room_start.tscn"
const ROOM_0_PATH := "res://addons/top_down/scenes/levels/room_0.tscn"
const ACTION_RES_PATH := "res://addons/top_down/resources/global_resources/action_resource.tres"
const PLAYER_REF_PATH := "res://addons/top_down/resources/ReferenceNodeResources/player_reference.tres"
const WEAPON_DB_PATH := "res://addons/top_down/resources/ItemCollectionResource/weapon_database.tres"
const BULLET_RES_PATH := "res://addons/top_down/resources/InstanceResources/projectiles/gun_bullet_instance_resource.tres"
const BULLET_SCENE_PATH := "res://addons/top_down/scenes/projectiles/bullet.tscn"
const SCRIPT_ROOT := "res://addons/top_down/scripts"

## Baseline difficulty measured at HEAD 9d0f97c (must not creep upward).
const BASE_PLAYER_MAX_HP := 50.0
const BASE_PLAYER_MAX_SPEED := 60.0
const BASE_PLAYER_ACCEL := 200.0
const BASE_ZOMBIE_MAX_SPEED := 40.0
const BASE_ZOMBIE_ACCEL := 100.0

const MIN_PROPS := 6
const MIN_PROP_KINDS := 3
const MIN_FLOOR_TILES := 12
const MAX_LIGHTS := 8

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
	_collect_gd(SCRIPT_ROOT, files)
	_info("parse gate scripts=%d" % files.size())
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
	if floor_layer != null:
		for cell in floor_layer.get_used_cells():
			var atlas: Vector2i = floor_layer.get_cell_atlas_coords(cell)
			cells.append("%d,%d,a%d:%d" % [cell.x, cell.y,
				floor_layer.get_cell_source_id(cell), atlas.x * 100 + atlas.y])
	cells.sort()
	var min_spawn := 1.0e9
	var spawner: Node2D = room.get_node_or_null("PlayerSpawner")
	if decor != null and spawner != null:
		for c in decor.get_children():
			if c.name == "RoomDecorator":
				continue
			min_spawn = minf(min_spawn, (c as Node2D).position.distance_to(spawner.position))
	var lights := _count_lights(decor) if decor != null else 0
	var fp := {
		"props": props,
		"cells": cells,
		"kinds": kinds.size(),
		"lights": lights,
		"min_spawn": min_spawn,
		"kind_set": Array(kinds.keys()),
		"hash": str(props) + "#" + str(cells),
	}
	room.free()
	return fp


func _kind_set(fp: Dictionary) -> Array:
	var arr: Array = fp["kind_set"].duplicate()
	arr.sort()
	return arr


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

func _run() -> void:
	seed(20261215)

	# --- 1. parse gate -----------------------------------------------------
	_script_parse_gate()

	# --- 2. room decoration richness / variety -----------------------------
	var fp_start_a: Dictionary = _decor_fingerprint(ROOM_START_PATH)
	var fp_start_b: Dictionary = _decor_fingerprint(ROOM_START_PATH)
	var fp_room0_a: Dictionary = _decor_fingerprint(ROOM_0_PATH)
	var fp_room0_b: Dictionary = _decor_fingerprint(ROOM_0_PATH)
	_info("room_start props=%d kinds=%d floor=%d lights=%d" % [
		fp_start_a["props"].size(), fp_start_a["kinds"], fp_start_a["cells"].size(), fp_start_a["lights"]])
	_info("room_0     props=%d kinds=%d floor=%d lights=%d" % [
		fp_room0_a["props"].size(), fp_room0_a["kinds"], fp_room0_a["cells"].size(), fp_room0_a["lights"]])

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
	_expect(fp_start_a["min_spawn"] >= 14.0,
		"room_start decor keeps spawn clear (%.0f px)" % fp_start_a["min_spawn"])
	_expect(fp_room0_a["min_spawn"] >= 14.0,
		"room_0 decor keeps spawn clear (%.0f px)" % fp_room0_a["min_spawn"])

	# --- live room for the gameplay-adjacent sections -----------------------
	var action_res: ActionResource = load(ACTION_RES_PATH)
	action_res.load_resource()
	_expect(InputMap.has_action(action_res.action_1_action), "actions registered (action_1)")

	var room: Node = load(ROOM_0_PATH).instantiate()
	add_child(room)
	await _frames(10)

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
		health.hp = health.max_hp
		health.add_hp(-(health.max_hp * 0.85))
		await _frames(20)
		var low_alpha: float = vignette.modulate.a
		health.add_hp(health.max_hp)
		await _frames(40)
		var full_alpha: float = vignette.modulate.a
		_info("vignette alpha low=%.2f full=%.2f" % [low_alpha, full_alpha])
		_expect(low_alpha > 0.05, "low HP shows the vignette (%.2f)" % low_alpha)
		_expect(full_alpha < 0.01, "full HP hides the vignette (%.2f)" % full_alpha)

	var hud_panel: Node = room.get_node_or_null("UI/VBoxContainer/HealthPanel")
	_expect(hud_panel != null, "HUD health panel present")
	if hud_panel != null:
		var created0: Variant = hud_panel.get("tweens_created")
		_expect(created0 != null, "HealthPanel reports a tweens_created counter")
		if created0 != null:
			for i in range(3):
				health.add_hp(-3.0)
				await _frames(3)
			var created1: int = int(hud_panel.get("tweens_created"))
			_expect(int(created0) == created1,
				"HealthPanel reuses tweens across hits (%d -> %d)" % [int(created0), created1])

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
	var player_stats: Resource = load("res://addons/top_down/resources/ActorStatsResource/player_stats.tres")
	var zombie_stats: Resource = load("res://addons/top_down/resources/ActorStatsResource/zombie_stats.tres")
	_expect(float(player_stats.get("max_speed")) <= BASE_PLAYER_MAX_SPEED,
		"player speed unchanged (%.0f)" % float(player_stats.get("max_speed")))
	_expect(float(player_stats.get("acceleration")) <= BASE_PLAYER_ACCEL,
		"player accel unchanged (%.0f)" % float(player_stats.get("acceleration")))
	_expect(float(zombie_stats.get("max_speed")) <= BASE_ZOMBIE_MAX_SPEED,
		"zombie speed not increased (%.0f <= %.0f)" % [float(zombie_stats.get("max_speed")), BASE_ZOMBIE_MAX_SPEED])
	_expect(float(zombie_stats.get("acceleration")) <= BASE_ZOMBIE_ACCEL,
		"zombie accel not increased (%.0f <= %.0f)" % [float(zombie_stats.get("acceleration")), BASE_ZOMBIE_ACCEL])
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
	for aff in affordances:
		var area: Node = aff.get("area")
		if area == null or not (area is Node2D):
			continue
		player.global_position = (area as Node2D).global_position
		for k in range(6):
			await _frames(3)
			if bool(aff.get("hint_visible")):
				hinted = true
				break
		if hinted:
			break
	_expect(hinted, "standing on a door shows its approach hint")

	_finish()


func _finish() -> void:
	print("W6_SUMMARY parse_scripts=%d parse_failures=%d total_fails=%d" % [_parse_checked, _parse_failed, _fails])
	if _fails == 0:
		print("W6_POLISH_PASS")
	else:
		print("W6_POLISH_FAIL count=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)
