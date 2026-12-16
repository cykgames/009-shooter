class_name DoorAffordance
extends Node

## Visual affordance for a room exit (SceneEntry door).
##
## While the player stands on the door area a chevron hint and a soft glow
## pulse, so exits read as usable. The Area2D itself is untouched - traversal
## timing and collision stay exactly as before. One looping Tween is created in
## _ready() and only paused/resumed.
##
## Arena lock (scene critique LOW-3): when `fight_bool_resource` is wired and
## true, the exits are blocked - the hint must not promise an exit that does
## not exist, so the affordance re-evaluates on every fight-bool change.

@export var area:Area2D
@export var hint:Node2D
@export var glow:PointLight2D
@export var pulse_seconds:float = 0.55
@export var hint_lift:float = 3.0
## Arena lock source (BoolResource). Null disables the lock check (entry-hall
## doors that are never blocked).
@export var fight_bool_resource:BoolResource

var hint_visible:bool
var occupants:int

var _pulse:float
var _tween:Tween
var _hint_base:Vector2

func _ready()->void:
	if area == null || hint == null:
		return
	_hint_base = hint.position
	hint.visible = false
	if glow != null:
		glow.visible = false
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)
	if fight_bool_resource != null && !fight_bool_resource.updated.is_connected(_on_fight_changed):
		fight_bool_resource.updated.connect(_on_fight_changed)
	
	_tween = create_tween().set_loops()
	_tween.tween_method(_set_pulse, 0.0, 1.0, pulse_seconds)
	_tween.tween_method(_set_pulse, 1.0, 0.0, pulse_seconds)
	_tween.pause()

func _on_body_entered(_body:Node2D)->void:
	occupants += 1
	_refresh()

func _on_body_exited(_body:Node2D)->void:
	occupants = maxi(0, occupants - 1)
	_refresh()

func _on_fight_changed()->void:
	# The player may be standing on the door while the arena locks / unlocks.
	_refresh()

func _is_locked()->bool:
	return fight_bool_resource != null && fight_bool_resource.value

func _refresh()->void:
	_set_active(occupants > 0 && not _is_locked())

func _set_active(value:bool)->void:
	if hint_visible == value:
		return
	hint_visible = value
	hint.visible = value
	if glow != null:
		glow.visible = value
	if _tween == null:
		return
	if value:
		_set_pulse(0.0)
		_tween.play()
	else:
		_tween.pause()

func _set_pulse(value:float)->void:
	_pulse = value
	hint.modulate.a = lerpf(0.45, 1.0, value)
	hint.position = _hint_base + Vector2(0.0, -hint_lift * value)
	# LOW-1 (scene critique): the hint strip is 2 frames; animate it instead of
	# pinning frame 0 (door_hint_strip2.png frame 1 was authored but never shown).
	if hint is Sprite2D:
		var _spr:Sprite2D = hint as Sprite2D
		if _spr.hframes > 1:
			_spr.frame = int(value * float(_spr.hframes)) % _spr.hframes
	if glow != null:
		glow.energy = lerpf(0.35, 0.85, value)
