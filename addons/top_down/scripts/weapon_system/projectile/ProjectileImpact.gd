class_name ProjectileImpact
extends Node

@export var projectile:Projectile2D
@export var projectile_mover:ProjectileMover
@export var data_transmitter:DataChannelTransmitter
@export var impact_instance_resource:InstanceResource
## Shared VfxBudget key that caps how many of these effects may be alive at the
## same time. Empty disables gating (used by the big one-off explosions).
@export var budget_key:StringName = &""
@export var max_concurrent:int = 12

var impacts_spawned:int
var impacts_denied:int

var _budget:Node

func _ready()->void:
	assert(impact_instance_resource != null)
	data_transmitter.success.connect(spawn)
	projectile_mover.bounce_position.connect(spawn)
	projectile_mover.bounces_finished.connect(spawn)
	_budget = get_node_or_null("/root/VfxBudget")
	if _budget != null && budget_key != &"":
		_budget.call("set_limit", budget_key, max_concurrent)

func _config_callback(inst:Node2D)->void:
	inst.global_position = projectile.global_position
	var sprite:Sprite2D = inst.get_node("Sprite2D")
	sprite.rotation = projectile.direction.angle()

func spawn()->void:
	var _gated:bool = _budget != null && budget_key != &""
	if _gated && !bool(_budget.call("try_acquire", budget_key)):
		impacts_denied += 1
		return
	
	var _node:Node = impact_instance_resource.instance(_config_callback)
	if _node == null:
		if _gated:
			_budget.call("release", budget_key)
		return
	impacts_spawned += 1
	if _gated:
		_budget.call("attach", _node, budget_key)
