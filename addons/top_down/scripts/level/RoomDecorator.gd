class_name RoomDecorator
extends Node

## Deterministically dresses a room with props, floor-detail tiles and lights.
##
## Everything placed here is visual only: props carry no collision, no groups
## and no gameplay references, so navigation, spawn logic and difficulty are
## untouched. Layouts come from `theme_id` + `seed_value` + `placement_mode`, so
## a room looks identical on every visit while two rooms with different themes
## get *structurally* different decoration (different prop sets, different
## placement strategy, different floor-detail tiles) instead of a recoloured copy
## of the same arrangement.
##
## build() is idempotent and safe to call off-tree, which lets tooling fingerprint
## a room without instantiating gameplay.

enum PlacementMode {
	SCATTER, ## spread over anything walkable
	WALL_HUG, ## hug wall / obstacle tiles, keeps the middle of the room open
	RING, ## band around the room centre, leaves core and edges free
}

@export var theme_id:StringName = &"generic"
@export var seed_value:int = 0
@export var placement_mode:PlacementMode = PlacementMode.SCATTER

@export var prop_scenes:Array[PackedScene] = []
@export var prop_count:int = 10
@export var prop_spacing:float = 22.0
@export var prop_scale_min:float = 0.9
@export var prop_scale_max:float = 1.15
## Index into prop_scenes of the prop that carries a PointLight2D, -1 for none.
@export var light_prop_index:int = -1
## Hard cap on lights placed by this decorator (mobile 2D-light budget).
@export var light_budget:int = 2

@export var floor_atlas_source:int = 1
@export var floor_atlas_coords:Array[Vector2i] = []
@export var floor_tile_count:int = 16
@export var floor_spacing:float = 16.0

@export var avoid_radius:float = 22.0
@export var avoid_nodes:Array[Node2D] = []

@export var floor_layer:TileMapLayer
## Layers whose filled cells are walls/holes and must stay prop free.
@export var blocking_layers:Array[TileMapLayer] = []
@export var decor_root:Node2D
@export var floor_decor_layer:TileMapLayer

var props_placed:int
var floor_tiles_placed:int
var lights_placed:int
var build_passes:int

func _ready()->void:
	# Deferred: _ready() runs while the room is still setting up its children, and
	# add_child() on the decor root is rejected in that phase. One frame later the
	# props appear, which is invisible because the room fade-in covers it.
	build.call_deferred()

## Places everything once. Repeat calls are no-ops.
func build()->void:
	if build_passes > 0:
		return
	build_passes = 1
	var _rng:RandomNumberGenerator = RandomNumberGenerator.new()
	_rng.seed = hash(String(theme_id) + ":" + str(seed_value) + ":" + str(int(placement_mode)))
	_decorate_floor(_rng)
	_place_props(_rng)

# ---------------------------------------------------------------------------
# cell selection
# ---------------------------------------------------------------------------

func _candidate_cells()->Array[Vector2i]:
	var _out:Array[Vector2i] = []
	if floor_layer == null:
		return _out
	var _cells:Array[Vector2i] = floor_layer.get_used_cells()
	_cells.sort()
	for _cell:Vector2i in _cells:
		if _is_blocked(_cell):
			continue
		if not _is_clear_of_avoid(_cell):
			continue
		_out.append(_cell)
	return _out

func _ordered_candidates(rng:RandomNumberGenerator)->Array[Vector2i]:
	var _cells:Array[Vector2i] = _candidate_cells()
	match placement_mode:
		PlacementMode.WALL_HUG:
			_shuffle(_cells, rng)
			_cells.sort_custom(_by_wall_proximity)
		PlacementMode.RING:
			var _center:Vector2 = _centroid(_cells)
			var _max_radius:float = 1.0
			for _cell:Vector2i in _cells:
				_max_radius = maxf(_max_radius, _cell_position(_cell).distance_to(_center))
			_shuffle(_cells, rng)
			_cells.sort_custom(_by_ring_offset.bind(_center, _max_radius))
		_:
			_shuffle(_cells, rng)
	return _cells

func _is_blocked(cell:Vector2i)->bool:
	for _layer:TileMapLayer in blocking_layers:
		if _layer != null && _layer.get_cell_source_id(cell) != -1:
			return true
	return false

func _is_clear_of_avoid(cell:Vector2i)->bool:
	if avoid_radius <= 0.0 || avoid_nodes.is_empty():
		return true
	var _pos:Vector2 = _cell_position(cell)
	for _node:Node2D in avoid_nodes:
		if _node == null:
			continue
		if _pos.distance_to(_node.global_position) < avoid_radius:
			return false
	return true

func _cell_position(cell:Vector2i)->Vector2:
	return floor_layer.map_to_local(cell) + floor_layer.global_position - decor_root.global_position

func _centroid(cells:Array[Vector2i])->Vector2:
	if cells.is_empty():
		return Vector2.ZERO
	var _sum:Vector2 = Vector2.ZERO
	for _cell:Vector2i in cells:
		_sum += _cell_position(_cell)
	return _sum / float(cells.size())

func _by_wall_proximity(a:Vector2i, b:Vector2i)->bool:
	return _blocked_neighbours(a) > _blocked_neighbours(b)

func _by_ring_offset(a:Vector2i, b:Vector2i, center:Vector2, max_radius:float)->bool:
	return absf(_ring_offset(a, center, max_radius)) < absf(_ring_offset(b, center, max_radius))

func _ring_offset(cell:Vector2i, center:Vector2, max_radius:float)->float:
	var _normalised:float = _cell_position(cell).distance_to(center) / maxf(max_radius, 1.0)
	return _normalised - RING_BAND

const RING_BAND:float = 0.62

func _blocked_neighbours(cell:Vector2i)->int:
	var _count:int
	for _offset:Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if _is_blocked(cell + _offset):
			_count += 1
	return _count

func _shuffle(array:Array, rng:RandomNumberGenerator)->void:
	for i:int in range(array.size() - 1, 0, -1):
		var j:int = rng.randi_range(0, i)
		var _swap:Variant = array[i]
		array[i] = array[j]
		array[j] = _swap

func _too_close(placed:Array[Vector2], position:Vector2, spacing:float)->bool:
	for _other:Vector2 in placed:
		if position.distance_to(_other) < spacing:
			return true
	return false

# ---------------------------------------------------------------------------
# placement
# ---------------------------------------------------------------------------

func _place_props(rng:RandomNumberGenerator)->void:
	if decor_root == null || prop_scenes.is_empty() || prop_count <= 0:
		return
	var _cells:Array[Vector2i] = _ordered_candidates(rng)
	var _placed_positions:Array[Vector2] = []
	for _cell:Vector2i in _cells:
		if props_placed >= prop_count:
			break
		var _position:Vector2 = _cell_position(_cell)
		if _too_close(_placed_positions, _position, prop_spacing):
			continue
		var _scene:PackedScene = _pick_prop_scene(rng)
		if _scene == null:
			continue
		var _prop:Node2D = _scene.instantiate()
		var _scale:float = rng.randf_range(prop_scale_min, prop_scale_max)
		var _flip:float = 1.0 if rng.randf() < 0.5 else -1.0
		_prop.position = _position + Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-1.0, 1.0))
		_prop.scale = Vector2(_scale * _flip, _scale)
		decor_root.add_child(_prop)
		_placed_positions.append(_position)
		props_placed += 1

func _pick_prop_scene(rng:RandomNumberGenerator)->PackedScene:
	var _index:int = rng.randi_range(0, prop_scenes.size() - 1)
	if _index == light_prop_index && lights_placed >= light_budget:
		# Light budget spent: substitute the next prop so torches stay rare.
		if prop_scenes.size() < 2:
			return null
		_index = (_index + 1) % prop_scenes.size()
	var _scene:PackedScene = prop_scenes[_index]
	if _index == light_prop_index:
		lights_placed += 1
	return _scene

func _decorate_floor(rng:RandomNumberGenerator)->void:
	if floor_decor_layer == null || floor_atlas_coords.is_empty() || floor_tile_count <= 0:
		return
	if floor_layer == null:
		return
	var _cells:Array[Vector2i] = floor_layer.get_used_cells()
	_cells.sort()
	_shuffle(_cells, rng)
	var _placed:Array[Vector2] = []
	var _pick:int
	for _cell:Vector2i in _cells:
		if floor_tiles_placed >= floor_tile_count:
			break
		if _is_blocked(_cell):
			continue
		var _position:Vector2 = floor_layer.map_to_local(_cell)
		if _too_close(_placed, _position, floor_spacing):
			continue
		var _atlas:Vector2i = floor_atlas_coords[_pick % floor_atlas_coords.size()]
		_pick += 1
		floor_decor_layer.set_cell(_cell, floor_atlas_source, _atlas)
		floor_tiles_placed += 1
		_placed.append(_position)
