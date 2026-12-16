class_name InstanceResource
extends Resource

signal updated
signal scene_changed

## Using file path to a scene no not cause cyclic reference when including in scenes.
## Scene file will be loaded when instancing scene for the first time
@export var scene_path:String

## Reference to a node that will be used as a parent.
@export var parent_reference_resource:ReferenceNodeResource

## After first instance crewation a scene file is cached
var scene:PackedScene

## Collect references of all active instances
var active_list:Array[Node]

## Inactive scenes with a PoolNode are put in the list, to pull out when a new one is needed, instead of instancing every time.
var pool_list:Array[Node]

## Pooling observability counters (W6). pool_hits = instance served from
## pool_list, pool_misses = instance that had to instantiate the scene. Not
## exported on purpose: they are runtime state and must never be saved into a
## .tres.
var pool_hits:int
var pool_misses:int

## Maximum nodes kept in the pool (perf critique F4: pools used to be retained
## for the whole process lifetime with no cap and no trim path). Returns beyond
## the cap are freed instead of pooled; room transitions call trim_pools() via
## PreloadResource.trim_all_pools(). 0 disables the cap.
@export var max_pool_size:int = 16

## Function uses Threads so connect single shot Callable to scene_changed before calling this function if scene is null.
func preload_scene(use_thread:bool = true)->void:
	if scene != null:
		return
	# TODO: check if platform can use Threads. If no then use regular load.
	if use_thread:
		ThreadUtility.load_resource(scene_path, set_scene)
	else:
		set_scene(load(scene_path))

func set_scene(value:PackedScene)->void:
	scene = value
	#print("InstanceResource [INFO]: loaded ", resource_name)
	scene_changed.emit()

func _create_instance()->Node:
	# Use pooled instances first
	if !pool_list.is_empty():
		var _node:Node = pool_list.pop_back()
		active_list.append(_node)
		pool_hits += 1
		updated.emit()
		return _node
	
	var _node:Node = scene.instantiate()
	active_list.append(_node)
	pool_misses += 1
	
	if _node.has_node("PoolNode"):
		var _pool_node:PoolNode = _node.get_node("PoolNode")
		_pool_node.pool_requested.connect(_return_to_pool.bind(_node))
	
	_node.tree_exiting.connect(_erase.bind(_node))
	updated.emit()
	return _node

## Pass a config_callback to configure instance before it is added the scene tree
func instance(config_callback:Callable = Callable())->Node:
	assert(parent_reference_resource != null)
	assert(parent_reference_resource.node != null)
	
	# using threaded preload is recommended to remove stutters 
	if scene == null:
		set_scene(load(scene_path))
	
	var _node:Node = _create_instance()
	if config_callback.is_valid():
		config_callback.call(_node)
	assert(_node.get_parent() == null)
	parent_reference_resource.node.add_child.call_deferred(_node)
	return _node

## Remove from active instance list
func _erase(node:Node)->void:
	active_list.erase(node)
	updated.emit()

## Apparently, physics thread or other reason, this can be called more than once
func _return_to_pool(node:Node)->void:
	
	assert(node.get_parent() == parent_reference_resource.node)
	_handle_return.call_deferred(node)

func _handle_return(node:Node)->void:
	assert(node.get_parent() == parent_reference_resource.node)
	
	node.tree_exiting.connect(_on_returned.bind(node), CONNECT_ONE_SHOT)
	parent_reference_resource.node.remove_child(node)

## Cap-aware pool append (perf critique F4). Runs synchronously inside
## tree_exiting so several returns in the same frame each see the pool size at
## that moment: beyond max_pool_size the node is freed instead of pooled.
func _on_returned(node:Node)->void:
	if max_pool_size > 0 && pool_list.size() >= max_pool_size:
		node.queue_free()
		return
	pool_list.append(node)

## Free every pooled node. Room transitions call this via
## PreloadResource.trim_all_pools() so pooled nodes cannot accumulate for the
## whole process lifetime (perf critique F4).
func trim_pools()->void:
	for _node:Node in pool_list:
		if is_instance_valid(_node):
			_node.queue_free()
	pool_list.clear()
