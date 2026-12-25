extends Node
## Rendered visual proof for the 100-level campaign (themes + enemy variety).
##
## For each sampled level: instantiates campaign_room.tscn, triggers the wave
## queue, waits for enemies to spawn, centers the camera on the enemy cluster,
## and saves one frame as build/shots/L<nnn>.png. Boss levels keep only the
## boss wave so the boss is on screen immediately.
##
## Run (windowed, real renderer — headless has no GPU image):
##   Godot_v4.7.2-stable_win64_console.exe --path . res://tools/shot_campaign.tscn
## Prints CAMPAIGN_SHOT_SAVED per level, CAMPAIGN_SHOTS_DONE at the end.

const CAMPAIGN_ROOM_PATH := "res://scenes/campaign/campaign_room.tscn"
const PLAYER_REF_PATH := "res://addons/top_down/resources/ReferenceNodeResources/player_reference.tres"
const FIGHT_MODE_PATH := "res://addons/top_down/resources/arena_resources/fight_mode_resource.tres"
const ACTION_RES_PATH := "res://addons/top_down/resources/global_resources/action_resource.tres"
const LEVELS: Array = [1, 13, 25, 37, 50, 61, 73, 85, 100]
const OUT_DIR := "res://build/shots"
const MIN_ENEMIES := 3
const MAX_WAIT_FRAMES := 1200


func _ready() -> void:
	AudioServer.set_bus_mute(0, true)
	get_window().size = Vector2i(960, 540)
	var action_res: ActionResource = load(ACTION_RES_PATH)
	action_res.load_resource()
	var ok := true
	for lv: int in LEVELS:
		var good: bool = await _shoot_level(lv)
		if not good:
			ok = false
	if ok:
		print("CAMPAIGN_SHOTS_DONE")
		get_tree().quit(0)
	else:
		print("CAMPAIGN_SHOTS_FAIL")
		get_tree().quit(1)


func _frames(n: int) -> void:
	for _i in range(n):
		await get_tree().physics_frame


func _shoot_level(lv: int) -> bool:
	print("--- L%d ---" % lv)
	Campaign.reset_progress()
	Campaign.current_level = lv
	var pref: ReferenceNodeResource = load(PLAYER_REF_PATH)
	pref.node = null
	var room: Node = load(CAMPAIGN_ROOM_PATH).instantiate()
	add_child(room)
	await _frames(12)
	var cf: CampaignFlow = room
	if cf == null or cf.config == null:
		print("CAMPAIGN_SHOT_FAIL L%d no CampaignFlow/config" % lv)
		room.queue_free()
		return false
	# Boss levels: keep only the boss wave so the boss appears immediately.
	if lv % 10 == 0 and cf.enemy_manager != null and cf.enemy_manager.wave_queue != null:
		var q: SpawnQueueResource = cf.enemy_manager.wave_queue
		var boss_only: Array[SpawnWaveList] = []
		for wl: SpawnWaveList in q.waves:
			if wl.is_boss:
				boss_only.append(wl)
		q.waves = boss_only
	# Trigger the fight (same signal the arena-entry Area2D fires).
	var fight: BoolResource = load(FIGHT_MODE_PATH)
	fight.set_value(true)
	# Wait for enemies to materialize.
	var waited := 0
	var spawner: Node = cf.enemy_manager.get_node_or_null("EnemySpawner") if cf.enemy_manager != null else null
	var fallback_done := false
	while ActiveEnemy.active_instances.size() < MIN_ENEMIES and waited < MAX_WAIT_FRAMES:
		await get_tree().physics_frame
		waited += 1
		# Fallback: the mark->pool->deferred chain can race under rapid room
		# reloads and stall spawning (empty branches block _active_count).
		# After ~6s, spawn directly at the spawn points instead.
		if waited == 360 and not fallback_done and spawner != null:
			fallback_done = true
			var spr2: SpawnPointResource = spawner.spawn_point_resource
			var need: int = MIN_ENEMIES - ActiveEnemy.active_instances.size()
			for i in range(mini(need, spr2.position_list.size())):
				spawner._create_enemies(spr2.position_list[i])
			print("  FALLBACK L%d direct-spawned %d enemies" % [lv, need])
		if waited % 200 == 0 and spawner != null:
			var ecr: IntResource = spawner.enemy_count_resource
			var rw: IntResource = cf.enemy_manager.get_node("EnemyWaveManager").remaining_wave_count_resource
			var spr: SpawnPointResource = spawner.spawn_point_resource
			var mark_parent: Node = (load("res://addons/top_down/resources/RoomResources/ysort_reference.tres") as ReferenceNodeResource).node
			var branch_info := ""
			for br: ActiveEnemyResource in ActiveEnemy.root.children:
				var n0: Node = br.nodes[0] if not br.nodes.is_empty() else null
				branch_info += " [nodes=%d kids=%d n0_valid=%s n0_intree=%s]" % [
					br.nodes.size(), br.children.size(),
					str(is_instance_valid(n0)), str(n0.is_inside_tree()) if is_instance_valid(n0) else "-"]
			var kid_names := ""
			if mark_parent != null:
				for k: Node in mark_parent.get_children():
					kid_names += k.name + ","
			print("  DIAG L%d waited=%d active=%d enemy_count=%d remaining=%d spawn_pts=%d boss_pts=%d spawner_proc=%s max_allowed=%d root_nodes=%d root_children=%d mark_parent_kids=%d%s" % [
				lv, waited, ActiveEnemy.active_instances.size(), ecr.value, rw.value,
				spr.position_list.size(), spr.boss_position_list.size(), str(spawner.is_processing()),
				spawner.max_allowed_count, ActiveEnemy.root.nodes.size(), ActiveEnemy.root.children.size(),
				mark_parent.get_child_count() if mark_parent != null else -1, branch_info])
			print("  DIAG L%d kids=%s" % [lv, kid_names])
	var count := ActiveEnemy.active_instances.size()
	# Track the first VALID enemy every frame (enemies wander; a stale target
	# would leave the camera behind) and keep the player beside it so the
	# enemies are guaranteed in frame.
	var tracked: Node2D = null
	if count > 0 and pref.node != null:
		for inst: Node2D in ActiveEnemy.active_instances:
			if is_instance_valid(inst):
				tracked = inst
				break
		for _i in range(60):
			if tracked == null or not is_instance_valid(tracked):
				for inst2: Node2D in ActiveEnemy.active_instances:
					if is_instance_valid(inst2):
						tracked = inst2
						break
			if tracked != null:
				pref.node.global_position = tracked.global_position + Vector2(40, 0)
				# Freeze the tracked enemy in place: some bot AI (void/rooftop
				# spawns) can wander or phase out of frame before the shot.
				var rn: ResourceNode = tracked.get_node_or_null("ResourceNode")
				if rn != null:
					var ir: InputResource = rn.get_resource("input")
					if ir != null:
						ir.set_axis(Vector2.ZERO)
				# Jump-based AI (void_jelly / boss jellies) teleports toward the
				# player every landing; pin it so it stays in frame.
				var jm: Node = tracked.get_node_or_null("BigJellyAi/JumpMove")
				if jm != null and jm.has_method("move_target_position"):
					jm.move_target_position(tracked.global_position, 0.001)
			await get_tree().physics_frame
		await _frames(30)  # camera smoothing catch-up
	# Boss levels: the boss stands on the exit tile; move the exit marker aside
	# so the boss silhouette is not hidden behind the EXIT label.
	if cf.config.is_boss_level and cf.exit_marker != null:
		cf.exit_marker.global_position += Vector2(120, 0)
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		print("CAMPAIGN_SHOT_FAIL L%d renderer returned no image" % lv)
		fight.set_value(false)
		room.queue_free()
		await _frames(10)
		return false
	var rel := "%s/L%03d.png" % [OUT_DIR, lv]
	var abs_path := ProjectSettings.globalize_path(rel)
	var dir := abs_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var err := img.save_png(abs_path)
	if err != OK:
		print("CAMPAIGN_SHOT_FAIL L%d save_png=%d" % [lv, err])
		fight.set_value(false)
		room.queue_free()
		await _frames(10)
		return false
	print("CAMPAIGN_SHOT_SAVED %s enemies=%d theme=%s boss=%s waves=%d" % [
		rel, count, cf.theme.theme_name, cf.config.is_boss_level, cf.config.waves.size()])
	fight.set_value(false)
	room.queue_free()
	await _frames(12)
	# Defensive: wipe static enemy state so a leak in one level cannot poison
	# the next (the spawner counts static branches to throttle spawning).
	ActiveEnemy.root = ActiveEnemyResource.new()
	ActiveEnemy.active_instances.clear()
	ActiveEnemy.instance_dictionary.clear()
	return true