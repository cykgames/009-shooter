## LevelSelect — campaign level picker (100 levels, 5-col scrollable grid).
## UI is built in code so the .tscn stays minimal. Locked levels are disabled;
## the current level is highlighted; stars show per cleared level.
class_name LevelSelect
extends Control

const COLS := 5
const MAX_LEVEL := 100
const TITLE_SCENE := "res://addons/top_down/scenes/ui/screens/title.tscn"
const CAMPAIGN_SCENE := "res://scenes/campaign/campaign_room.tscn"

func _ready() -> void:
	_build()

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.06, 0.11)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var title := Label.new()
	title.text = "CAMPAIGN"
	title.add_theme_font_size_override("font_size", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-120, 14)
	title.size = Vector2(240, 40)
	add_child(title)

	var info := Label.new()
	info.name = "InfoLabel"
	info.add_theme_font_size_override("font_size", 14)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.set_anchors_preset(Control.PRESET_CENTER_TOP)
	info.position = Vector2(-170, 50)
	info.size = Vector2(340, 22)
	add_child(info)
	_refresh_info(info)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 80
	scroll.offset_bottom = -60
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var grid := GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	center.add_child(grid)
	for i in range(1, MAX_LEVEL + 1):
		grid.add_child(_make_level_button(i))

	var back := Button.new()
	back.text = "Back"
	back.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	back.position = Vector2(16, -50)
	back.size = Vector2(100, 38)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(TITLE_SCENE))
	add_child(back)

	var reset := Button.new()
	reset.text = "Reset"
	reset.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	reset.position = Vector2(-116, -50)
	reset.size = Vector2(100, 38)
	reset.pressed.connect(_on_reset)
	add_child(reset)

func _refresh_info(info: Label) -> void:
	var total := 0
	for lv in range(1, MAX_LEVEL + 1):
		total += Campaign.get_stars(lv)
	info.text = "Unlocked %d/100   Stars %d/300   Lives %d" % [Campaign.unlocked_level, total, Campaign.lives]

func _make_level_button(i: int) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(64, 56)
	if Campaign.is_unlocked(i):
		var s := Campaign.get_stars(i)
		btn.text = "%d\n%s" % [i, "★".repeat(s) if s > 0 else "-"]
		btn.pressed.connect(_on_level_pressed.bind(i))
		if i == Campaign.current_level:
			btn.modulate = Color(1.0, 0.92, 0.5)
	else:
		btn.text = str(i)
		btn.disabled = true
		btn.modulate = Color(0.45, 0.45, 0.5)
	return btn

func _on_level_pressed(i: int) -> void:
	Campaign.current_level = i
	Campaign.save()
	get_tree().change_scene_to_file(CAMPAIGN_SCENE)

func _on_reset() -> void:
	Campaign.reset_progress()
	get_tree().reload_current_scene()