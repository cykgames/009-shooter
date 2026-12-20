extends Node
## Difficulty floor regression for 009-shooter (2026-12-20 tuning pass).
## User feedback: "009 也太難" — first rooms were unwinnable in practice:
##   player HP 50 vs zombie slash 10 (5 hits = dead), enemy HP 50 vs gun
##   damage 10 (5 shots per enemy), 3x10 enemies per room + 200 HP boss.
## This test pins the tuned values so a future pass cannot silently
## re-raise difficulty above the agreed floor/ceiling.
## Values are parsed from the authoritative files (text parse, deterministic).
## Run:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/test_difficulty_floor.tscn
## Prints DIFFICULTY_FLOOR_PASS / DIFFICULTY_FLOOR_FAIL, exit code 0 / 1.

const PLAYER_HEALTH := "res://addons/top_down/resources/health_resource/player_health.tres"
const SLIME := "res://addons/top_down/scenes/actors/slime.tscn"
const SLIME_SMALL := "res://addons/top_down/scenes/actors/slime_small.tscn"
const ZOMBIE := "res://addons/top_down/scenes/actors/zombie.tscn"
const CRAWLER := "res://addons/top_down/scenes/actors/zombie_crawler.tscn"
const BOSS := "res://addons/top_down/scenes/actors/boss_big_jelly.tscn"
const ROOM_0 := "res://addons/top_down/scenes/levels/room_0.tscn"
const ROOM_1 := "res://addons/top_down/scenes/levels/room_1.tscn"

## Agreed tuning targets (2026-12-20).
const PLAYER_MAX_HP_MIN := 80.0
const GRUNT_MAX_HP_MAX := 30.0
const SLIME_SMALL_MAX_HP_MAX := 20.0
const BOSS_MAX_HP_MAX := 120.0
const WAVE_COUNT_MAX := 10
const WAVES_PER_ROOM := 4

var _fails := 0


func _expect(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
		print("DIFFICULTY_FAIL: ", what)
	else:
		print("DIFFICULTY_OK: ", what)


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_expect(false, "cannot open " + path)
		return ""
	return f.get_as_text()


func _first_num(text: String, key: String) -> float:
	## First "<key> = <number>" occurrence; -1.0 when absent.
	var re := RegEx.new()
	re.compile(key + r"\s*=\s*([\d.]+)")
	var m := re.search(text)
	if m == null:
		return -1.0
	return m.get_string(1).to_float()


func _max_hp(path: String) -> float:
	return _first_num(_read(path), "max_hp")


func _ready() -> void:
	get_tree().create_timer(20.0).timeout.connect(func() -> void:
		print("DIFFICULTY_FLOOR_FAIL watchdog timeout")
		get_tree().quit(1))
	_run()


func _run() -> void:
	# Player survivability floor.
	var ph := _read(PLAYER_HEALTH)
	_expect(_first_num(ph, "max_hp") >= PLAYER_MAX_HP_MIN,
		"player max_hp >= %d (got %s)" % [int(PLAYER_MAX_HP_MIN), _first_num(ph, "max_hp")])
	_expect(_first_num(ph, "reset_max_hp") >= PLAYER_MAX_HP_MIN,
		"player reset_max_hp >= %d" % int(PLAYER_MAX_HP_MIN))

	# Grunt HP ceiling (slime / zombie / crawler share the ceiling).
	for entry in [[SLIME, "slime"], [ZOMBIE, "zombie"], [CRAWLER, "crawler"]]:
		var hp := _max_hp(entry[0])
		_expect(hp > 0.0 and hp <= GRUNT_MAX_HP_MAX,
			"%s max_hp <= %d (got %s)" % [entry[1], int(GRUNT_MAX_HP_MAX), hp])
	var small_hp := _max_hp(SLIME_SMALL)
	_expect(small_hp > 0.0 and small_hp <= SLIME_SMALL_MAX_HP_MAX,
		"slime_small max_hp <= %d (got %s)" % [int(SLIME_SMALL_MAX_HP_MAX), small_hp])

	# Boss HP ceiling.
	var boss_hp := _max_hp(BOSS)
	_expect(boss_hp > 0.0 and boss_hp <= BOSS_MAX_HP_MAX,
		"boss max_hp <= %d (got %s)" % [int(BOSS_MAX_HP_MAX), boss_hp])

	# Wave composition ceiling: 3 normal waves + 1 boss, each <= WAVE_COUNT_MAX.
	for entry in [[ROOM_0, "room_0"], [ROOM_1, "room_1"]]:
		var t := _read(entry[0])
		var counts := []
		var re := RegEx.new()
		# Line-anchored: SpawnWaveList "count" only, not prop_count/floor_tile_count.
		re.compile(r"(?m)^count = (\d+)")
		for m in re.search_all(t):
			counts.append(m.get_string(1).to_int())
		_expect(counts.size() == WAVES_PER_ROOM,
			"%s has %d waves (got %d)" % [entry[1], WAVES_PER_ROOM, counts.size()])
		var ok := true
		for c in counts:
			if c > WAVE_COUNT_MAX:
				ok = false
		_expect(ok, "%s every wave count <= %d (got %s)" % [entry[1], WAVE_COUNT_MAX, counts])

	if _fails == 0:
		print("DIFFICULTY_FLOOR_PASS")
		get_tree().quit(0)
	else:
		print("DIFFICULTY_FLOOR_FAIL: %d" % _fails)
		get_tree().quit(1)