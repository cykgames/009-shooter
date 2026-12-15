extends Node
## Rendered-pixel probe for the low-health vignette.
##
## Companion to tools/w6_polish_test.gd. That test runs --headless, i.e. with the
## dummy renderer, where get_viewport().get_texture().get_image() yields nothing -
## which is exactly how the W6 review was able to show a vignette whose effective
## alpha was 0 (scene self_modulate multiplied the script-driven modulate.a back
## to zero) while the test still passed on the property value.
##
## This scene is launched as a child process with a real renderer. It drives the
## real HealthResource and lets LowHealthVignette.gd decide the alpha (it never
## touches modulate / self_modulate itself, so a regression in either keeps
## failing here), grabs one frame and saves it as a PNG the test can sample.
##
## Run standalone:
##   Godot_v4.7.2-stable_win64_console.exe --path . --fixed-fps 60 \
##       --rendering-driver opengl3 res://tools/w6_vignette_probe.tscn
## writes user://w6_vignette_probe.png, prints W6_PROBE ..., exit code 0.

const OUT_PATH := "user://w6_vignette_probe.png"
const EFFECT_PATH := "res://addons/top_down/scenes/screen_effects/screen_effects.tscn"
const HEALTH_PATH := "res://addons/top_down/resources/health_resource/player_health.tres"
## Flat mid-grey: the probe measures what the vignette does to a known surface.
const BG := Color(0.5, 0.5, 0.5, 1.0)


func _ready() -> void:
	RenderingServer.set_default_clear_color(BG)
	var health: HealthResource = load(HEALTH_PATH)
	health.hp = health.max_hp
	var fx: CanvasLayer = (load(EFFECT_PATH) as PackedScene).instantiate()
	add_child(fx)
	var vig: CanvasItem = fx.get_node_or_null("Vignette")
	if vig == null:
		print("W6_PROBE_FAIL no Vignette node")
		get_tree().quit(2)
		return
	# 15% of max HP -> the vignette runs at (near) its authored ceiling.
	health.add_hp(-(health.max_hp * 0.85))
	for i in range(45):
		await get_tree().physics_frame
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		print("W6_PROBE_FAIL renderer returned no image")
		get_tree().quit(3)
		return
	var err := img.save_png(OUT_PATH)
	if err != OK:
		print("W6_PROBE_FAIL save_png=", err)
		get_tree().quit(4)
		return
	print("W6_PROBE size=%dx%d modulate_a=%.3f self_modulate_a=%.3f" % [
		img.get_width(), img.get_height(), vig.modulate.a, vig.self_modulate.a])
	get_tree().quit(0)
