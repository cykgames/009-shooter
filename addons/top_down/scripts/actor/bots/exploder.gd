class_name Exploder
extends Node2D
## Death explosion for the exploder enemy (CAMPAIGN_DESIGN section 3).
##
## On ActorDamage.actor_died, waits a 0.3 s fuse, then spawns the existing
## explosion VFX (impact_instance_resource -> explosion_0.tscn) at the death
## position and damages every physics body within radius 28 for 15 damage.
## Damage is applied directly through the target's ResourceNode "health"
## resource (HealthResource.add_hp), the same resource ActorDamage uses.
## Bodies without a ResourceNode/health are ignored.

@export var actor_damage:Node
@export var explosion_instance:InstanceResource

@export var fuse_time:float = 0.3
@export var explosion_radius:float = 28.0
@export var explosion_damage:float = 15.0

var _exploded:bool = false


func _ready() -> void:
	if actor_damage != null and actor_damage.has_signal(&"actor_died"):
		if !actor_damage.is_connected(&"actor_died", _on_actor_died):
			actor_damage.connect(&"actor_died", _on_actor_died)


func _on_actor_died() -> void:
	if _exploded:
		return
	_exploded = true
	var _position:Vector2 = owner.global_position if owner != null else global_position
	# Fuse: detonate after fuse_time even if this node is pooled/freed meanwhile.
	var _tree:SceneTree = get_tree()
	if _tree == null:
		return
	await _tree.create_timer(fuse_time).timeout
	if !is_inside_tree():
		# Node was returned to the pool; still detonate at the recorded spot.
		_detonate(_position)
		return
	_detonate(_position)


func _detonate(position:Vector2) -> void:
	if explosion_instance != null:
		var _config:Callable = func(inst:Node) -> void:
			inst.global_position = position
		explosion_instance.instance(_config)
	_apply_damage(position)


func _apply_damage(center:Vector2) -> void:
	var _space:PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var _params:PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	var _shape:CircleShape2D = CircleShape2D.new()
	_shape.radius = explosion_radius
	_params.shape = _shape
	_params.transform = Transform2D(0.0, center)
	_params.collision_mask = 2  # player layer
	_params.collide_with_areas = false
	_params.collide_with_bodies = true
	for _hit:Dictionary in _space.intersect_shape(_params, 16):
		var _collider:Object = _hit.get("collider")
		if _collider is Node and is_instance_valid(_collider):
			_damage_node(_collider as Node)


func _damage_node(node:Node) -> void:
	if !node.has_node("ResourceNode"):
		return
	var _resource_node:Node = node.get_node("ResourceNode")
	if !_resource_node.has_method("get_resource"):
		return
	var _health:Object = _resource_node.call("get_resource", "health")
	if _health != null and _health.has_method("add_hp"):
		_health.call("add_hp", -explosion_damage)
