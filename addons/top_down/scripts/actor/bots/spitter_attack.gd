class_name SpitterAttack
extends Node
## Ranged behaviour for the spitter enemy (CAMPAIGN_DESIGN section 3).
##
## Keeps a preferred band of 48-96 px from the target: steers away when too
## close, toward when too far, and fires a projectile every ~2 s while inside
## the band. Movement steering is best-effort: the enemy_ai TargetDirection
## module also writes the input axis, so this node only overrides the axis
## when outside the band; firing is independent of that.
##
## Projectile: reuses the existing big_jelly_projectile InstanceResource
## (its JellySpawner side effect is accepted for this first pass). The config
## callback retunes speed to 90 and base damage to 8 before the instance is
## added to the tree (InstanceResource.instance adds deferred).

@export var bot_input:BotInput
@export var target_finder:TargetFinder
@export var projectile_instance:InstanceResource

@export var min_range:float = 48.0
@export var max_range:float = 96.0
@export var fire_interval:float = 2.0
@export var projectile_speed:float = 90.0
@export var projectile_damage:float = 8.0

var _fire_timer:float = 0.0


func _ready() -> void:
	# Start with a short delay so a freshly spawned spitter does not fire
	# on its first frame.
	_fire_timer = fire_interval * 0.5


func _physics_process(delta:float) -> void:
	if bot_input == null or target_finder == null:
		return
	if target_finder.target_count < 1 or target_finder.closest == null:
		return
	if !is_instance_valid(target_finder.closest):
		return

	var _to_target:Vector2 = target_finder.closest.global_position - bot_input.global_position
	var _distance:float = _to_target.length()
	if _distance <= 0.001:
		return
	var _direction:Vector2 = _to_target / _distance

	# Distance keeping: only steer when outside the preferred band.
	if _distance < min_range:
		bot_input.input_resource.set_axis((-_direction * bot_input.axis_compensation).normalized())
	elif _distance > max_range:
		bot_input.input_resource.set_axis((_direction * bot_input.axis_compensation).normalized())
	bot_input.input_resource.set_aim_direction(_direction)

	_fire_timer -= delta
	if _fire_timer > 0.0:
		return
	if _distance < min_range or _distance > max_range:
		return
	_fire_timer = fire_interval
	_fire(target_finder.closest.global_position)


func _fire(target_position:Vector2) -> void:
	if projectile_instance == null:
		return
	var _origin:Vector2 = bot_input.global_position
	var _config:Callable = func(inst:Node) -> void:
		if inst is Projectile2D:
			var _proj:Projectile2D = inst as Projectile2D
			_proj.global_position = _origin
			_proj.destination = target_position
			_proj.speed = projectile_speed
			if _proj.damage_data_resource != null and !_proj.damage_data_resource.base_damage.is_empty():
				_proj.damage_data_resource.base_damage[0].value = projectile_damage
	projectile_instance.instance(_config)
