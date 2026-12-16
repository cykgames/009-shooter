class_name HealthPanel
extends Node

@export var health_resource:HealthResource

@export var label:Label

@export var progress_shader:ShaderMaterial

@export var tween_time:float = 0.5

## Low-HP state colour (visual critique L-3): a plain font-colour swap, no
## Tween - the no-Tween-per-hit property is untouched.
const LOW_HP_RATIO := 0.35
const MID_HP_RATIO := 0.6
const LOW_HP_COLOR := Color(1.0, 0.32, 0.28)
const MID_HP_COLOR := Color(1.0, 0.78, 0.38)

## Damage animation is integrated in _process() (only while a bar is actually
## moving) instead of creating two new Tweens on every hp_changed, so a long
## fight allocates nothing while the visible result - a cubic ease-out foreground
## bar and a cubic ease-in middle bar chasing the new HP value - is unchanged.
## The no-Tween property is asserted by tools/w6_polish_test.gd, which scans this
## file for `create_tween(` and watches is_processing() across hits (a counter
## that is never written cannot fail, so there is deliberately no counter here).

var value_front:float
var value_middle:float

var _target:float
var _front_from:float
var _middle_from:float
var _elapsed:float

func _ready()->void:
	health_resource.reset_update.connect(_on_reset)
	health_resource.max_hp_changed.connect(_on_reset)
	health_resource.hp_changed.connect(_update)
	set_process(false)
	_on_reset()

func _on_reset()->void:
	label.text = "%d/%d" % [health_resource.hp, health_resource.max_hp]
	value_front = health_resource.hp / health_resource.max_hp
	value_middle = value_front
	_target = value_front
	set_process(false)
	progress_shader.set_shader_parameter("progress_foreground", value_front)
	progress_shader.set_shader_parameter("progress_middle", value_middle)
	_apply_state_color()

func _update()->void:
	label.text = "%d/%d" % [health_resource.hp, health_resource.max_hp]
	_apply_state_color()
	# Restart the chase from wherever the bars are right now - same as killing and
	# re-creating the tweens used to do, without allocating anything.
	_target = health_resource.hp / health_resource.max_hp
	_front_from = value_front
	_middle_from = value_middle
	_elapsed = 0.0
	set_process(true)

func _apply_state_color()->void:
	if label == null || health_resource == null || health_resource.max_hp <= 0.0:
		return
	var _ratio:float = health_resource.hp / health_resource.max_hp
	if _ratio < LOW_HP_RATIO:
		label.add_theme_color_override("font_color", LOW_HP_COLOR)
	elif _ratio < MID_HP_RATIO:
		label.add_theme_color_override("font_color", MID_HP_COLOR)
	else:
		label.remove_theme_color_override("font_color")

func _process(delta:float)->void:
	_elapsed += delta
	# Front bar: tween_time * 0.5, EASE_OUT/CUBIC. Middle bar: tween_time,
	# EASE_IN/CUBIC. Same durations and curves as the previous Tween pair.
	var _front_t:float = clampf(_elapsed / maxf(tween_time * 0.5, 0.0001), 0.0, 1.0)
	var _middle_t:float = clampf(_elapsed / maxf(tween_time, 0.0001), 0.0, 1.0)
	_tween_front(lerpf(_front_from, _target, _ease_out_cubic(_front_t)))
	_tween_middle(lerpf(_middle_from, _target, _ease_in_cubic(_middle_t)))
	if _front_t >= 1.0 && _middle_t >= 1.0:
		set_process(false)

func _tween_front(value:float)->void:
	value_front = value
	progress_shader.set_shader_parameter("progress_foreground", value_front)

func _tween_middle(value:float)->void:
	value_middle = value
	progress_shader.set_shader_parameter("progress_middle", value_middle)

static func _ease_in_cubic(t:float)->float:
	return t * t * t

static func _ease_out_cubic(t:float)->float:
	var _inverted:float = 1.0 - t
	return 1.0 - _inverted * _inverted * _inverted
