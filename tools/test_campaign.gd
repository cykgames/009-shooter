extends Node
## Headless campaign regression for 009-shooter.
## Verifies:
##   1. LevelConfig.build(1..100): waves valid, every enemy/boss path exists,
##      theme_id in 0..8, exactly 10 boss levels each with one boss wave.
##   2. ThemeConfig.load_theme(0..8): non-null with props; out-of-range fallback.
##   3. campaign_room.tscn loads and CampaignFlow._ready runs without errors.
##   4. Player is granted a starting weapon (shared inventory + WeaponManager).
##   5. Lethal damage is intercepted: a life is lost and the player survives.
##   6. Lives exhausted -> GAMEOVER phase + overlay.
##   7. Reaching the exit door completes the level: next unlocked + stars.
## Run:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tools/test_campaign.tscn
## Prints CAMPAIGN_TEST_PASS / CAMPAIGN_TEST_FAIL, exit code 0 / 1.

const CAMPAIGN_ROOM_PATH := "res://scenes/campaign/campaign_room.tscn"
const PLAYER_REF_PATH := "res://addons/top_down/resources/ReferenceNodeResources/player_reference.tres"

var _fails := 0


func _expect(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
		print("CAMPAIGN_FAIL: ", what)
	else:
		print("CAMPAIGN_OK: ", what)


func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void:
		print("CAMPAIGN_TEST_FAIL watchdog timeout")
		get_tree().quit(1))
	_run()


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _run() -> void:
	_test_level_data()
	_test_themes()
	await _test_scene()
	_finish()


func _test_level_data() -> void:
	print("--- LevelConfig.build 1..100 ---")
	var bad := 0
	var boss_levels := 0
	var first_bad := ""
	for lv in range(1, 101):
		var cfg: LevelConfig = LevelConfig.build(lv)
		if cfg.level != lv:
			bad += 1
			if first_bad == "":
				first_bad = "L%d level mismatch" % lv
			continue
		if cfg.theme_id < 0 or cfg.theme_id > ThemeConfig.THEME_COUNT - 1:
			bad += 1
			if first_bad == "":
				first_bad = "L%d theme_id out of range (%d)" % [lv, cfg.theme_id]
		if cfg.waves.is_empty():
			bad += 1
			if first_bad == "":
				first_bad = "L%d has no waves" % lv
		var boss_waves := 0
		for w in cfg.waves:
			if int(w.get("count", 0)) <= 0:
				bad += 1
				if first_bad == "":
					first_bad = "L%d wave count <= 0" % lv
			if bool(w.get("boss", false)):
				boss_waves += 1
				var bp: String = LevelConfig.ENEMY_INSTANCE_PATHS.get(cfg.boss_type, "")
				if bp == "" or not ResourceLoader.exists(bp):
					bad += 1
					if first_bad == "":
						first_bad = "L%d boss path missing (%s)" % [lv, cfg.boss_type]
			else:
				for t in w.get("enemies", []):
					var ip: String = LevelConfig.ENEMY_INSTANCE_PATHS.get(str(t), "")
					if ip == "" or not ResourceLoader.exists(ip):
						bad += 1
						if first_bad == "":
							first_bad = "L%d enemy path missing (%s)" % [lv, str(t)]
		if cfg.is_boss_level:
			boss_levels += 1
			if boss_waves != 1:
				bad += 1
				if first_bad == "":
					first_bad = "L%d boss level has %d boss waves" % [lv, boss_waves]
	_expect(bad == 0, "all 100 levels build with valid waves/paths (bad=%d %s)" % [bad, first_bad])
	_expect(boss_levels == 10, "exactly 10 boss levels (every 10th), got %d" % boss_levels)


func _test_themes() -> void:
	print("--- ThemeConfig.load_theme 0..%d ---" % (ThemeConfig.THEME_COUNT - 1))
	var bad := 0
	for i in range(ThemeConfig.THEME_COUNT):
		var t: ThemeConfig = ThemeConfig.load_theme(i)
		if t == null:
			bad += 1
			continue
		if t.prop_scenes.is_empty():
			bad += 1
	_expect(bad == 0, "all %d themes load with props (bad=%d)" % [ThemeConfig.THEME_COUNT, bad])
	var fb: ThemeConfig = ThemeConfig.load_theme(99)
	_expect(fb != null, "load_theme out-of-range returns a fallback (never null)")


func _test_scene() -> void:
	print("--- campaign_room scene + CampaignFlow ---")
	# Register input actions (like the boot screen) so player/weapon/touch code
	# doesn't spam "InputMap action doesn't exist" errors in headless.
	var action_res: ActionResource = load("res://addons/top_down/resources/global_resources/action_resource.tres")
	action_res.load_resource()
	Campaign.reset_progress()
	_expect(Campaign.lives == 3 and Campaign.current_level == 1 and Campaign.unlocked_level == 1,
		"campaign reset to fresh state (lives=%d cur=%d unlocked=%d)" % [Campaign.lives, Campaign.current_level, Campaign.unlocked_level])

	var room: Node = load(CAMPAIGN_ROOM_PATH).instantiate()
	add_child(room)
	await _frames(12)

	var cf: CampaignFlow = room as CampaignFlow
	_expect(cf != null, "campaign_room root is CampaignFlow")
	if cf == null:
		return
	_expect(cf.config != null, "CampaignFlow built a LevelConfig")
	_expect(cf.theme != null, "CampaignFlow loaded a ThemeConfig")
	_expect(cf.phase == CampaignFlow.Phase.INTRO, "starts in INTRO phase")
	_expect(cf.enemy_manager != null and cf.enemy_manager.wave_queue != null,
		"wave queue installed (%d waves)" % (cf.enemy_manager.wave_queue.waves.size() if cf.enemy_manager and cf.enemy_manager.wave_queue else -1))

	var player_ref: ReferenceNodeResource = load(PLAYER_REF_PATH)
	var player: Node2D = player_ref.node
	_expect(player != null, "player spawned in campaign room")
	if player == null:
		return
	var rn: ResourceNode = player.get_node("ResourceNode")
	var health: HealthResource = rn.get_resource("health")
	var inventory: ItemCollectionResource = rn.get_resource("weapons")
	var wm: WeaponManager = player.get_node("WeaponManager")

	# Weapon granted at level start (campaign rooms skip room_start's spawner).
	_expect(not inventory.list.is_empty(), "starting weapon granted (%d item(s))" % inventory.list.size())
	await _frames(2)
	_expect(wm.current_weapon != null, "WeaponManager equipped the granted weapon")
	_expect(health != null and health.hp >= health.max_hp,
		"player at full HP at level start (%.0f/%.0f)" % [health.hp, health.max_hp] if health else "no health")

	# --- Death interception: lethal damage costs a life, player survives ---
	var lives_before: int = Campaign.lives
	health.insta_kill()
	await _frames(3)
	_expect(Campaign.lives == lives_before - 1,
		"lethal damage cost a life (%d -> %d)" % [lives_before, Campaign.lives])
	_expect(health.hp > 0.0, "player survived lethal damage (hp=%.0f)" % health.hp)
	_expect(not health.is_dead, "player not marked dead after interception")

	# --- Game over: lives to 0, then lethal -> GAMEOVER + overlay ---
	cf._invincible_until = 0  # clear respawn i-frames from the test above
	Campaign.lives = 0
	health.insta_kill()
	await _frames(3)
	_expect(cf.phase == CampaignFlow.Phase.GAMEOVER, "lives exhausted -> GAMEOVER phase")
	_expect(cf.overlay != null and cf.overlay.visible, "game over overlay shown")

	# --- Level clear via the exit door: reach exit -> complete + unlock ---
	Campaign.reset_progress()
	cf._lives_lost = 0
	cf.phase = CampaignFlow.Phase.CLEARED
	player.global_position = cf.exit_pos
	await _frames(4)  # _process -> _check_exit -> _complete_level
	_expect(Campaign.unlocked_level == 2,
		"reaching exit completes level 1 -> unlocks level 2 (unlocked=%d)" % Campaign.unlocked_level)
	_expect(Campaign.get_stars(1) == 3, "level 1 recorded 3 stars (no lives lost)")
	_expect(cf.phase == CampaignFlow.Phase.GAMEOVER, "phase guarded after completion (no re-trigger)")

	room.queue_free()


func _finish() -> void:
	if _fails == 0:
		print("CAMPAIGN_TEST_PASS")
	else:
		print("CAMPAIGN_TEST_FAIL count=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)