class_name DamageCalculator
extends RefCounted
## Pure simulation damage calculator implementing:
## Damage = ATK * Skill Multiplier * Attack Type Multiplier * Damage Modifiers

class DamageResult:
	var raw_damage: float = 0.0
	var final_damage: float = 0.0
	var type_multiplier: float = 1.0
	var attack_type: CombatEnums.AttackType = CombatEnums.AttackType.NONE
	var defense_type: CombatEnums.DefenseType = CombatEnums.DefenseType.LIGHT
	var effectiveness: String = ""

var matrix: DamageMatrixData

func _init(damage_matrix: DamageMatrixData) -> void:
	matrix = damage_matrix

func calculate(
	atk: float,
	skill_multiplier: float,
	attack_type: CombatEnums.AttackType,
	defense_type: CombatEnums.DefenseType,
	damage_modifiers: float = 1.0
) -> DamageResult:
	var result := DamageResult.new()
	result.attack_type = attack_type
	result.defense_type = defense_type
	result.type_multiplier = matrix.get_multiplier(attack_type, defense_type) if matrix else 1.0
	result.effectiveness = matrix.get_effectiveness_label(result.type_multiplier) if matrix else ""
	result.raw_damage = atk * skill_multiplier * result.type_multiplier
	result.final_damage = maxf(1.0, result.raw_damage * maxf(0.05, damage_modifiers))
	return result
