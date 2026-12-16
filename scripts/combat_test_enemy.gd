extends CharacterBody2D
class_name CombatTestEnemy
## Placeholder enemy for combat testing. Hostile AI strikes on its own cadence once provoked.
## Drawn by a child WorldFigure (procedural lantern ink: bandit / lurker / warden).

const _EnemyStatBuilder := preload("res://systems/enemy_stat_builder.gd")

@export var max_health: float = 42.0
@export var max_stamina: float = 42.0
@export var max_mana: float = 10.0
@export_range(1, 100, 1) var level: int = 1
@export var loot_tier: int = 1
@export var attributes: Dictionary = {
	"strength": 10,
	"heartiness": 10,
	"ability": 10,
	"reflexes": 10,
	"mind": 10,
	"wisdom": 10,
}
@export var skill_levels: Dictionary = {}
@export var attack_rating: float = 7.0
@export var defense_rating: float = 3.5
@export var skill_modifiers: Dictionary = {}
## Secret weapon profile for damage rolls (not shown to player unless you document it on the scene).
@export var hidden_damage_min: int = 1
@export var hidden_damage_max: int = 3
@export var hidden_damage_type: int = 0
## Seconds between enemy melee attempts (when in range and hostile).
@export var attack_interval_sec: float = 1.35
## Must match player melee reach for fair exchanges.
@export var melee_range_px: float = 56.0
@export var xp_reward: int = 18

var current_health: float = 0.0
var current_stamina: float = 0.0
var current_mana: float = 0.0
var _sheet: Resource = null
var _stats_generated: bool = false
## character_id -> true when this enemy will fight that character (typically after being hit by them).
var _hostile_to: Dictionary = {}
## character_id -> true only after that character has landed a damaging hit on this enemy (retaliation gate).
var _landed_hit_from: Dictionary = {}
## character_id -> true after this enemy has dealt melee damage to that character (keeps aggro for assist / AI).
var _aggressed_against: Dictionary = {}
var _attack_cd: float = 0.0
var _is_dead: bool = false
## Visual role for WorldFigure kinds. Empty uses bandit silhouette.
var _role: String = ""

@onready var _figure: WorldFigure = $Figure


func _ready() -> void:
	add_to_group(&"combat_enemies")
	generate_stats_at_spawn()
	current_health = max_health
	current_stamina = max_stamina
	current_mana = max_mana
	loot_tier = clampi(int(ceil(float(maxi(1, level)) / 5.0)), 1, 20)
	_apply_role_figure()
	_refresh_figure()


func generate_stats_at_spawn() -> void:
	if _stats_generated:
		return
	var built: Dictionary = _EnemyStatBuilder.build()
	_apply_generated_sheet(built["data"] as Resource, built["derived"] as Dictionary)
	_stats_generated = true


func _apply_generated_sheet(data: Resource, derived: Dictionary) -> void:
	_sheet = data
	level = clampi(int(data.level), 1, 100)
	attributes = (data.attributes as Dictionary).duplicate(true)
	skill_levels = (data.skill_levels as Dictionary).duplicate(true)
	max_health = maxf(1.0, float(derived.get("max_health", 1.0)))
	max_stamina = maxf(1.0, float(derived.get("max_stamina", 1.0)))
	max_mana = maxf(0.0, float(derived.get("max_mana", 0.0)))
	attack_rating = float(derived.get("attack_rating", 1.0))
	defense_rating = float(derived.get("defense_rating", 1.0))
	skill_modifiers = (derived.get("skill_modifiers", {}) as Dictionary).duplicate(true)
	attack_interval_sec = float(derived.get("melee_attack_interval_sec", attack_interval_sec))
	xp_reward = maxi(1, 5 + level * 6)


func get_combat_stats() -> Dictionary:
	return {
		"attack_rating": attack_rating,
		"defense_rating": defense_rating,
		"weapon_damage_min": hidden_damage_min,
		"weapon_damage_max": hidden_damage_max,
		"damage_type": hidden_damage_type,
		"level": level,
		"attributes": attributes,
		"skill_levels": skill_levels,
		"skill_modifiers": skill_modifiers,
		"vitals":
		{
			"health": current_health,
			"max_health": max_health,
			"stamina": current_stamina,
			"max_stamina": max_stamina,
			"mana": current_mana,
			"max_mana": max_mana,
		},
	}


func is_alive() -> bool:
	return not _is_dead and current_health > 0.0


func set_hostile_toward(character_id: StringName, hostile: bool = true) -> void:
	if character_id == &"" or not is_alive():
		return
	_hostile_to[character_id] = hostile
	if not hostile:
		_hostile_to.erase(character_id)


func is_hostile_toward(character_id: StringName) -> bool:
	return bool(_hostile_to.get(character_id, false))


func has_landed_hit_from(character_id: StringName) -> bool:
	return bool(_landed_hit_from.get(character_id, false))


func register_aggro_against(character_id: StringName) -> void:
	if character_id == &"" or not is_alive():
		return
	_aggressed_against[character_id] = true
	set_hostile_toward(character_id, true)


func is_engaged_with(character_id: StringName) -> bool:
	if character_id == &"":
		return false
	if bool(_aggressed_against.get(character_id, false)):
		return true
	if is_hostile_toward(character_id):
		return true
	if has_landed_hit_from(character_id):
		return true
	return false


## Hook for future reputation / faction rules.
func can_attack_target(_character_id: StringName) -> bool:
	return true


func take_damage(amount: float, attacker_id: StringName = &"") -> bool:
	if not is_alive():
		return false
	if amount <= 0.0:
		return true
	current_health = maxf(0.0, current_health - amount)
	_flash_figure()
	if current_health <= 0.0:
		_mark_dead()
		queue_free()
		return false
	if attacker_id != &"":
		_landed_hit_from[attacker_id] = true
		set_hostile_toward(attacker_id, true)
	return true


func _mark_dead() -> void:
	_is_dead = true
	current_health = 0.0
	_hostile_to.clear()
	_landed_hit_from.clear()
	_aggressed_against.clear()
	_attack_cd = 0.0


func tick_hostile_combat(delta: float, shell: Node) -> void:
	if not is_alive():
		return
	if shell == null:
		return
	## Drop hostility toward characters who never landed a damaging hit (no retaliation without provocation).
	var drop: Array = []
	for cid_key in _hostile_to.keys():
		var cid0: StringName = cid_key as StringName
		if not bool(_hostile_to[cid_key]):
			continue
		if not has_landed_hit_from(cid0) and not bool(_aggressed_against.get(cid0, false)):
			drop.append(cid0)
	for cid_drop_v in drop:
		var cid_drop: StringName = cid_drop_v as StringName
		set_hostile_toward(cid_drop, false)
	if _hostile_to.is_empty():
		return
	_attack_cd = maxf(0.0, _attack_cd - delta)
	if _attack_cd > 0.0:
		return
	for cid_key in _hostile_to.keys():
		if not bool(_hostile_to[cid_key]):
			continue
		var cid: StringName = cid_key as StringName
		if not has_landed_hit_from(cid):
			continue
		if not can_attack_target(cid):
			continue
		if not shell.has_method("try_enemy_melee_character"):
			return
		if not bool(shell.call("try_enemy_melee_character", self, cid)):
			continue
		_attack_cd = attack_interval_sec
		return


## Restyles the figure for bandit, lurker, or warden. Other roles leave the current look alone.
func apply_role(role: String) -> void:
	var next := role.strip_edges().to_lower()
	if next != "bandit" and next != "lurker" and next != "warden":
		return
	_role = next
	_apply_role_figure()
	_refresh_figure()


## Quest / kill-hook helper. Returns bandit, lurker, warden, or "".
func get_enemy_role() -> String:
	return _role


func _apply_role_figure() -> void:
	if _figure == null:
		return
	var kind := _role
	if kind == "":
		kind = "bandit"
	_figure.set_kind(kind)


func _health_modulate() -> Color:
	var t: float = clampf(current_health / maxf(1.0, max_health), 0.0, 1.0)
	var shade := 0.45 + 0.55 * t
	return Color(shade, shade, shade, 1.0)


func _flash_figure() -> void:
	if _figure == null:
		return
	var tw := create_tween()
	_figure.modulate = Color(1.5, 1.5, 1.5, 1.0)
	tw.tween_property(_figure, "modulate", _health_modulate(), 0.12)


func _refresh_figure() -> void:
	if _figure == null:
		return
	_figure.modulate = _health_modulate()
