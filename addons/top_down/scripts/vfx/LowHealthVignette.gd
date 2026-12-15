class_name LowHealthVignette
extends TextureRect

## Screen-edge darkening that fades in as the player's HP drops below
## `threshold_ratio` and pulses slowly while it is active.
##
## Cost profile: exactly one looping Tween is created in _ready(). It is paused
## while the player is healthy (so nothing runs at all in the common case) and is
## only ever play()/pause()ed afterwards - no Tween is allocated per hit, and the
## fade in/out is driven by the pulse callback instead of a second tween.

@export var health_resource:HealthResource
## HP ratio (0..1) below which the vignette starts.
@export var threshold_ratio:float = 0.4
@export var max_alpha:float = 0.6
@export var pulse_seconds:float = 1.2
## How quickly the current alpha chases the target on each pulse callback.
@export var chase_speed:float = 0.18

var _target:float
var _current:float
var _pulse:float
var _tween:Tween

func _ready()->void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false
	if health_resource == null:
		health_resource = load("res://addons/top_down/resources/health_resource/player_health.tres")
	assert(health_resource != null)
	health_resource.hp_changed.connect(_refresh)
	health_resource.max_hp_changed.connect(_refresh)
	health_resource.full.connect(_refresh)
	health_resource.reset_update.connect(_refresh)
	health_resource.damaged.connect(_refresh)
	
	_tween = create_tween().set_loops()
	_tween.tween_method(_set_pulse, 0.0, 1.0, pulse_seconds * 0.5)
	_tween.tween_method(_set_pulse, 1.0, 0.0, pulse_seconds * 0.5)
	_tween.pause()
	_refresh()

func _refresh()->void:
	var _ratio:float = 1.0
	if health_resource.max_hp > 0.0:
		_ratio = clampf(health_resource.hp / health_resource.max_hp, 0.0, 1.0)
	
	if _ratio >= threshold_ratio:
		_target = 0.0
	else:
		var _falloff:float = 1.0 - _ratio / maxf(threshold_ratio, 0.0001)
		_target = clampf(max_alpha * _falloff, 0.0, max_alpha)
	
	if _target > 0.0:
		visible = true
		if _tween != null:
			_tween.play()

func _set_pulse(value:float)->void:
	_pulse = value
	_current = lerpf(_current, _target, chase_speed)
	if _target <= 0.0 && _current < 0.002:
		_current = 0.0
		_apply()
		if _tween != null:
			_tween.pause()
		visible = false
		return
	_apply()

func _apply()->void:
	# Pulse only modulates the level, never reveals more than max_alpha.
	modulate.a = _current * lerpf(0.78, 1.0, _pulse)
