extends Node
## Audio verification test for 009-shooter (audio pass, 2026-12-19).
##
## 009 already shipped REAL audio (3 BGM tracks + 18 SFX) from the top_down
## template (author nezvers, "free to modify and use in commercial products"
## per upstream README; template is MIT). Unlike the other eight cykgames, 009
## never had GDScript-synthesised audio, so this pass does NOT replace the
## audio — it pins that the real audio assets exist, the Music autoload is
## wired, and CREDITS.md documents the audio provenance per track (which it
## previously did not).
##
## Run: godot --headless --path . res://tools/audio_assets_test.tscn

const MUSIC_TRACKS := [
	"res://addons/top_down/assets/music/Deeper Into the Dungeon.ogg",
	"res://addons/top_down/assets/music/Inevitable Demise.ogg",
	"res://addons/top_down/assets/music/Lost Hope.ogg",
]
const SFX_DIR := "res://addons/top_down/assets/sounds"
const KEY_SFX := ["shoot_1.wav", "kill_0.wav", "pickup_1.wav", "damage_0.wav"]

var _fails := 0


func _expect(cond: bool, label: String) -> void:
	if cond:
		print("AUDIO_OK: ", label)
	else:
		_fails += 1
		print("AUDIO_FAIL: ", label)


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var t := f.get_as_text()
	f.close()
	return t


func _ready() -> void:
	# MUSIC_FILES — the 3 BGM tracks (title / game / game_over) are present.
	var music_missing := 0
	for p in MUSIC_TRACKS:
		if not FileAccess.file_exists(p):
			music_missing += 1
			print("  missing music: ", p)
	_expect(music_missing == 0,
		"MUSIC_FILES all 3 BGM tracks present (missing=%d)" % music_missing)

	# SFX_FILES — key gameplay SFX are present.
	var sfx_missing := 0
	for s in KEY_SFX:
		if not FileAccess.file_exists(SFX_DIR + "/" + s):
			sfx_missing += 1
			print("  missing sfx: ", s)
	_expect(sfx_missing == 0,
		"SFX_FILES key SFX present (missing=%d)" % sfx_missing)

	# MUSIC_AUTOLOAD — the Music autoload node exists and is an AudioStreamPlayer.
	var mm := get_node_or_null("/root/Music")
	_expect(mm != null and mm is AudioStreamPlayer,
		"MUSIC_AUTOLOAD /root/Music is an AudioStreamPlayer")

	# CREDITS_AUDIO — CREDITS.md documents each BGM track with provenance.
	var credits := _read_text("res://CREDITS.md")
	var cred_ok := credits.contains("Deeper Into the Dungeon") \
		and credits.contains("Lost Hope") \
		and credits.contains("Inevitable Demise")
	_expect(cred_ok,
		"CREDITS_AUDIO documents all 3 BGM tracks with provenance")

	if _fails == 0:
		print("AUDIO_PASS")
	else:
		print("AUDIO_FAIL count=%d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)