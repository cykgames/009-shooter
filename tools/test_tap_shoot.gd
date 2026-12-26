extends Node
## Tap-to-shoot regression for 009-shooter.
## Injects REAL InputEventScreenTouch taps (Input.parse_input_event) at an
## enemy position and verifies the full pipeline:
##   tap -> TouchControls._press (world tap) -> TouchState.tap_request
##   -> PlayerInput._tap_shoot (physics query on enemy layer) -> aim + burst.
## Also verifies: burst expires, empty-area tap aims at the tap point, and
## stick-zone taps do NOT trigger tap-to-shoot.
## Run:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tools/test_tap_shoot.tscn
## Prints TAP_SHOOT_PASS / TAP_SHOOT_FAIL, exit code 0 / 1.

const ROOM_PATH := "res://addons/top_down/scenes/levels/room_0.tscn"
const ACTION_RES_PATH := "res://addons/top_down/resources/global_resources/action_resource.tres"
const PLAYER_REF_PATH := "res://addons/top_down/resources/ReferenceNodeResources/player_reference.tres"

## Enemy collision layer (bit 3), must match PlayerInput.ENEMY_LAYER.
const ENEMY_LAYER := 4
## World offset of the dummy enemy from the player (camera zoom 2 -> design
## offset (120,-120), lands on-screen above the stick zones on 585x270).
const ENEMY_OFFSET := Vector2(60, -60)

var _fails := 0


func _expect(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
		print("TAP_FAIL: ", what)
	else:
		print("TAP_OK: ", what)


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _touch(index: int, window_pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = window_pos
	ev.pressed = pressed
	Input.parse_input_event(ev)


## Window-space position of a design-space point on the TouchControls canvas.
func _design_window_pos(tc: TouchControls, design: Vector2) -> Vector2:
	return get_viewport().get_screen_transform() * (tc.get_global_transform_with_canvas() * design)


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("TAP_SHOOT_FAIL watchdog timeout")
		get_tree().quit(1))
	_run()


func _run() -> void:
	var action_res: ActionResource = load(ACTION_RES_PATH)
	action_res.load_resource()

	# Wide-aspect phone (same as test_touch_events): design 585x270.
	get_window().size = Vector2i(1170, 540)
	await _frames(5)

	var room: Node = load(ROOM_PATH).instantiate()
	add_child(room)
	await _frames(15)

	var player_ref: ReferenceNodeResource = load(PLAYER_REF_PATH)
	var player: Node2D = player_ref.node
	_expect(player != null, "player spawned")
	if player == null:
		_finish()
		return
	var input_res: InputResource = player.get_node("ResourceNode").get_resource("input")

	var tc: TouchControls = room.get_node("UI/TouchControls")
	_expect(tc != null, "TouchControls present")

	# Latch touch_active with a real neutral touch (top-center).
	var neutral := _design_window_pos(tc, Vector2(292, 8))
	_touch(0, neutral, true)
	await _frames(3)
	_touch(0, neutral, false)
	await _frames(3)
	_expect(TouchState.touch_active, "touch_active latched")
	# Let the camera settle on the player before computing screen positions.
	await _frames(60)

	var cam: Camera2D = player.get_viewport().get_camera_2d()
	_expect(cam != null, "camera present")
	if cam == null:
		_finish()
		return

	# --- Dummy enemy body on the enemy layer, up-right of the player ---
	var enemy := Node2D.new()
	enemy.position = player.global_position + ENEMY_OFFSET
	var ebody := StaticBody2D.new()
	ebody.collision_layer = ENEMY_LAYER
	ebody.collision_mask = 0
	var eshape := CollisionShape2D.new()
	var ecircle := CircleShape2D.new()
	ecircle.radius = 16.0
	eshape.shape = ecircle
	ebody.add_child(eshape)
	enemy.add_child(ebody)
	room.add_child(enemy)
	await _frames(5)

	# --- Tap ON the enemy: aim must point at it, burst must fire ---
	var enemy_design := cam.get_canvas_transform().affine_inverse()
	var enemy_canvas: Vector2 = cam.get_canvas_transform() * enemy.global_position
	var enemy_window := get_viewport().get_screen_transform() * enemy_canvas
	print("TAP_INFO enemy window=%s design=%s" % [str(enemy_window), str(enemy_design * enemy_canvas)])
	_touch(0, enemy_window, true)
	await _frames(3)
	_touch(0, enemy_window, false)
	await _frames(2)

	var expected_dir := (enemy.global_position - player.global_position).normalized()
	var dot := input_res.aim_direction.dot(expected_dir)
	_expect(dot > 0.98, "tap on enemy aims at it (dot=%.3f)" % dot)
	_expect(input_res.action_1, "tap on enemy fires (burst active)")

	# Burst must expire (TAP_BURST=0.4s = 24 frames at 60fps).
	await _frames(30)
	_expect(not input_res.action_1, "tap burst expires after ~0.4s")

	# --- Tap EMPTY area (top-left): aim points at the tap point ---
	var empty_design := Vector2(60, 40)
	var empty_window := _design_window_pos(tc, empty_design)
	var empty_world: Vector2 = cam.get_canvas_transform().affine_inverse() * (tc.get_global_transform_with_canvas() * empty_design)
	var aim_before := input_res.aim_direction
	_touch(0, empty_window, true)
	await _frames(3)
	_touch(0, empty_window, false)
	await _frames(2)
	var expected_empty := (empty_world - player.global_position).normalized()
	var dot_empty := input_res.aim_direction.dot(expected_empty)
	_expect(dot_empty > 0.98, "tap empty area aims at tap point (dot=%.3f)" % dot_empty)
	_expect(input_res.action_1, "tap empty area fires")
	await _frames(30)

	# --- Stick-zone tap must NOT trigger tap-to-shoot ---
	var aim_snapshot := input_res.aim_direction
	var ms: Joystick = tc.move_stick
	var stick_window := _design_window_pos(tc, ms.position + ms.home_center)
	_touch(0, stick_window, true)
	await _frames(3)
	_touch(0, stick_window, false)
	await _frames(2)
	_expect(input_res.aim_direction.dot(aim_snapshot) > 0.999, "stick-zone tap does not re-aim")
	_expect(not input_res.action_1, "stick-zone tap does not fire")

	# --- Enemy tap INSIDE a stick zone must still aim at the enemy ---
	# Portrait viewports (aspect expand -> 480x~1025) put the whole lower half
	# under the stick zones; a tap on an enemy there used to grab the stick and
	# aim along disc-centre -> finger instead of player -> target.
	enemy.position = player.global_position + Vector2(60, 40)
	await _frames(10)
	var enemy2_canvas: Vector2 = cam.get_canvas_transform() * enemy.global_position
	var enemy2_window := get_viewport().get_screen_transform() * enemy2_canvas
	var aim_zone := Rect2(tc.aim_stick.position, tc.aim_stick.size)
	print("TAP_INFO enemy2 canvas=%s aim_zone=%s" % [str(enemy2_canvas), str(aim_zone)])
	_expect(aim_zone.has_point(enemy2_canvas), "enemy sits inside aim stick zone")
	_touch(0, enemy2_window, true)
	await _frames(3)
	var grabbed_during := tc.aim_stick.touch_index()
	_touch(0, enemy2_window, false)
	await _frames(2)
	var expected2 := (enemy.global_position - player.global_position).normalized()
	var dot2 := input_res.aim_direction.dot(expected2)
	_expect(dot2 > 0.98, "enemy tap inside stick zone aims at enemy (dot=%.3f)" % dot2)
	_expect(input_res.action_1, "enemy tap inside stick zone fires")
	_expect(grabbed_during == -1, "enemy tap inside stick zone does not grab aim stick")
	await _frames(30)

	_finish()


func _finish() -> void:
	print("TAP_SHOOT_SUMMARY fails=%d" % _fails)
	if _fails == 0:
		print("TAP_SHOOT_PASS")
	else:
		print("TAP_SHOOT_FAIL count=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)