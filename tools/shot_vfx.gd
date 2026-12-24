extends Node
## Rendered visual proof for the shared VFX kit pass (fx/ + VisualFx autoload).
##
## Loads the real room_0 arena, equips the assault rifle, fires a burst so the
## muzzle glow / bullet halo / hit sparks are on screen, lets the arena run a
## few seconds, then saves one frame as build/vfx_shot.png.
##
## Run (windowed, real renderer):
##   Godot_v4.7.2-stable_win64_console.exe --path . res://tools/shot_vfx.tscn
## Prints VFX_SHOT_SAVED ... and exits 0, or VFX_SHOT_FAIL ... and exits 1.

const ROOM_PATH := "res://addons/top_down/scenes/levels/room_0.tscn"
const ACTION_RES_PATH := "res://addons/top_down/resources/global_resources/action_resource.tres"
const PLAYER_REF_PATH := "res://addons/top_down/resources/ReferenceNodeResources/player_reference.tres"
const WEAPON_DB_PATH := "res://addons/top_down/resources/ItemCollectionResource/weapon_database.tres"
const OUT_PATH := "res://build/vfx_shot.png"


func _ready() -> void:
	AudioServer.set_bus_mute(0, true)
	get_window().size = Vector2i(960, 540)
	var action_res: ActionResource = load(ACTION_RES_PATH)
	action_res.load_resource()
	var room: Node = load(ROOM_PATH).instantiate()
	add_child(room)
	# The room spawns the player through PlayerSpawner; poll for the reference.
	var player: Node2D = null
	for _i in range(180):
		await get_tree().physics_frame
		player = (load(PLAYER_REF_PATH) as ReferenceNodeResource).node
		if player != null:
			break
	if player == null:
		print("VFX_SHOT_FAIL no player spawned")
		get_tree().quit(1)
		return
	var rn: ResourceNode = player.get_node("ResourceNode")
	var inventory: ItemCollectionResource = rn.get_resource("weapons")
	var db: ItemCollectionResource = load(WEAPON_DB_PATH)
	inventory.append(db.list[2])
	await get_tree().physics_frame
	# Fire a burst to the right: muzzle glow, bullet halos and impact sparks.
	var input_res: InputResource = rn.get_resource("input")
	input_res.set_aim_direction(Vector2.RIGHT)
	Input.action_press(action_res.action_1_action)
	for _i in range(50):
		await get_tree().physics_frame
		if _i == 12:
			# Mid-burst frame: muzzle glow + bullet halos + impact sparks.
			var fire_img: Image = get_viewport().get_texture().get_image()
			if fire_img != null:
				var fire_path := ProjectSettings.globalize_path("res://build/vfx_shot_fire.png")
				fire_img.save_png(fire_path)
				print("VFX_SHOT_SAVED res://build/vfx_shot_fire.png %dx%d" % [fire_img.get_width(), fire_img.get_height()])
	Input.action_release(action_res.action_1_action)
	# Let the arena breathe (zombies close in, effects settle) before the shot.
	for _i in range(150):
		await get_tree().physics_frame
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		print("VFX_SHOT_FAIL renderer returned no image")
		get_tree().quit(2)
		return
	var abs_path := ProjectSettings.globalize_path(OUT_PATH)
	var dir := abs_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var err := img.save_png(abs_path)
	if err != OK:
		print("VFX_SHOT_FAIL save_png=", err)
		get_tree().quit(3)
		return
	print("VFX_SHOT_SAVED %s %dx%d" % [OUT_PATH, img.get_width(), img.get_height()])
	get_tree().quit(0)