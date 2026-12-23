class_name CombatStatsTracker
extends RefCounted
## Shared Combat Telemetry & Result Tracker (T03-03 EXP Farm & T03-04 Money Farm).
## Records combat metrics across all Stage Types without altering combat math.

var active: bool = false
var total_enemies_defeated: int = 0
var total_player_damage: float = 0.0
var normal_attack_damage: float = 0.0
var ex_skill_damage: float = 0.0
var highest_single_damage: float = 0.0
var highest_single_source: String = ""
var damage_by_character: Dictionary = {} ## unit_id -> { "name": String, "total": float, "normal": float, "ex": float }
var skill_timeline: Array[Dictionary] = [] ## [{ "time": float, "unit_name": String, "skill_name": String }]

var _battle_timer: BattleTimer = null
var _connected: bool = false

func attach(p_battle_timer: BattleTimer) -> void:
	_battle_timer = p_battle_timer
	if not _connected:
		CombatEvents.damage_applied.connect(_on_damage_applied)
		CombatEvents.unit_defeated.connect(_on_unit_defeated)
		CombatEvents.skill_cast_started.connect(_on_skill_cast_started)
		_connected = true

func reset(p_active: bool = true) -> void:
	active = p_active
	total_enemies_defeated = 0
	total_player_damage = 0.0
	normal_attack_damage = 0.0
	ex_skill_damage = 0.0
	highest_single_damage = 0.0
	highest_single_source = ""
	damage_by_character.clear()
	skill_timeline.clear()

func stop_recording() -> void:
	active = false

func _on_damage_applied(source: Node, target: Node, final_damage: float, shield_absorbed: float, _type_mult: float, _atk_type: CombatEnums.AttackType, is_skill: bool) -> void:
	if not active or source == null or target == null:
		return
	if not ("faction" in source) or source.faction != CombatEnums.Faction.PLAYER:
		return
	if not ("faction" in target) or target.faction != CombatEnums.Faction.ENEMY:
		return
	var dealt: float = maxf(0.0, final_damage + shield_absorbed)
	if dealt <= 0.0:
		return

	total_player_damage += dealt
	if is_skill:
		ex_skill_damage += dealt
	else:
		normal_attack_damage += dealt

	var uid: String = "unknown"
	var uname: String = "Player"
	if "unit_data" in source and source.unit_data != null:
		uid = str(source.unit_data.unit_id)
		uname = str(source.unit_data.display_name)
	if dealt > highest_single_damage:
		highest_single_damage = dealt
		highest_single_source = uname

	if not damage_by_character.has(uid):
		damage_by_character[uid] = { "name": uname, "total": 0.0, "normal": 0.0, "ex": 0.0 }
	var rec: Dictionary = damage_by_character[uid]
	rec["total"] = float(rec["total"]) + dealt
	if is_skill:
		rec["ex"] = float(rec["ex"]) + dealt
	else:
		rec["normal"] = float(rec["normal"]) + dealt

func _on_unit_defeated(unit: Node, _killer: Node) -> void:
	if not active or unit == null:
		return
	if "faction" in unit and unit.faction == CombatEnums.Faction.ENEMY:
		total_enemies_defeated += 1

func _on_skill_cast_started(caster: Node, skill: SkillData, _prep_time: float) -> void:
	if not active or caster == null or skill == null:
		return
	if not ("faction" in caster) or caster.faction != CombatEnums.Faction.PLAYER:
		return
	var uname: String = str(caster.unit_data.display_name) if ("unit_data" in caster and caster.unit_data != null) else "Player"
	var t: float = _battle_timer.elapsed if _battle_timer != null else 0.0
	skill_timeline.append({
		"time": t,
		"unit_name": uname,
		"skill_name": skill.display_name,
	})

func get_average_dps(elapsed_sec: float) -> float:
	if elapsed_sec <= 0.05:
		return total_player_damage
	return total_player_damage / elapsed_sec

func get_sorted_character_breakdown() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for uid in damage_by_character.keys():
		var r: Dictionary = (damage_by_character[uid] as Dictionary).duplicate()
		r["unit_id"] = uid
		rows.append(r)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["total"]) > float(b["total"]))
	return rows

static func compute_exp_reward_preview(stage_cfg: Dictionary, victory: bool, enemies_defeated: int) -> Dictionary:
	var rp: Dictionary = stage_cfg.get("reward_preview", {})
	var base_exp: int = int(rp.get("base_exp", 1000))
	var per_enemy: int = int(rp.get("exp_per_enemy", 50))
	var clear_bonus: int = base_exp if victory else int(base_exp * 0.25)
	var total_exp: int = clear_bonus + enemies_defeated * per_enemy
	return {
		"base_exp": base_exp,
		"exp_per_enemy": per_enemy,
		"clear_bonus": clear_bonus,
		"enemy_bonus": enemies_defeated * per_enemy,
		"total_exp": total_exp,
	}

static func compute_money_reward_preview(stage_cfg: Dictionary, total_damage: float) -> Dictionary:
	var rp: Dictionary = stage_cfg.get("reward_preview", {})
	var base_money: int = int(rp.get("base_money", 500))
	var per_1k: int = int(rp.get("money_per_1000_dmg", 250))
	var tiers: Array = rp.get("tiers", [
		{ "name": "Bronze", "min_damage": 0.0, "bonus_money": 200 },
		{ "name": "Silver", "min_damage": 4000.0, "bonus_money": 800 },
		{ "name": "Gold", "min_damage": 9000.0, "bonus_money": 2000 },
		{ "name": "Platinum", "min_damage": 16000.0, "bonus_money": 4500 },
	])
	var tier_name: String = "Bronze"
	var tier_bonus: int = 0
	var stars: int = 0
	var next_star_dmg: float = -1.0
	for ti in range(tiers.size()):
		var tv = tiers[ti]
		if tv is Dictionary:
			var td: Dictionary = tv
			var req: float = float(td.get("min_damage", 0.0))
			if total_damage >= req:
				tier_name = str(td.get("name", "Bronze"))
				tier_bonus = int(td.get("bonus_money", 0))
				stars = clampi(ti, 0, 3) # Bronze=0★, Silver=1★, Gold=2★, Platinum=3★
			elif next_star_dmg < 0.0:
				next_star_dmg = req
	var dmg_bonus: int = int(floor(maxf(0.0, total_damage) / 1000.0)) * per_1k
	return {
		"tier_name": tier_name,
		"stars": stars,
		"star_text": format_stars(stars),
		"next_star_damage": next_star_dmg,
		"base_money": base_money,
		"damage_bonus": dmg_bonus,
		"tier_bonus": tier_bonus,
		"total_money": base_money + dmg_bonus + tier_bonus,
	}

static func format_stars(stars: int) -> String:
	var s := clampi(stars, 0, 3)
	return "★".repeat(s) + "☆".repeat(3 - s)

static func compute_stage_stars(victory: bool, alive_players: int, total_players: int) -> int:
	if not victory:
		return 0
	if total_players <= 0:
		return 3
	if alive_players >= total_players:
		return 3
	if alive_players >= maxi(1, total_players - 1):
		return 2
	return 1
