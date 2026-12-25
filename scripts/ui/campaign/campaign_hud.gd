extends Control
## CampaignHud — runtime overlay instantiated by CampaignFlow under the
## room's UI node. Read-only display; root mouse_filter is IGNORE so it
## never blocks gameplay input.
##
## Layout (480x270 viewport, must not overlap game_hud):
##   game_hud: ScoreLabel + HealthPanel top-left, WaveLabel top-center,
##             WeaponInventory bottom-left.
##   this HUD: level badge top-right, wave progress under it, lives hearts
##             left under the health panel (y~40), player HP under lives,
##             boss HP bar bottom-center (boss wave only).

const WAVE_NUMBER_PATH := "res://addons/top_down/resources/arena_resources/wave_number_resource.tres"
const REMAINING_WAVE_PATH := "res://addons/top_down/resources/arena_resources/remaining_wave_count_resource.tres"
const ENEMY_COUNT_PATH := "res://addons/top_down/resources/arena_resources/enemy_count_resource.tres"
const PLAYER_REFERENCE_PATH := "res://addons/top_down/resources/ReferenceNodeResources/player_reference.tres"

@onready var _level_badge: Label = $LevelBadge
@onready var _wave_label: Label = $WaveLabel
@onready var _lives_label: Label = $LivesLabel
@onready var _player_hp_label: Label = $PlayerHpLabel
@onready var _boss_box: VBoxContainer = $BossBox
@onready var _boss_bar: ProgressBar = $BossBox/BossBar

var _wave_number: IntResource
var _remaining_waves: IntResource
var _enemy_count: IntResource
var _player_reference: ReferenceNodeResource
var _player_health: HealthResource
var _boss_scan_timer: float = 0.0
var _boss_health: HealthResource


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_wave_number = _load_resource(WAVE_NUMBER_PATH) as IntResource
	_remaining_waves = _load_resource(REMAINING_WAVE_PATH) as IntResource
	_enemy_count = _load_resource(ENEMY_COUNT_PATH) as IntResource
	_player_reference = _load_resource(PLAYER_REFERENCE_PATH) as ReferenceNodeResource
	if _wave_number != null and _wave_number.has_signal("updated"):
		_wave_number.updated.connect(_refresh)
	if _remaining_waves != null and _remaining_waves.has_signal("updated"):
		_remaining_waves.updated.connect(_refresh)
	if _enemy_count != null and _enemy_count.has_signal("updated"):
		_enemy_count.updated.connect(_refresh)
	if _player_reference != null and _player_reference.has_signal("updated"):
		_player_reference.updated.connect(_on_player_reference_changed)
	if Campaign.has_signal("lives_changed"):
		Campaign.lives_changed.connect(_refresh)
	if Campaign.has_signal("state_changed"):
		Campaign.state_changed.connect(_refresh)
	_refresh()


func _process(delta: float) -> void:
	# Player health can appear after the player spawns; re-resolve lazily.
	if _player_health == null:
		_resolve_player_health()
	# Boss HP is polled (no boss health resource exists); scan at 4 Hz only
	# while the boss bar is visible.
	if _boss_box.visible:
		_boss_scan_timer -= delta
		if _boss_scan_timer <= 0.0:
			_boss_scan_timer = 0.25
			_scan_boss_health()
			_refresh_boss_bar()


func _load_resource(path: String) -> Resource:
	if not ResourceLoader.exists(path):
		push_warning("CampaignHud: missing resource %s" % path)
		return null
	return load(path) as Resource


func _on_player_reference_changed() -> void:
	_player_health = null
	_resolve_player_health()
	_refresh()


func _resolve_player_health() -> void:
	if _player_reference == null or _player_reference.node == null:
		return
	var resource_node := _player_reference.node.get_node_or_null("ResourceNode")
	if resource_node == null or not (resource_node is ResourceNode):
		return
	var health := (resource_node as ResourceNode).get_resource("health")
	if health is HealthResource:
		_player_health = health as HealthResource
		if _player_health.has_signal("hp_changed"):
			_player_health.hp_changed.connect(_refresh)
		if _player_health.has_signal("max_hp_changed"):
			_player_health.max_hp_changed.connect(_refresh)


func _refresh() -> void:
	_level_badge.text = "LV %d" % Campaign.current_level
	_lives_label.text = "♥".repeat(maxi(Campaign.lives, 0))
	if _player_health != null and _player_health.max_hp > 0.0:
		_player_hp_label.text = "HP %d/%d" % [int(_player_health.hp), int(_player_health.max_hp)]
	else:
		_player_hp_label.text = ""
	var cfg := LevelConfig.build(Campaign.current_level)
	var total: int = maxi(cfg.wave_count, 1)
	var current: int = 1
	if _wave_number != null:
		current = clampi(_wave_number.value + 1, 1, total)
	_wave_label.text = "Wave %d/%d" % [current, total]
	var is_boss_wave: bool = cfg.is_boss_level and current >= total
	_boss_box.visible = is_boss_wave
	if is_boss_wave:
		_refresh_boss_bar()


func _scan_boss_health() -> void:
	# No boss-specific health resource exists. During a boss wave the boss is
	# the enemy actor with the largest max_hp; pick that ResourceNode's
	# health, excluding the player.
	var best: HealthResource = null
	var best_max_hp: float = -1.0
	var player_node: Node = _player_reference.node if _player_reference != null else null
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var current_node: Node = stack.pop_back()
		if current_node is ResourceNode and current_node.get_parent() != player_node:
			var health := (current_node as ResourceNode).get_resource("health")
			if health is HealthResource and (health as HealthResource).max_hp > best_max_hp:
				best_max_hp = (health as HealthResource).max_hp
				best = health as HealthResource
		for child in current_node.get_children():
			stack.append(child)
	if best != _boss_health:
		_boss_health = best


func _refresh_boss_bar() -> void:
	if _boss_health != null and _boss_health.max_hp > 0.0:
		_boss_bar.max_value = _boss_health.max_hp
		_boss_bar.value = _boss_health.hp
	else:
		_boss_bar.max_value = 100.0
		_boss_bar.value = 100.0
