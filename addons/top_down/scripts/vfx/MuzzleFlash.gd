class_name MuzzleFlash
extends Node

## Spawns a short animated flash at the weapon muzzle on every shot.
##
## Effects come from a pooled InstanceResource and are gated by the VfxBudget
## autoload, so a full-auto burst reuses nodes instead of instantiating them and
## can never exceed `max_concurrent` live effects. Purely cosmetic: nothing here
## touches damage, spread or fire rate.

@export var weapon_trigger:WeaponTrigger
## Node whose global_position the flash is emitted from (weapon tip).
@export var marker:Node2D
@export var flash_instance_resource:InstanceResource
@export var budget_key:StringName = &"muzzle"
@export var max_concurrent:int = 6
## Distance the flash is pushed away from the marker along the aim direction, so
## it reads as coming out of the barrel instead of from the player's centre.
@export var muzzle_distance:float = 10.0
@export var spread_degrees:float = 10.0
@export var scale_min:float = 0.85
@export var scale_max:float = 1.25
## Fixed by default so replays/tests are reproducible.
@export var jitter_seed:int = 20261215

var flashes_spawned:int
var flashes_denied:int

var _rng:RandomNumberGenerator
var _budget:Node

func _ready()->void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = jitter_seed
	_budget = get_node_or_null("/root/VfxBudget")
	if _budget != null:
		_budget.call("set_limit", budget_key, max_concurrent)
	if weapon_trigger != null && !weapon_trigger.shoot_event.is_connected(_on_shoot):
		weapon_trigger.shoot_event.connect(_on_shoot)

func _on_shoot()->void:
	if flash_instance_resource == null:
		return
	
	var _direction:Vector2 = Vector2.RIGHT
	if weapon_trigger != null:
		_direction = weapon_trigger.get_direction()
	if _direction == Vector2.ZERO:
		_direction = Vector2.RIGHT
	
	if _budget != null && !bool(_budget.call("try_acquire", budget_key)):
		flashes_denied += 1
		return
	
	var _position:Vector2 = _emit_position() + _direction * muzzle_distance
	var _angle:float = _direction.angle() + deg_to_rad(_rng.randf_range(-spread_degrees, spread_degrees))
	var _scale:float = _rng.randf_range(scale_min, scale_max)
	var _alpha:float = _rng.randf_range(0.85, 1.0)
	var _config_callback:Callable = func (inst:Node2D)->void:
		inst.global_position = _position
		inst.rotation = _angle
		inst.scale = Vector2(_scale, _scale)
		inst.modulate.a = _alpha
	
	var _node:Node = flash_instance_resource.instance(_config_callback)
	if _node == null:
		# Same contract as ProjectileImpact.spawn(): an effect that was never
		# created must hand its slot straight back, or the cap shrinks per miss.
		if _budget != null:
			_budget.call("release", budget_key)
		return
	flashes_spawned += 1
	if _budget != null:
		_budget.call("attach", _node, budget_key)

func _emit_position()->Vector2:
	if marker != null:
		return marker.global_position
	if owner is Node2D:
		return (owner as Node2D).global_position
	return Vector2.ZERO
