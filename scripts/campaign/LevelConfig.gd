class_name LevelConfig
extends RefCounted
## Deterministic per-level configuration for the 100-level campaign.
##
## Everything derives from the level number (1..100) so a level is identical
## on every visit and two levels differ structurally (theme, layout seed,
## room size, obstacle density, wave composition, enemy scaling).
##
## CONTRACT (workers + LevelRoomBuilder code against this):
##   LevelConfig.build(level) -> LevelConfig
##   fields: level, theme_id, room_seed, room_width, room_height,
##           obstacle_density, wave_count, is_boss_level,
##           hp_scale, speed_scale, damage_scale, drop_chance,
##           enemy_pool (Array[String]), waves (Array[Dictionary]),
##           boss_type (String, "" when not a boss level)
##   waves[i] = {"enemies": Array[String], "count": int, "boss": bool}
##   ENEMY_INSTANCE_PATHS maps enemy type name -> InstanceResource .tres path.

const MAX_LEVEL := 100

## Enemy type name -> InstanceResource path. Existing files keep their
## original (typo'd) names; new types follow <type>_instance_resource.tres.
const ENEMY_INSTANCE_PATHS := {
	"zombie": "res://addons/top_down/resources/InstanceResources/actors/zomby_instance_resource.tres",
	"crawler": "res://addons/top_down/resources/InstanceResources/actors/zomby_crawler_instance_resource.tres",
	"slime": "res://addons/top_down/resources/InstanceResources/actors/slime_instance_resource.tres",
	"slime_small": "res://addons/top_down/resources/InstanceResources/actors/slime_small_instance_resource.tres",
	"runner": "res://addons/top_down/resources/InstanceResources/actors/runner_instance_resource.tres",
	"spitter": "res://addons/top_down/resources/InstanceResources/actors/spitter_instance_resource.tres",
	"brute": "res://addons/top_down/resources/InstanceResources/actors/brute_instance_resource.tres",
	"exploder": "res://addons/top_down/resources/InstanceResources/actors/exploder_instance_resource.tres",
	"boss_big_jelly": "res://addons/top_down/resources/InstanceResources/actors/boss_slime_instance_resource.tres",
	"boss_jelly_king": "res://addons/top_down/resources/InstanceResources/actors/jelly_king_instance_resource.tres",
	"boss_toxic_jelly": "res://addons/top_down/resources/InstanceResources/actors/toxic_jelly_instance_resource.tres",
	"boss_void_jelly": "res://addons/top_down/resources/InstanceResources/actors/void_jelly_instance_resource.tres",
}

var level: int = 1
var theme_id: int = 0
var room_seed: int = 0
var room_width: int = 24       ## tiles (isometric columns)
var room_height: int = 18      ## tiles (isometric rows)
var obstacle_density: float = 0.12
var wave_count: int = 3
var is_boss_level: bool = false
var hp_scale: float = 1.0
var speed_scale: float = 1.0
var damage_scale: float = 1.0
var drop_chance: float = 0.3
var enemy_pool: Array = []     ## Array[String]
var waves: Array = []          ## Array[Dictionary] see header
var boss_type: String = ""


static func build(p_level: int) -> LevelConfig:
	var cfg := LevelConfig.new()
	cfg.level = clampi(p_level, 1, MAX_LEVEL)
	var lv: int = cfg.level
	# Final level (100) gets its own 9th theme (obsidian/blood arena) so the
	# last boss fight never reuses an earlier theme's look.
	cfg.theme_id = 8 if lv == 100 else int((lv - 1) / 12.0) % 8
	cfg.room_seed = lv * 7919 + 13
	cfg.is_boss_level = (lv % 10 == 0)
	cfg.wave_count = clampi(3 + int((lv - 1) / 8.0), 3, 8)
	# Balance constants from docs/BALANCE_REPORT.md (W5 Monte-Carlo, 1500 trials/level).
	# Original slopes (hp 0.06 / dmg 0.03 / speed 0.008) made the campaign unwinnable
	# from L21 (0.1% clear). These hit the target bands: L1-10 >=95%, L11-50 70-90%,
	# L51-90 40-70%, L91-100 20-40% clear, WITH lives + regen + medkits.
	cfg.hp_scale = 1.0 + (lv - 1) * 0.008
	cfg.speed_scale = 1.0 + (lv - 1) * 0.004
	cfg.damage_scale = 1.0 + (lv - 1) * 0.007
	cfg.drop_chance = clampf(0.32 + lv * 0.002, 0.32, 0.45)
	# Room size varies with level: 22..31 x 16..22 tiles.
	cfg.room_width = 22 + (lv * 3) % 4 * 3
	cfg.room_height = 16 + (lv * 5) % 3 * 3
	cfg.obstacle_density = 0.10 + fmod(lv * 0.37, 0.12)
	cfg.enemy_pool = _enemy_pool(lv)
	cfg.boss_type = _boss_type(lv) if cfg.is_boss_level else ""
	cfg.waves = _build_waves(cfg)
	return cfg


## Enemy roster unlocks by level (contract for W1 enemy worker):
##   L1  zombie, slime
##   L5  + crawler
##   L11 + runner
##   L21 + spitter
##   L31 + brute
##   L41 + exploder
static func _enemy_pool(lv: int) -> Array:
	var pool: Array = ["zombie", "slime"]
	if lv >= 5:
		pool.append("crawler")
	if lv >= 11:
		pool.append("runner")
	if lv >= 21:
		pool.append("spitter")
	if lv >= 31:
		pool.append("brute")
	if lv >= 41:
		pool.append("exploder")
	return pool


## Boss schedule (every 10 levels):
##   L10-20 big_jelly, L30-40 jelly_king, L50-60 toxic_jelly,
##   L70-80 void_jelly, L90 toxic_jelly (fast), L100 void_jelly (final).
static func _boss_type(lv: int) -> String:
	if lv <= 20:
		return "boss_big_jelly"
	if lv <= 40:
		return "boss_jelly_king"
	if lv <= 60:
		return "boss_toxic_jelly"
	if lv <= 80:
		return "boss_void_jelly"
	if lv <= 90:
		return "boss_toxic_jelly"
	return "boss_void_jelly"


static func _build_waves(cfg: LevelConfig) -> Array:
	var out: Array = []
	var n: int = cfg.wave_count
	if cfg.is_boss_level:
		n -= 1  # boss wave is appended on top
	for w: int in range(n):
		out.append({
			"enemies": cfg.enemy_pool.duplicate(),
			"count": _wave_count(cfg, w),
			"boss": false,
		})
	if cfg.is_boss_level:
		out.append({
			"enemies": [cfg.boss_type],
			"count": 1,
			"boss": true,
		})
	return out


static func _wave_count(cfg: LevelConfig, w: int) -> int:
	var base: int = clampi(4 + int(cfg.level * 0.5), 4, 14)
	return clampi(base + w, 4, 16)
