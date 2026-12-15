extends Node
## Global budget keeper for ephemeral effects (muzzle flashes, impact sparks,
## spawn dust, ...).
##
## Registered as the `VfxBudget` autoload so every spawner shares one cap and
## the numbers are readable from tools/tests without instrumenting each caller.
## A caller acquires a slot before spawning and the slot is released
## automatically when the effect node leaves the tree (pool return or free), so
## a pooled effect can never leak budget. Deliberately has no _process().

## Limit used for keys that never called set_limit().
@export var default_limit:int = 16

var _limits:Dictionary = {}
var _active:Dictionary = {}
var _spawned:Dictionary = {}
var _denied:Dictionary = {}

func _ready()->void:
	# Pure bookkeeping: never schedule a process callback.
	set_process(false)

func set_limit(key:StringName, limit:int)->void:
	_limits[key] = maxi(1, limit)

func get_limit(key:StringName)->int:
	return int(_limits.get(key, default_limit))

## Returns false (and counts a denial) when the key is already at its cap.
func try_acquire(key:StringName)->bool:
	var _current:int = int(_active.get(key, 0))
	if _current >= get_limit(key):
		_denied[key] = int(_denied.get(key, 0)) + 1
		return false
	_active[key] = _current + 1
	_spawned[key] = int(_spawned.get(key, 0)) + 1
	return true

func release(key:StringName)->void:
	_active[key] = maxi(0, int(_active.get(key, 0)) - 1)

## Release the slot when `node` leaves the tree. Each acquire attaches exactly
## one one-shot listener, matching the single release.
func attach(node:Node, key:StringName)->void:
	if node == null:
		return
	node.tree_exiting.connect(release.bind(key), CONNECT_ONE_SHOT)

func active_count(key:StringName)->int:
	return int(_active.get(key, 0))

func spawned_count(key:StringName)->int:
	return int(_spawned.get(key, 0))

func denied_count(key:StringName)->int:
	return int(_denied.get(key, 0))

func reset_key(key:StringName)->void:
	_active.erase(key)
	_spawned.erase(key)
	_denied.erase(key)

func snapshot()->Dictionary:
	return {
		"limits": _limits.duplicate(),
		"active": _active.duplicate(),
		"spawned": _spawned.duplicate(),
		"denied": _denied.duplicate(),
	}
