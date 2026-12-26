## CampaignFlow — orchestrates ONE campaign level inside an instanced room_0.
##
## campaign_room.tscn = [CampaignRoom (this script, root)] + [Room (room_0 instance)].
## This node runs AFTER room_0's nodes are ready, so it can re-theme the room,
## swap the enemy wave queue, disable the stock GameOverDetect, and add the
## campaign HUD / exit door.
##
## Level flow:
##   INTRO  — player at spawn, arena dormant; walk into ArenaEntry to start waves.
##   FIGHT  — waves spawn (EnemySpawner); CampaignEnemyScaler scales hp/speed.
##   CLEARED— all waves dead -> exit door opens -> walk to it -> next level.
##   GAMEOVER — lives exhausted -> retry / menu overlay.
##
## Death handling: lethal damage is intercepted on health.hp_changed (heal + lose
## a life + brief i-frames) so `dead` never fires and the stock GameOverDetect
## (which would jump to game_over.tscn) is bypassed. GameOverDetect is also freed
## as a safety net.
class_name CampaignFlow
extends Node2D

const MAX_LEVEL := 100
const RESPAWN_IFRAMES_MS := 1500
const EXIT_RADIUS := 34.0
const WEAPON_INVENTORY_PATH := "res://addons/top_down/resources/ItemCollectionResource/weapon_inventory.tres"
const WEAPON_DATABASE_PATH := "res://addons/top_down/resources/ItemCollectionResource/weapon_database.tres"

var level_number: int = 1
var config: LevelConfig
var theme: ThemeConfig
var room: Node2D

enum Phase { INTRO, FIGHT, CLEARED, GAMEOVER }
var phase: Phase = Phase.INTRO
var _ever_spawned := false
var _wave_total := 0

# --- room node refs ---
var enemy_manager: EnemyManager
var room_decorator: Node
var game_over_detect: Node
var player_spawner: Node2D
var player_reference: ReferenceNodeResource
var player: Node2D
var player_health: HealthResource
var ambient: CanvasModulate
var bg_color_node: Node
var player_light: PointLight2D
var drop_manager: Node
var stock_hud: Node

# --- campaign additions ---
var scaler: CampaignEnemyScaler
var exit_marker: Node2D
var exit_pos: Vector2 = Vector2.ZERO
var _invincible_until := 0
var _lives_lost := 0
var _hint_flash_text := ""
var _hint_flash_until := 0

# --- HUD ---
var hud_root: Control
var level_label: Label
var lives_label: Label
var wave_label: Label
var health_bar: ProgressBar
var hint_label: Label
var overlay: Control
var overlay_title: Label
var overlay_body: Label
var overlay_btn: Button
var overlay_btn2: Button

func _ready() -> void:
	level_number = clampi(Campaign.current_level, 1, MAX_LEVEL)
	config = LevelConfig.build(level_number)
	theme = ThemeConfig.load_theme(config.theme_id)
	room = get_node_or_null("Room")
	if room == null:
		push_error("CampaignFlow: Room (room_0 instance) not found")
		return
	_cache_nodes()
	_apply_theme()
	_build_waves()
	_disable_game_over()
	_setup_player_handling()
	_add_exit_door()
	_build_hud()
	_start_scaler()
	_refresh_hud()

func _process(_delta: float) -> void:
	_check_clear()
	_check_exit()
	_refresh_hud()

# ---------------------------------------------------------------- node cache
func _cache_nodes() -> void:
	enemy_manager = room.get_node_or_null("EnemyManager")
	room_decorator = room.get_node_or_null("Decor/RoomDecorator")
	game_over_detect = room.get_node_or_null("GameOverDetect")
	player_spawner = room.get_node_or_null("PlayerSpawner")
	ambient = room.get_node_or_null("AmbientModulate")
	bg_color_node = room.get_node_or_null("BackgroundColor")
	player_light = room.get_node_or_null("PlayerLight")
	stock_hud = room.get_node_or_null("UI")
	if enemy_manager != null:
		drop_manager = enemy_manager.get_node_or_null("DropManager")

# ---------------------------------------------------------------- theme
func _apply_theme() -> void:
	if theme == null:
		return
	if ambient != null:
		ambient.color = theme.floor_tint
	if bg_color_node != null and "color" in bg_color_node:
		bg_color_node.color = theme.background_color
	if room_decorator != null:
		room_decorator.prop_scenes = theme.prop_scenes
		room_decorator.theme_id = String(theme.theme_name)
		room_decorator.seed_value = 1000 + level_number * 137
		# Vary placement per level so rooms don't look identical.
		room_decorator.placement_mode = (level_number % 3)  # SCATTER / GRID / RING
		if room_decorator.has_method("build"):
			room_decorator.build()
	if player_light != null:
		player_light.color = theme.light_color
		player_light.energy = theme.light_energy
	# DropManager drop rate scales with level (more medkits later).
	if drop_manager != null and "drop_chance" in drop_manager:
		drop_manager.drop_chance = config.drop_chance
	# Campaign HUD replaces the stock health/score readouts (avoid duplicate bars).
	if stock_hud != null:
		var hp_panel := stock_hud.get_node_or_null("VBoxContainer/HealthPanel")
		if hp_panel != null:
			hp_panel.visible = false
		var score_label := stock_hud.get_node_or_null("VBoxContainer/ScoreLabel")
		if score_label != null:
			score_label.visible = false

# ---------------------------------------------------------------- waves
func _build_waves() -> void:
	var queue := SpawnQueueResource.new()
	queue.waves = []
	for w in config.waves:
		var wl := SpawnWaveList.new()
		wl.is_boss = bool(w.get("boss", false))
		wl.count = int(w.get("count", 3))
		wl.instance_list = []
		if wl.is_boss:
			var bpath: String = LevelConfig.ENEMY_INSTANCE_PATHS.get(config.boss_type, "")
			if bpath != "" and ResourceLoader.exists(bpath):
				wl.instance_list.append(load(bpath))
		else:
			for t in w.get("enemies", []):
				var ipath: String = LevelConfig.ENEMY_INSTANCE_PATHS.get(str(t), "")
				if ipath != "" and ResourceLoader.exists(ipath):
					wl.instance_list.append(load(ipath))
		if wl.instance_list.is_empty() or wl.count <= 0:
			continue
		queue.waves.append(wl)
	_wave_total = queue.waves.size()
	if enemy_manager != null:
		enemy_manager.wave_queue = queue

# ---------------------------------------------------------------- death / lives
func _disable_game_over() -> void:
	if game_over_detect != null:
		player_reference = game_over_detect.get("player_reference")
		game_over_detect.free()
		game_over_detect = null

func _setup_player_handling() -> void:
	if player_reference == null:
		push_warning("CampaignFlow: no player_reference; death handling disabled")
		return
	player_reference.listen(self, _on_player_ready)
	if player_reference.node != null:
		_on_player_ready()

func _on_player_ready() -> void:
	var p: Node = player_reference.node
	if p == null:
		return
	player = p
	var rn: Node = p.get_node_or_null("ResourceNode")
	if rn == null:
		return
	player_health = rn.get_resource("health")
	if player_health == null:
		return
	if not player_health.hp_changed.is_connected(_on_hp_changed):
		player_health.hp_changed.connect(_on_hp_changed)
	if not player_health.dead.is_connected(_on_player_dead):
		player_health.dead.connect(_on_player_dead)
	# Defensive: ResetHealth already resets on spawn; ensure full HP at level start.
	if player_health.is_dead or player_health.hp <= 0.0:
		player_health.reset_resource()
	elif player_health.hp < player_health.max_hp:
		player_health.hp = player_health.max_hp
		player_health.hp_changed.emit()
	_grant_starting_weapon()

func _on_hp_changed() -> void:
	if player_health == null or phase == Phase.GAMEOVER:
		return
	if player_health.hp > 0.0:
		return
	var now := Time.get_ticks_msec()
	if now < _invincible_until:
		player_health.hp = player_health.max_hp
		return
	if Campaign.lives > 0:
		Campaign.lose_life()
		_lives_lost += 1
		player_health.hp = player_health.max_hp
		_invincible_until = now + RESPAWN_IFRAMES_MS
		_reposition_player()
		_flash_hint("Respawned! %d lives left" % Campaign.lives)
	else:
		player_health.hp = player_health.max_hp  # keep `dead` from firing
		_trigger_game_over()

func _on_player_dead() -> void:
	# Safety net: only reached if `dead` fires despite interception (e.g. insta_kill).
	if phase == Phase.GAMEOVER:
		return
	if Campaign.lives > 0:
		Campaign.lose_life()
		if player_health:
			player_health.reset_resource()
		_invincible_until = Time.get_ticks_msec() + RESPAWN_IFRAMES_MS
		_reposition_player()
	else:
		_trigger_game_over()

func _reposition_player() -> void:
	if player != null and player_spawner != null:
		player.global_position = player_spawner.global_position

## Campaign rooms skip room_start's StartingWeaponSpawner, so the player would
## have no gun. Grant a tier weapon by level into the shared inventory (the same
## resource player.tscn references with make_unique=false). WeaponManager reads
## the list on ready and on `updated`, so emitting after a change rebuilds it.
func _grant_starting_weapon() -> void:
	var inv: ItemCollectionResource = load(WEAPON_INVENTORY_PATH)
	var db: ItemCollectionResource = load(WEAPON_DATABASE_PATH)
	if inv == null or db == null or db.list.is_empty():
		return
	var want := "Gun"
	if level_number >= 10:
		want = "Assault Riffle"
	elif level_number >= 4:
		want = "Shotgun"
	var item: ItemResource = null
	for it: ItemResource in db.list:
		if it != null and it.unlocked and it.resource_name == want:
			item = it
			break
	if item == null:
		for it: ItemResource in db.list:
			if it != null and it.unlocked:
				item = it
				break
	if item == null:
		return
	inv.list.clear()
	inv.list.append(item)
	inv.selected = 0
	inv.updated.emit()

# ---------------------------------------------------------------- clear / exit
func _check_clear() -> void:
	if phase == Phase.CLEARED or phase == Phase.GAMEOVER:
		return
	if enemy_manager == null or enemy_manager.wave_queue == null:
		return
	if not _ever_spawned:
		if not ActiveEnemy.active_instances.is_empty():
			_ever_spawned = true
			phase = Phase.FIGHT
		else:
			return
	if enemy_manager.wave_queue.waves.is_empty() and ActiveEnemy.active_instances.is_empty():
		phase = Phase.CLEARED
		_flash_hint("Arena cleared! Reach the exit ➜")

func _add_exit_door() -> void:
	exit_pos = player_spawner.global_position if player_spawner != null else Vector2(460, 158)
	exit_marker = Node2D.new()
	exit_marker.position = exit_pos
	var spr := Sprite2D.new()
	spr.texture = _make_exit_texture()
	spr.modulate = Color(1, 1, 1, 0.35)  # dim until cleared
	spr.name = "DoorSprite"
	exit_marker.add_child(spr)
	var lbl := Label.new()
	lbl.text = "EXIT"
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.position = Vector2(-12, -28)
	exit_marker.add_child(lbl)
	room.add_child(exit_marker)

func _check_exit() -> void:
	if phase != Phase.CLEARED or player == null:
		return
	var spr := exit_marker.get_node_or_null("DoorSprite") as Sprite2D
	if spr:
		spr.modulate = Color(0.4, 1.0, 0.5, 0.9)  # green = open
	if player.global_position.distance_to(exit_pos) < EXIT_RADIUS:
		_complete_level()

func _complete_level() -> void:
	if phase == Phase.CLEARED:
		phase = Phase.GAMEOVER  # guard against re-trigger
		var stars := clampi(3 - _lives_lost, 1, 3)
		var score := level_number * 100 + Campaign.lives * 50
		Campaign.complete_level(level_number, score, stars)
		if level_number >= MAX_LEVEL:
			_show_overlay("CAMPAIGN COMPLETE!", "You beat all %d levels!\nTotal stars: %d" % [MAX_LEVEL, _total_stars()], "Back to Menu", _go_menu)
		else:
			_show_overlay("LEVEL %d CLEAR!" % level_number, "Stars: %s   Score: %d" % ["★".repeat(stars), score], "Next Level", _go_next)

func _total_stars() -> int:
	var t := 0
	for lv in range(1, MAX_LEVEL + 1):
		t += Campaign.get_stars(lv)
	return t

func _go_next() -> void:
	get_tree().reload_current_scene()

func _trigger_game_over() -> void:
	if phase == Phase.GAMEOVER:
		return
	phase = Phase.GAMEOVER
	_show_overlay("GAME OVER", "Out of lives on level %d." % level_number, "Retry", _go_retry, "Menu", _go_menu)

func _go_retry() -> void:
	Campaign.refill_lives()
	get_tree().reload_current_scene()

func _go_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/campaign/LevelSelect.tscn")

# ---------------------------------------------------------------- scaler
func _start_scaler() -> void:
	scaler = CampaignEnemyScaler.new()
	scaler.config = config
	add_child(scaler)

# ---------------------------------------------------------------- HUD
func _build_hud() -> void:
	# The HUD lives under a CanvasLayer. A Control added directly under this
	# Node2D never resolves its anchors against the viewport (its anchorable
	# parent rect stays 0x0), so every anchored child collapsed: the health bar
	# sat at y=-34, the wave label at x=-150 and the clear/game-over overlay
	# had zero size (invisible). Verified in a rendered desktop run and in
	# portrait (480x1025): hud_root.size was (0,0).
	var layer := CanvasLayer.new()
	layer.name = "CampaignHudLayer"
	add_child(layer)
	hud_root = Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud_root)

	level_label = _mk_label("LEVEL %d" % level_number, 18)
	level_label.position = Vector2(12, 8)
	hud_root.add_child(level_label)

	lives_label = _mk_label("", 16)
	lives_label.position = Vector2(12, 32)
	hud_root.add_child(lives_label)

	wave_label = _mk_label("", 15)
	wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wave_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	wave_label.position = Vector2(-150, 8)
	wave_label.size = Vector2(138, 22)
	hud_root.add_child(wave_label)

	# Top-left column (level / lives / HP). The bottom-left stays free for the
	# weapon inventory and, on portrait viewports, for the move stick disc.
	health_bar = ProgressBar.new()
	health_bar.position = Vector2(12, 58)
	health_bar.size = Vector2(170, 16)
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	health_bar.show_percentage = false
	hud_root.add_child(health_bar)

	hint_label = _mk_label("", 16)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hint_label.position = Vector2(-160, 84)
	hint_label.size = Vector2(320, 24)
	hud_root.add_child(hint_label)

	# Overlay (clear / game over)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	hud_root.add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-150, -100)
	panel.size = Vector2(300, 200)
	overlay.add_child(panel)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	overlay_title = _mk_label("", 24)
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(overlay_title)
	overlay_body = _mk_label("", 15)
	overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overlay_body.custom_minimum_size = Vector2(260, 0)
	vb.add_child(overlay_body)
	var hbx := HBoxContainer.new()
	hbx.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hbx)
	overlay_btn = Button.new()
	overlay_btn.custom_minimum_size = Vector2(130, 40)
	hbx.add_child(overlay_btn)
	overlay_btn2 = Button.new()
	overlay_btn2.custom_minimum_size = Vector2(110, 40)
	overlay_btn2.visible = false
	hbx.add_child(overlay_btn2)

func _mk_label(t: String, sz: int) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	return l

func _refresh_hud() -> void:
	if level_label == null:
		return
	level_label.text = "LEVEL %d" % level_number
	lives_label.text = "Lives: " + _hearts(Campaign.lives)
	if player_health:
		health_bar.max_value = player_health.max_hp
		health_bar.value = clampf(player_health.hp, 0, player_health.max_hp)
		health_bar.modulate = Color(1, 0.4, 0.4) if player_health.hp < player_health.max_hp * 0.3 else Color(0.4, 1, 0.5)
	var remaining := enemy_manager.wave_queue.waves.size() if enemy_manager != null and enemy_manager.wave_queue != null else _wave_total
	var done := _wave_total - remaining
	wave_label.text = "Wave %d/%d" % [mini(done + 1, maxi(_wave_total, 1)), _wave_total] if _wave_total > 0 else ""
	if hint_label != null:
		if Time.get_ticks_msec() < _hint_flash_until:
			hint_label.text = _hint_flash_text
		else:
			hint_label.text = _context_hint()

func _hearts(n: int) -> String:
	var s := ""
	for i in range(maxi(n, 0)):
		s += "♥ "
	return s if s != "" else "—"

func _flash_hint(t: String) -> void:
	_hint_flash_text = t
	_hint_flash_until = Time.get_ticks_msec() + 2500
	if hint_label != null:
		hint_label.text = t

func _context_hint() -> String:
	if phase == Phase.CLEARED:
		return "Arena cleared! Reach the exit ➜"
	if phase == Phase.FIGHT:
		return "Clear all waves!"
	return "Walk into the arena to start the fight"

func _show_overlay(title: String, body: String, btn1: String, cb1: Callable, btn2 := "", cb2 := Callable()) -> void:
	overlay.visible = true
	overlay_title.text = title
	overlay_body.text = body
	overlay_btn.text = btn1
	# Rebind (disconnect old to avoid leaks across reloads — scene reloads anyway)
	var a := overlay_btn.pressed.get_connections()
	for c in a:
		overlay_btn.pressed.disconnect(c.callable)
	overlay_btn.pressed.connect(cb1)
	if btn2 != "" and cb2.is_valid():
		overlay_btn2.visible = true
		overlay_btn2.text = btn2
		var b := overlay_btn2.pressed.get_connections()
		for c in b:
			overlay_btn2.pressed.disconnect(c.callable)
		overlay_btn2.pressed.connect(cb2)
	else:
		overlay_btn2.visible = false

func _make_exit_texture() -> ImageTexture:
	var img := Image.create(28, 28, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.3, 0.9, 0.5, 0.8))
	# simple border
	for x in range(28):
		img.set_pixel(x, 0, Color(1, 1, 1, 0.9))
		img.set_pixel(x, 27, Color(1, 1, 1, 0.9))
	for y in range(28):
		img.set_pixel(0, y, Color(1, 1, 1, 0.9))
		img.set_pixel(27, y, Color(1, 1, 1, 0.9))
	return ImageTexture.create_from_image(img)