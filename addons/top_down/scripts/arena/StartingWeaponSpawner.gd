class_name StartingWeaponSpawner
extends Node2D

@export var exit_nodes:Array[SceneEntry]

@export var position_nodes:Array[Node2D]

@export var weapon_database:ItemCollectionResource

## Shared player inventory (weapon_inventory.tres). It is referenced with
## make_unique=false in player.tscn, so it persists in memory across scene
## reloads. room_start is the run entry point (also the Try Again target),
## so every run must start from an empty inventory -- otherwise weapons left
## over from a previous run fill the slots and later pickups fail().
@export var weapon_inventory:ItemCollectionResource

@export var weapon_pickup_instance_resource:InstanceResource

var collision_mask_list:Dictionary

var pickup_count:int

func _ready()->void:
	_reset_inventory()
	_disable_exits()
	_place_pickups()

func _reset_inventory()->void:
	if weapon_inventory == null:
		return
	weapon_inventory.list.clear()
	weapon_inventory.selected = 0
	weapon_inventory.updated.emit()

func _disable_exits()->void:
	for _exit:SceneEntry in exit_nodes:
		_exit.visible = false
		collision_mask_list[_exit] = _exit.collision_mask
		_exit.collision_mask = 0

func _enable_exits()->void:
	for _exit:SceneEntry in exit_nodes:
		_exit.visible = true
		_exit.collision_mask = collision_mask_list[_exit]

func _place_pickups()->void:
	var _item_list:Array[WeaponItemResource]
	for _item:WeaponItemResource in weapon_database.list:
		if !_item.unlocked:
			continue
		_item_list.append(_item)
	
	_item_list.shuffle()
	assert(!_item_list.is_empty())
	assert(!position_nodes.is_empty())
	pickup_count = min(position_nodes.size(), _item_list.size())
	for i:int in pickup_count:
		var _position:Vector2 = position_nodes[i].global_position
		var _item:WeaponItemResource = _item_list[i]
		weapon_pickup_instance_resource.instance(_pickup_config.bind(_position, _item))

func _pickup_config(inst:ItemPickup, pickup_position:Vector2, item_resource:WeaponItemResource)->void:
	inst.global_position = pickup_position
	inst.item_resource = item_resource
	inst.success.connect(_finish_pickups)

func _finish_pickups()->void:
	pickup_count -= 1
	if pickup_count > 0:
		return
	_enable_exits()
