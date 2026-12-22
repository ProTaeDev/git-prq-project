class_name StatusEffectManager
extends RefCounted
## Manages active Buffs and Debuffs for a single CombatUnit.
## Prototype rules:
## - Slow from same source refreshes duration without stacking magnitude.
## - Slow affects Movement Speed ONLY (never Attack Speed).
## - Supports ATK_UP and DAMAGE_REDUCTION modifiers.

class ActiveStatus:
	var data: StatusEffectData
	var source_unit: Node
	var remaining_duration: float
	var magnitude: float

	func _init(p_data: StatusEffectData, p_source: Node) -> void:
		data = p_data
		source_unit = p_source
		remaining_duration = p_data.duration
		magnitude = p_data.magnitude

var owner_unit: Node
var active_effects: Array[ActiveStatus] = []

func _init(unit: Node) -> void:
	owner_unit = unit

func apply_effect(effect_data: StatusEffectData, source: Node) -> void:
	if effect_data == null:
		return
	var matched: ActiveStatus = null
	for eff in active_effects:
		if eff.data.effect_id == effect_data.effect_id and eff.source_unit == source:
			matched = eff
			break

	if matched != null:
		match effect_data.stack_policy:
			CombatEnums.StackPolicy.REFRESH_DURATION:
				matched.remaining_duration = maxf(matched.remaining_duration, effect_data.duration)
				matched.magnitude = maxf(matched.magnitude, effect_data.magnitude)
			CombatEnums.StackPolicy.REPLACE_SAME_SOURCE:
				matched.remaining_duration = effect_data.duration
				matched.magnitude = effect_data.magnitude
			CombatEnums.StackPolicy.STACK_INDEPENDENT:
				active_effects.append(ActiveStatus.new(effect_data, source))
	else:
		active_effects.append(ActiveStatus.new(effect_data, source))

	if effect_data.effect_type == CombatEnums.StatusEffectType.SLOW or effect_data.effect_type == CombatEnums.StatusEffectType.PROVOKE:
		CombatEvents.debuff_applied.emit(source, owner_unit, effect_data)
	else:
		CombatEvents.buff_applied.emit(source, owner_unit, effect_data)

func step(battle_delta: float) -> void:
	if battle_delta <= 0.0 or active_effects.is_empty():
		return
	for i in range(active_effects.size() - 1, -1, -1):
		var eff: ActiveStatus = active_effects[i]
		if eff.data.duration <= 0.0:
			continue # Permanent passive effect
		eff.remaining_duration -= battle_delta
		if eff.remaining_duration <= 0.0:
			var removed_type := eff.data.effect_type
			active_effects.remove_at(i)
			CombatEvents.status_removed.emit(owner_unit, removed_type)

func clear_all() -> void:
	active_effects.clear()

## Returns movement speed multiplier (e.g., 0.70 when slowed by 30%).
## Multiple slow sources take the strongest slow rather than stacking to 0.
func get_move_speed_multiplier() -> float:
	var max_slow: float = 0.0
	for eff in active_effects:
		if eff.data.effect_type == CombatEnums.StatusEffectType.SLOW:
			max_slow = maxf(max_slow, eff.magnitude)
	return clampf(1.0 - max_slow, 0.15, 1.0)

func get_atk_multiplier() -> float:
	var bonus: float = 0.0
	for eff in active_effects:
		if eff.data.effect_type == CombatEnums.StatusEffectType.ATK_UP:
			bonus += eff.magnitude
	return maxf(0.1, 1.0 + bonus)

func get_incoming_damage_multiplier() -> float:
	var reduction: float = 0.0
	for eff in active_effects:
		if eff.data.effect_type == CombatEnums.StatusEffectType.DAMAGE_REDUCTION:
			reduction += eff.magnitude
	return clampf(1.0 - reduction, 0.1, 1.0)

func has_effect(effect_type: CombatEnums.StatusEffectType) -> bool:
	for eff in active_effects:
		if eff.data.effect_type == effect_type:
			return true
	return false

## Returns the alive Provoker (Node2D) if this unit is currently Provoked (T03-05 MK09), else null.
func get_active_provoker() -> Node2D:
	for i in range(active_effects.size() - 1, -1, -1):
		var eff: ActiveStatus = active_effects[i]
		if eff.data.effect_type == CombatEnums.StatusEffectType.PROVOKE:
			if eff.source_unit != null and is_instance_valid(eff.source_unit) and eff.source_unit is Node2D and eff.source_unit.is_alive():
				return eff.source_unit as Node2D
	return null
