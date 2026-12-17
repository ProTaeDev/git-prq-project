class_name SupportUnit
extends Node
## Off-field Support Unit (e.g., Hitomi).
## - Not placed on the 3x3 formation grid and cannot be targeted or damaged.
## - Contributes its EX Skill Card to the shared Skill Card pool.
## - Supports Basic, Enhanced, and Sub Skill triggers.
## - Cannot keep a battle alive once all allied Combat Units are defeated.

var unit_data: UnitData
var faction: CombatEnums.Faction = CombatEnums.Faction.PLAYER
var battle_manager: Node
var _interval_timer: float = 0.0

# Skill Casting state (M03B)
var is_casting_skill: bool = false
var is_in_skill_recovery: bool = false
var cast_progress: float = 0.0
var casting_skill_name: String = ""
var casting_accent_color: Color = Color("#79BCE0")

func initialize(p_data: UnitData, p_faction: CombatEnums.Faction, p_battle_manager: Node) -> void:
	unit_data = p_data
	faction = p_faction
	battle_manager = p_battle_manager
	_interval_timer = 0.0
	end_skill_cast()

func begin_skill_cast(skill: SkillData, _prep_time: float) -> void:
	is_casting_skill = true
	is_in_skill_recovery = false
	cast_progress = 0.0
	casting_skill_name = skill.display_name if skill else "Support EX"
	casting_accent_color = skill.accent_color if skill else Color("#79BCE0")

func update_skill_cast_progress(progress: float, in_recovery: bool) -> void:
	cast_progress = clampf(progress, 0.0, 1.0)
	is_in_skill_recovery = in_recovery

func end_skill_cast() -> void:
	is_casting_skill = false
	is_in_skill_recovery = false
	cast_progress = 0.0
	casting_skill_name = ""

func is_alive() -> bool:
	return true

func get_effective_atk() -> float:
	var bonus := 0.0
	if unit_data.enhanced_skill != null:
		bonus += unit_data.enhanced_skill.passive_stat_bonus_atk_ratio
	return unit_data.atk * (1.0 + bonus)

func step_simulation(battle_delta: float, skill_engine: SkillEngine) -> void:
	if battle_delta <= 0.0 or unit_data == null or skill_engine == null:
		return
	if unit_data.basic_skill != null and unit_data.basic_skill.trigger == CombatEnums.SkillTrigger.ON_INTERVAL:
		_interval_timer += battle_delta
		var interval: float = maxf(2.0, unit_data.basic_skill.internal_cooldown)
		if _interval_timer >= interval:
			_interval_timer = 0.0
			skill_engine.notify_trigger(self, CombatEnums.SkillTrigger.ON_INTERVAL)
