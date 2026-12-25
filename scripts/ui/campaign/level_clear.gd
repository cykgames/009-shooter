extends Control
## LevelClear — shown by CampaignFlow after a level is cleared.
## Parent calls set_result(level, score, stars) before/after adding the
## scene; the first call records progress via Campaign.complete_level
## exactly once, then animates the stars.

const TITLE_SCENE := "res://addons/top_down/scenes/ui/screens/title.tscn"
const CAMPAIGN_ROOM_SCENE := "res://scenes/campaign/campaign_room.tscn"

@onready var _title_label: Label = $CenterContainer/VBoxContainer/TitleLabel
@onready var _stars_label: Label = $CenterContainer/VBoxContainer/StarsLabel
@onready var _score_label: Label = $CenterContainer/VBoxContainer/ScoreLabel
@onready var _next_button: Button = $CenterContainer/VBoxContainer/NextButton
@onready var _replay_button: Button = $CenterContainer/VBoxContainer/ReplayButton
@onready var _menu_button: Button = $CenterContainer/VBoxContainer/MenuButton

var _level: int = 1
var _score: int = 0
var _stars: int = 1
var _has_result: bool = false
var _completed: bool = false


func _ready() -> void:
	_next_button.pressed.connect(_on_next_pressed)
	_replay_button.pressed.connect(_on_replay_pressed)
	_menu_button.pressed.connect(_on_menu_pressed)
	if _has_result:
		_apply_result()


## Public API called by CampaignFlow. Safe to call before _ready; the
## result is applied once the scene is ready.
func set_result(level: int, score: int, stars: int) -> void:
	_level = clampi(level, 1, Campaign.MAX_LEVEL)
	_score = maxi(score, 0)
	_stars = clampi(stars, 1, 3)
	_has_result = true
	if is_node_ready():
		_apply_result()


func _apply_result() -> void:
	if _completed:
		return
	_completed = true
	_title_label.text = "LEVEL %d CLEAR" % _level
	_score_label.text = "Score: %d" % _score
	_stars_label.text = "★".repeat(_stars) + "☆".repeat(3 - _stars)
	Campaign.complete_level(_level, _score, _stars)
	_animate_stars()


func _animate_stars() -> void:
	_stars_label.pivot_offset = _stars_label.size * 0.5
	_stars_label.scale = Vector2(0.4, 0.4)
	var tween := create_tween()
	tween.tween_property(_stars_label, "scale", Vector2(1.15, 1.15), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_property(_stars_label, "scale", Vector2.ONE, 0.15)


func _on_next_pressed() -> void:
	Campaign.current_level = clampi(_level + 1, 1, Campaign.MAX_LEVEL)
	get_tree().change_scene_to_file(CAMPAIGN_ROOM_SCENE)


func _on_replay_pressed() -> void:
	Campaign.current_level = _level
	get_tree().change_scene_to_file(CAMPAIGN_ROOM_SCENE)


func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file(TITLE_SCENE)
