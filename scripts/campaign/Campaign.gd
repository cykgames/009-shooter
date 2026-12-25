extends Node
## Campaign autoload — persistent progression for the 100-level campaign.
##
## Registered in project.godot as autoload name "Campaign". Owns:
##   - current_level / unlocked_level (1..100)
##   - lives (start 3, max 5, +1 every 5 levels cleared, capped)
##   - per-level stars (1..3) and best score
## Save file: user://campaign_save.json (plain JSON, human-readable).
##
## CONTRACT (workers code against this API — do not change signatures):
##   signals:   state_changed, lives_changed
##   methods:   save(), load_save(), reset_progress(),
##              is_unlocked(level) -> bool,
##              get_stars(level) -> int,
##              get_best_score(level) -> int,
##              complete_level(level, score, stars_gained) -> void,
##              lose_life() -> int,          # returns remaining lives (0 = game over)
##              add_life() -> void,
##              refill_lives() -> void,
##              theme_for_level(level) -> int  # 0..7

signal state_changed
signal lives_changed

const MAX_LEVEL := 100
const START_LIVES := 3
const MAX_LIVES := 5
const SAVE_PATH := "user://campaign_save.json"
const LEVELS_PER_THEME := 12

var current_level: int = 1
var unlocked_level: int = 1
var lives: int = START_LIVES
## int level -> int stars (0..3)
var stars: Dictionary = {}
## int level -> int best score
var best_scores: Dictionary = {}


func _ready() -> void:
	load_save()


func save() -> void:
	var data := {
		"current_level": current_level,
		"unlocked_level": unlocked_level,
		"lives": lives,
		"stars": _dict_to_str_keys(stars),
		"best_scores": _dict_to_str_keys(best_scores),
		"version": 1,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Campaign: cannot write save %s (%d)" % [SAVE_PATH, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	current_level = clampi(int(d.get("current_level", 1)), 1, MAX_LEVEL)
	unlocked_level = clampi(int(d.get("unlocked_level", 1)), 1, MAX_LEVEL)
	lives = clampi(int(d.get("lives", START_LIVES)), 0, MAX_LIVES)
	stars = _dict_from_str_keys(d.get("stars", {}))
	best_scores = _dict_from_str_keys(d.get("best_scores", {}))
	state_changed.emit()
	lives_changed.emit()


func reset_progress() -> void:
	current_level = 1
	unlocked_level = 1
	lives = START_LIVES
	stars.clear()
	best_scores.clear()
	save()
	state_changed.emit()
	lives_changed.emit()


func is_unlocked(level: int) -> bool:
	return level >= 1 and level <= unlocked_level


func get_stars(level: int) -> int:
	return int(stars.get(level, 0))


func get_best_score(level: int) -> int:
	return int(best_scores.get(level, 0))


## Record a cleared level. Keeps the best stars/score per level, unlocks the
## next one, and grants +1 life every 5 levels cleared (capped at MAX_LIVES).
func complete_level(level: int, score: int, stars_gained: int) -> void:
	level = clampi(level, 1, MAX_LEVEL)
	stars_gained = clampi(stars_gained, 1, 3)
	if stars_gained > get_stars(level):
		stars[level] = stars_gained
	if score > get_best_score(level):
		best_scores[level] = score
	if level == unlocked_level and unlocked_level < MAX_LEVEL:
		unlocked_level = level + 1
	if current_level == level:
		current_level = clampi(level + 1, 1, MAX_LEVEL)
	# +1 life every 5 levels cleared (based on unlocked progress).
	if unlocked_level % 5 == 0 and lives < MAX_LIVES:
		lives += 1
		lives_changed.emit()
	save()
	state_changed.emit()


## Consume one life. Returns remaining lives; 0 means game over.
func lose_life() -> int:
	lives = maxi(lives - 1, 0)
	save()
	lives_changed.emit()
	return lives


func add_life() -> void:
	if lives < MAX_LIVES:
		lives += 1
		save()
		lives_changed.emit()


func refill_lives() -> void:
	lives = START_LIVES
	save()
	lives_changed.emit()


func theme_for_level(level: int) -> int:
	return int((level - 1) / LEVELS_PER_THEME) % 8


func _dict_to_str_keys(src: Dictionary) -> Dictionary:
	var out := {}
	for k: Variant in src.keys():
		out[str(int(k))] = src[k]
	return out


func _dict_from_str_keys(src: Variant) -> Dictionary:
	var out := {}
	if not (src is Dictionary):
		return out
	for k: Variant in (src as Dictionary).keys():
		out[int(k)] = (src as Dictionary)[k]
	return out
