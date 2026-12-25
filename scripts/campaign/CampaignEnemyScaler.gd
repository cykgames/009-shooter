## CampaignEnemyScaler — applies per-level hp/speed scaling to spawned enemies.
##
## Polls `ActiveEnemy.active_instances` (the static list EnemySpawner fills as
## waves spawn) and scales each new enemy ONCE, keyed by instance id. Enemies are
## instanced from per-type scenes whose health/stats are inline sub-resources, so
## each instance owns its own copies — scaling one never leaks to another or to
## the shared scene.
##
## Damage scaling is intentionally NOT done here: the damage value lives in
## per-type attack scripts (no single field), so hooking it would mean editing
## every enemy AI. hp + speed + enemy count + type variety carry the difficulty
## curve; damage_scale stays a LevelConfig knob for a future pass.
class_name CampaignEnemyScaler
extends Node

var config: LevelConfig
var _scaled: Dictionary = {}   # instance_id -> true

func setup(p_config: LevelConfig) -> void:
	config = p_config
	_scaled.clear()

func _process(_delta: float) -> void:
	if config == null:
		return
	for inst in ActiveEnemy.active_instances:
		if inst == null or not is_instance_valid(inst):
			continue
		var iid: int = inst.get_instance_id()
		if _scaled.has(iid):
			continue
		_scaled[iid] = true
		_scale_enemy(inst)

func _scale_enemy(inst: Node2D) -> void:
	var rn: Node = inst.get_node_or_null("ResourceNode")
	if rn == null:
		return
	var health: HealthResource = rn.get_resource("health")
	if health != null:
		var new_max: float = health.max_hp * config.hp_scale
		health.reset_max_hp = new_max
		health.set_max_hp(new_max)
		health.hp = minf(health.hp * config.hp_scale, new_max)
		health.hp_changed.emit()
	var stats: ActorStatsResource = rn.get_resource("stats")
	if stats != null:
		stats.max_speed *= config.speed_scale
		stats.acceleration *= config.speed_scale