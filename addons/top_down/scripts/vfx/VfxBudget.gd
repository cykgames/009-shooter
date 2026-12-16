class_name VfxBudgetApi
extends Node
## Global budget keeper for ephemeral effects (muzzle flashes, impact sparks,
## spawn dust, ...).
##
## Registered as the `VfxBudget` autoload so every spawner shares one cap and
## the numbers are readable from tools/tests without instrumenting each caller.
## A caller acquires a slot before spawning and the slot is released when the
## effect node leaves the tree (pool return or free) - or, if the node never made
## it into the tree at all, by the watchdog in attach(). Deliberately has no
## _process().

## Limit used for keys that never called set_limit().
@export var default_limit:int = 16

## Limits that must be in effect from boot, before the first spawner exists
## (perf critique F6: the impact cap used to appear only when the first
## ProjectileImpact._ready() ran, so the very first bullets were ungated).
## Keep in sync with the authored component values (ProjectileImpact.max_concurrent).
## reset_key() clears counters only - these limits survive room resets.
@export var seeded_limits:Dictionary = {&"impact": 12}

## How many deferred checks an effect gets before the budget assumes it never
## reached the scene tree and reclaims its slot (see attach()).
@export var attach_grace_frames:int = 30

var _limits:Dictionary = {}
var _active:Dictionary = {}
var _spawned:Dictionary = {}
var _denied:Dictionary = {}

# Deliberately no _process(): this autoload is pure bookkeeping, every number is
# updated by the callers and read by tools/tests.

func _ready()->void:
	for _key in seeded_limits:
		set_limit(_key, int(seeded_limits[_key]))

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

## Release the slot owned by `node` exactly once, whichever end it has.
##
## The normal path is tree_exiting (pool return or free while inside the tree).
## That alone is not enough: InstanceResource.instance() only queues the node
## (add_child.call_deferred), so if the room-scoped parent reference is already
## gone when the deferred add runs, the node never enters the tree, tree_exiting
## never fires, and the slot is lost for the whole session (VfxBudget is an
## autoload and nothing resets these keys in production). The watchdog below
## covers that case: it re-checks the node every frame until it either enters the
## tree (tree_exiting then owns the release) or disappears / times out.
func attach(node:Node, key:StringName)->void:
	if node == null:
		return
	# Shared one-shot latch: tree_exiting and the watchdog can both fire, and a
	# pooled node can be re-attached later; only the first release counts.
	var _latch:Dictionary = {"done": false}
	var _release:Callable = func()->void:
		if _latch.done:
			return
		_latch.done = true
		release(key)
	node.tree_exiting.connect(_release, CONNECT_ONE_SHOT)
	if not node.is_inside_tree():
		_watch_attach.call_deferred(weakref(node), key, _release, 0)

func _watch_attach(node_ref:WeakRef, key:StringName, release_once:Callable, attempt:int)->void:
	var _node:Object = node_ref.get_ref()
	if _node == null:
		# Freed before it was ever added to the tree.
		release_once.call()
		return
	if (_node as Node).is_inside_tree():
		# tree_exiting is guaranteed from now on.
		return
	if attempt < attach_grace_frames:
		_watch_attach.call_deferred(node_ref, key, release_once, attempt + 1)
	else:
		# Orphaned: the deferred add never happened.
		release_once.call()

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
