extends Control
## CampaignGameOver — shown when the player runs out of lives.
## Retry refills lives and replays the current level; Menu returns to
## the title screen.

const TITLE_SCENE := "res://addons/top_down/scenes/ui/screens/title.tscn"
const CAMPAIGN_ROOM_SCENE := "res://scenes/campaign/campaign_room.tscn"

@onready var _level_label: Label = $CenterContainer/VBoxContainer/LevelLabel
@onready var _retry_button: Button = $CenterContainer/VBoxContainer/RetryButton
@onready var _menu_button: Button = $CenterContainer/VBoxContainer/MenuButton


func _ready() -> void:
	_level_label.text = "Level %d" % Campaign.current_level
	_retry_button.pressed.connect(_on_retry_pressed)
	_menu_button.pressed.connect(_on_menu_pressed)


func _on_retry_pressed() -> void:
	Campaign.refill_lives()
	get_tree().change_scene_to_file(CAMPAIGN_ROOM_SCENE)


func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file(TITLE_SCENE)
