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

## Radius of the RING band, as a fraction of the room's largest cell radius.
const RING_BAND:float = 0.62
## Wall-proximity stencil; hoisted so the sort never rebuilds it per comparison.
const NEIGHBOUR_OFFSETS = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
## Largest |jitter| a prop receives (see _place_props); used to keep the
## delivered spacing equal to the authored prop_spacing.
const PROP_JITTER:Vector2 = Vector2(2.0, 1.0)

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

## Props placed per frame by the time-sliced builder (perf critique F2: the
## synchronous build cost 11-14 ms in ONE deferred call on every room entry -
## 65-85% of a 60 fps frame). The floor phase stays synchronous (it is a few
## tilemap writes); the prop phase is spread over ceil(prop_count / 3) frames.
const PROPS_PER_FRAME := 3

var _build_rng:RandomNumberGenerator
var _build_cells:Array[Vector2i] = []
var _build_cursor:int
var _build_placed_positions:Array[Vector2] = []
var _building:bool

func _ready()->void:
	# Deferred: _ready() runs while the room is still setting up its children, and
	# add_child() on the decor root is rejected in that phase. One frame later the
	# props appear, which is invisible because the room fade-in covers it.
	# The prop phase is additionally spread over several frames so a room entry
	# never spends 11-14 ms in a single call (perf critique F2).
	build_time_sliced.call_deferred()

## Places everything once, synchronously. Repeat calls are no-ops. Kept for
## tooling/tests that fingerprint a room off-tree (build() is safe off-tree).
func build()->void:
	if build_passes > 0:
		return
	build_passes = 1
	_begin_build()
	while _build_cursor < _build_cells.size() && props_placed < prop_count:
		_place_prop_step()

## Time-sliced build: floor + candidate list now, then PROPS_PER_FRAME prop
## steps per frame. Identical rng consumption order to build(), so the
## decoration is byte-identical on every path.
func build_time_sliced()->void:
	if build_passes > 0:
		return
	build_passes = 1
	_begin_build()
	if _build_cursor < _build_cells.size() && props_placed < prop_count:
		_building = true
		_pump_build()

func _begin_build()->void:
	var _rng:RandomNumberGenerator = RandomNumberGenerator.new()
	_rng.seed = hash(String(theme_id) + ":" + str(seed_value) + ":" + str(int(placement_mode)))
	_build_rng = _rng
	_decorate_floor(_rng)
	_build_cells.clear()
	_build_cursor = 0
	_build_placed_positions.clear()
	if decor_root == null || prop_scenes.is_empty() || prop_count <= 0:
		return
	_build_cells = _ordered_candidates(_rng)

func _pump_build()->void:
	if not is_inside_tree():
		# Room freed mid-build (fast transition): stop, the nodes go with it.
		_building = false
		return
	_place_prop_chunk(PROPS_PER_FRAME)
	if _build_cursor < _build_cells.size() && props_placed < prop_count:
		# NOT call_deferred(): a deferred call made from inside a deferred
		# callback runs in the SAME frame's queue flush, which collapsed the
		# whole build back into one frame. Wait for the next process frame.
		# (If this node is freed while suspended, the signal connection is
		# invalidated and the coroutine is simply abandoned.)
		await get_tree().process_frame
		if is_inside_tree():
			_pump_build()
		else:
			_building = false
	else:
		_building = false

func _place_prop_chunk(budget:int)->void:
	var _steps:int = 0
	while _build_cursor < _build_cells.size() && props_placed < prop_count && _steps < budget:
		_place_prop_step()
		_steps += 1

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
			# Blocked-neighbour count is a property of the cell, not of the
			# comparison: one O(n) pass instead of 4 tilemap lookups per sort
			# comparison (the old comparator made room_0's build spend ~10 ms in
			# TileMapLayer.get_cell_source_id, inside the room fade-in window).
			var _weights:Dictionary = {}
			for _cell:Vector2i in _cells:
				_weights[_cell] = _blocked_neighbours(_cell)
			_shuffle(_cells, rng)
			_cells.sort_custom(_by_weight.bind(_weights))
		PlacementMode.RING:
			# Same shape: cell positions (each one a map_to_local + two
			# global_position reads) are resolved once, not twice per comparison.
			var _positions:Dictionary = {}
			var _sum:Vector2 = Vector2.ZERO
			for _cell:Vector2i in _cells:
				var _pos:Vector2 = _cell_position(_cell)
				_positions[_cell] = _pos
				_sum += _pos
			var _center:Vector2 = _sum / float(maxi(1, _cells.size()))
			var _max_radius:float = 1.0
			for _cell:Vector2i in _cells:
				_max_radius = maxf(_max_radius, (_positions[_cell] as Vector2).distance_to(_center))
			var _keys:Dictionary = {}
			for _cell:Vector2i in _cells:
				var _normal:float = (_positions[_cell] as Vector2).distance_to(_center) / maxf(_max_radius, 1.0)
				_keys[_cell] = absf(_normal - RING_BAND)
			_shuffle(_cells, rng)
			_cells.sort_custom(_by_key.bind(_keys))
		_:
			_shuffle(_cells, rng)
	return _cells

## Comparators take the lookup table LAST: Callable.bind() appends its arguments
## to the end of the call, so `_by_weight.bind(weights)` invoked as (a, b) really
## runs `_by_weight(a, b, weights)`. Declaring the table first made every
## comparison fail with "Cannot convert argument 1 from Vector2i to Dictionary",
## which both flooded the log and left the array in shuffled order (the
## WALL_HUG / RING placement modes silently degraded to SCATTER).
func _by_weight(a:Vector2i, b:Vector2i, weights:Dictionary)->bool:
	return int(weights[a]) > int(weights[b])

func _by_key(a:Vector2i, b:Vector2i, keys:Dictionary)->bool:
	return float(keys[a]) < float(keys[b])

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

func _blocked_neighbours(cell:Vector2i)->int:
	var _count:int
	for _offset:Vector2i in NEIGHBOUR_OFFSETS:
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

## One candidate cell of the prop phase: jitter + spacing + scene pick +
## instantiate. The rng call order matches the old single-loop _place_props
## exactly, so build() and build_time_sliced() place identical rooms.
func _place_prop_step()->void:
	var _cell:Vector2i = _build_cells[_build_cursor]
	_build_cursor += 1
	var _position:Vector2 = _cell_position(_cell)
	# Spacing is validated against the position the prop actually lands on.
	# The old check used the un-jittered cell centre, so the delivered gap
	# could come out up to |2 * PROP_JITTER| tighter than prop_spacing.
	var _final:Vector2 = _position + Vector2(
		_build_rng.randf_range(-PROP_JITTER.x, PROP_JITTER.x),
		_build_rng.randf_range(-PROP_JITTER.y, PROP_JITTER.y))
	if _too_close(_build_placed_positions, _final, prop_spacing):
		return
	var _scene:PackedScene = _pick_prop_scene(_build_rng)
	if _scene == null:
		return
	var _prop:Node2D = _scene.instantiate()
	var _scale:float = _build_rng.randf_range(prop_scale_min, prop_scale_max)
	var _flip:float = 1.0 if _build_rng.randf() < 0.5 else -1.0
	_prop.position = _final
	_prop.scale = Vector2(_scale * _flip, _scale)
	decor_root.add_child(_prop)
	_build_placed_positions.append(_final)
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
		# Same reservation rule _place_props uses: a detail stamped on the player
		# spawn tile (or any other authored avoid node) used to be unavoidable.
		if not _is_clear_of_avoid(_cell):
			continue
		var _position:Vector2 = floor_layer.map_to_local(_cell)
		if _too_close(_placed, _position, floor_spacing):
			continue
		var _atlas:Vector2i = _next_detail_atlas(_cell, _pick)
		if _atlas == NO_DETAIL:
			continue
		_pick += 1
		floor_decor_layer.set_cell(_cell, floor_atlas_source, _atlas)
		floor_tiles_placed += 1
		_placed.append(_position)

## Sentinel returned by _next_detail_atlas when every authored variant would be
## a no-op in this cell.
const NO_DETAIL:Vector2i = Vector2i(-1, -1)

## Picks the next floor-detail variant that is not already the tile painted in
## this cell. Repeating the base tile is a silent no-op: room_start authored 14
## detail tiles but only 8 changed anything, because its palette contained the
## atlas coordinate the floor layer itself uses on 47 of its 100 cells.
func _next_detail_atlas(cell:Vector2i, pick:int)->Vector2i:
	var _count:int = floor_atlas_coords.size()
	for _step:int in range(_count):
		var _atlas:Vector2i = floor_atlas_coords[(pick + _step) % _count]
		if not _is_base_tile(cell, _atlas):
			return _atlas
	return NO_DETAIL

func _is_base_tile(cell:Vector2i, atlas:Vector2i)->bool:
	if floor_layer == null || floor_layer.get_cell_source_id(cell) != floor_atlas_source:
		return false
	return floor_layer.get_cell_atlas_coords(cell) == atlas
