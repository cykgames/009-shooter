extends Control
## LevelSelect — full-screen 10x10 grid of 100 level buttons.
## Built at runtime (buttons are generated in _ready) so the .tscn stays
## small. Viewport is 480x270; the grid scrolls vertically if needed.

const TITLE_SCENE := "res://addons/top_down/scenes/ui/screens/title.tscn"
const CAMPAIGN_ROOM_SCENE := "res://scenes/campaign/campaign_room.tscn"
const MAX_LEVEL := 100
const COLUMNS := 10

## Representative colour per theme_id (0..7), used for the top stripe.
const THEME_COLORS: Array[Color] = [
	Color(0.55, 0.75, 0.95), # 0 blue
	Color(0.55, 0.9, 0.55),  # 1 green
	Color(0.95, 0.7, 0.35),  # 2 orange
	Color(0.85, 0.5, 0.85),  # 3 purple
	Color(0.95, 0.45, 0.45), # 4 red
	Color(0.4, 0.9, 0.85),   # 5 teal
	Color(0.95, 0.9, 0.45),  # 6 yellow
	Color(0.7, 0.65, 0.95),  # 7 violet
]

@onready var _grid: GridContainer = $MarginContainer/VBoxContainer/ScrollContainer/GridContainer
@onready var _back_button: Button = $MarginContainer/VBoxContainer/BackButton


func _ready() -> void:
	_back_button.pressed.connect(_on_back_pressed)
	if Campaign.has_signal("state_changed"):
		Campaign.state_changed.connect(_rebuild)
	_rebuild()


func _rebuild() -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for level in range(1, MAX_LEVEL + 1):
		_grid.add_child(_make_level_button(level))


func _make_level_button(level: int) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(42, 30)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 10)
	button.add_theme_color_override("font_outline_color", Color.BLACK)
	button.add_theme_constant_override("outline_size", 2)
	var unlocked: bool = Campaign.is_unlocked(level)
	var stars: int = Campaign.get_stars(level)
	if unlocked:
		button.text = "%d\n%s" % [level, _stars_text(stars)]
	else:
		button.text = "LOCKED\n%d" % level
		button.disabled = true
		button.modulate = Color(0.45, 0.45, 0.45, 1.0)
	if level == Campaign.current_level and unlocked:
		button.add_theme_color_override("font_color", Color(1.0, 0.9, 0.35))
	# Theme colour stripe along the top edge of the button.
	var stripe := ColorRect.new()
	stripe.color = THEME_COLORS[Campaign.theme_for_level(level) % THEME_COLORS.size()]
	stripe.set_anchors_preset(Control.PRESET_TOP_WIDE)
	stripe.offset_bottom = 4.0
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(stripe)
	if unlocked:
		button.pressed.connect(_on_level_pressed.bind(level))
	return button


func _stars_text(stars: int) -> String:
	if stars <= 0:
		return "- - -"
	return "★".repeat(stars) + "☆".repeat(3 - stars)


func _on_level_pressed(level: int) -> void:
	if not Campaign.is_unlocked(level):
		return
	Campaign.current_level = level
	get_tree().change_scene_to_file(CAMPAIGN_ROOM_SCENE)


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(TITLE_SCENE)
