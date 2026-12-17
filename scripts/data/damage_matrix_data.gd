class_name DamageMatrixData
extends Resource
## Configurable 4x4 Attack vs Defense multiplier matrix.
## Keys are AttackType -> Dictionary[DefenseType, float].

@export var slash_multipliers: Dictionary = {
	CombatEnums.DefenseType.LIGHT: 1.5,
	CombatEnums.DefenseType.MEDIUM: 1.0,
	CombatEnums.DefenseType.HEAVY: 0.5,
	CombatEnums.DefenseType.ARCANE: 1.0,
}

@export var pierce_multipliers: Dictionary = {
	CombatEnums.DefenseType.LIGHT: 0.5,
	CombatEnums.DefenseType.MEDIUM: 1.5,
	CombatEnums.DefenseType.HEAVY: 1.0,
	CombatEnums.DefenseType.ARCANE: 1.0,
}

@export var strike_multipliers: Dictionary = {
	CombatEnums.DefenseType.LIGHT: 1.0,
	CombatEnums.DefenseType.MEDIUM: 0.5,
	CombatEnums.DefenseType.HEAVY: 1.0,
	CombatEnums.DefenseType.ARCANE: 1.5,
}

@export var magic_multipliers: Dictionary = {
	CombatEnums.DefenseType.LIGHT: 1.0,
	CombatEnums.DefenseType.MEDIUM: 1.0,
	CombatEnums.DefenseType.HEAVY: 1.5,
	CombatEnums.DefenseType.ARCANE: 0.5,
}

func get_multiplier(attack_type: CombatEnums.AttackType, defense_type: CombatEnums.DefenseType) -> float:
	match attack_type:
		CombatEnums.AttackType.SLASH:
			return float(slash_multipliers.get(defense_type, 1.0))
		CombatEnums.AttackType.PIERCE:
			return float(pierce_multipliers.get(defense_type, 1.0))
		CombatEnums.AttackType.STRIKE:
			return float(strike_multipliers.get(defense_type, 1.0))
		CombatEnums.AttackType.MAGIC:
			return float(magic_multipliers.get(defense_type, 1.0))
		_:
			return 1.0

func set_multiplier(attack_type: CombatEnums.AttackType, defense_type: CombatEnums.DefenseType, value: float) -> void:
	match attack_type:
		CombatEnums.AttackType.SLASH:
			slash_multipliers[defense_type] = value
		CombatEnums.AttackType.PIERCE:
			pierce_multipliers[defense_type] = value
		CombatEnums.AttackType.STRIKE:
			strike_multipliers[defense_type] = value
		CombatEnums.AttackType.MAGIC:
			magic_multipliers[defense_type] = value

func get_effectiveness_label(multiplier: float) -> String:
	if multiplier >= 1.25:
		return "WEAK"
	elif multiplier <= 0.75:
		return "RESIST"
	return ""
