extends Node
## Retry inventory regression (009-shooter "third gun" bug).
##
## Bug: weapon_inventory.tres is a SHARED resource (player.tscn's
## "weapons" ResourceNodeItem has make_unique=false), so it persists in
## memory across scene reloads. Death -> Try Again reloads room_start.tscn
## but the shared inventory still holds the previous run's weapons. On the
## second run the 3rd pickup hits max_items (5) -> ItemTransmission._weapon()
## calls failed() -> StartingWeaponSpawner._finish_pickups never reaches 0
## -> the floor exit (Stairs) never opens.
##
## Fix under test: StartingWeaponSpawner resets the shared inventory when
## room_start loads, so every run starts with an empty inventory.
##
## Run (fps-independent; works with or without --fixed-fps):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/test_retry_inventory.tscn
## Prints RETRY_TEST_PASS / RETRY_TEST_FAIL, exit code 0 / 1.

const ROOM_START := "res://addons/top_down/scenes/levels/room_start.tscn"
const INVENTORY_RES := "res://addons/top_down/resources/ItemCollectionResource/weapon_inventory.tres"
const DATABASE_RES := "res://addons/top_down/resources/ItemCollectionResource/weapon_database.tres"

var _fails := 0


func _expect(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
		print("RETRY_FAIL: ", what)
	else:
		print("RETRY_OK: ", what)


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("RETRY_TEST_FAIL watchdog timeout")
		get_tree().quit(1))
	await _frames(2)
	_run()


func _run() -> void:
	var inv: ItemCollectionResource = load(INVENTORY_RES)
	var db: ItemCollectionResource = load(DATABASE_RES)
	var unlocked: Array[ItemResource] = []
	for it: ItemResource in db.list:
		if it.unlocked:
			unlocked.append(it)
	_expect(unlocked.size() >= 3,
		"database has >=3 unlocked weapons (got %d)" % unlocked.size())

	# --- Precondition: simulate a previous run that left 3 weapons behind ---
	for i in range(3):
		inv.append(unlocked[i])
	inv.selected = 2
	_expect(inv.list.size() == 3, "precondition: stale inventory holds 3 weapons")

	# --- Try Again: reload room_start (game_over.tscn TryAgain target).
	# Same dummy-current_scene trick as test_door_transition.gd.
	var dummy := Node.new()
	dummy.name = "DummyCurrentScene"
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy
	var packed: PackedScene = load(ROOM_START)
	var err: int = get_tree().change_scene_to_packed(packed)
	_expect(err == 0, "room_start reloads (err=%d)" % err)
	# Poll for the reset instead of a fixed frame count: headless scene-load
	# timing varies with/without --fixed-fps, and the bug under test is
	# "never resets", not "slow resets". 300 frames ~ 5s at 60Hz is generous.
	for i in range(300):
		if inv.list.is_empty():
			break
		await _frames(1)

	# --- Fix assertion 1: shared inventory must be reset at run start ---
	_expect(inv.list.is_empty(),
		"inventory reset when room_start loads (stale=%d)" % inv.list.size())

	# --- Fix assertion 2: all 3 pickups must succeed via ItemTransmission ---
	var rn := ResourceNode.new()
	var item := ResourceNodeItem.new()
	item.resource_name = "weapons"
	item.resource = inv
	item.make_unique = false
	rn.list.append(item)
	add_child(rn)
	await _frames(2)
	var got: SaveableResource = rn.get_resource("weapons")
	_expect(got == inv, "ResourceNode resolves the shared weapons inventory")
	for i in range(3):
		var trans := ItemTransmission.new()
		trans.item_resource = unlocked[i]
		trans.process(rn)
		_expect(trans.state == TransmissionResource.ErrorType.SUCCESS,
			"pickup %d (%s) succeeds (state=%d)" % [
				i + 1, unlocked[i].resource_name, trans.state])

	var room := get_tree().current_scene
	if room != null:
		room.queue_free()
	rn.queue_free()
	await _frames(2)
	_finish()


func _finish() -> void:
	print("RETRY_TEST_SUMMARY fails=%d" % _fails)
	if _fails == 0:
		print("RETRY_TEST_PASS")
	else:
		print("RETRY_TEST_FAIL count=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)
