class_name TargetingSystem
extends RefCounted
## Handles Automatic AI Targeting, Protective Threat Detection, and Manual EX Skill Validation.

static func horizontal_distance(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return sqrt(dx * dx + dz * dz)

static func get_opponents(unit: Node, all_units: Array) -> Array:
	var result: Array = []
	for u in all_units:
		if u == null or not u.is_alive():
			continue
		if u.faction != unit.faction:
			result.append(u)
	return result

static func get_allies(unit: Node, all_units: Array, include_self: bool = true) -> Array:
	var result: Array = []
	for u in all_units:
		if u == null or not u.is_alive():
			continue
		if u.faction == unit.faction:
			if include_self or u != unit:
				result.append(u)
	return result

## Automatic AI targeting based on unit's BehaviorProfile and optional Focus Target.
static func find_auto_target(unit: Node3D, all_units: Array, focus_target: Node3D, config: BattleConfig) -> Node3D:
	var opponents := get_opponents(unit, all_units)
	if opponents.is_empty():
		return null

	var profile: BehaviorProfileData = unit.unit_data.behavior_profile
	# Focus Target (Player side only, if enabled and unit is not currently forced to protect)
	if (
		config.enable_focus_target
		and unit.faction == CombatEnums.Faction.PLAYER
		and focus_target != null
		and is_instance_valid(focus_target)
		and focus_target.is_alive()
		and focus_target.faction != unit.faction
	):
		return focus_target

	var policy := profile.targeting_policy if profile else CombatEnums.TargetingPolicy.NEAREST_ENEMY

	match policy:
		CombatEnums.TargetingPolicy.BACKLINE_PRIORITY:
			# Prioritize farthest enemy along opponent's backline axis (+X for enemies, -X for players)
			var best: Node3D = null
			var best_score: float = -INF
			for opp in opponents:
				var depth: float = opp.global_position.x if opp.faction == CombatEnums.Faction.ENEMY else -opp.global_position.x
				# Slight preference for squishier ranged/low-HP targets
				var score := depth * 2.0 - horizontal_distance(unit.global_position, opp.global_position) * 0.25
				if score > best_score:
					best_score = score
					best = opp
			return best
		_:
			# NEAREST_ENEMY default
			var nearest: Node3D = null
			var min_dist: float = INF
			for opp in opponents:
				var d := horizontal_distance(unit.global_position, opp.global_position)
				if d < min_dist:
					min_dist = d
					nearest = opp
			return nearest

## Protective Tank logic (Intercept detection):
## Finds an ally currently being targeted or threatened by a nearby enemy.
## Returns { "ally": Node, "threat": Node } or empty Dictionary.
static func find_threatened_ally(protector: Node, all_units: Array, config: BattleConfig) -> Dictionary:
	var profile: BehaviorProfileData = protector.unit_data.behavior_profile
	if profile == null or not profile.is_protector:
		return {}

	var unit_size: float = config.battle_unit_size
	var threat_dist_world: float = profile.protect_threat_distance * unit_size
	var scan_radius_world: float = profile.protect_scan_radius * unit_size

	var allies := get_allies(protector, all_units, false)
	var opponents := get_opponents(protector, all_units)
	if allies.is_empty() or opponents.is_empty():
		return {}

	var best_ally: Node = null
	var best_threat: Node = null
	var best_urgency: float = -INF

	for ally in allies:
		if horizontal_distance(protector.global_position, ally.global_position) > scan_radius_world:
			continue
		for opp in opponents:
			var d_opp_ally := horizontal_distance(opp.global_position, ally.global_position)
			var is_targeting_ally: bool = (opp.get_current_target() == ally)
			if is_targeting_ally or d_opp_ally <= threat_dist_world:
				# Higher urgency for closer threats and lower-HP allies
				var hp_ratio: float = ally.current_hp / maxf(1.0, ally.max_hp)
				var urgency: float = (1.5 - hp_ratio) * 4.0 + maxf(0.0, threat_dist_world - d_opp_ally)
				if is_targeting_ally:
					urgency += 2.5
				if urgency > best_urgency:
					best_urgency = urgency
					best_ally = ally
					best_threat = opp

	if best_ally != null and best_threat != null:
		return { "ally": best_ally, "threat": best_threat }
	return {}

## Validates Manual EX Skill targeting for all 5 TargetingTypes.
## Returns:
## {
##   "valid": bool,
##   "reason": String,
##   "affected_units": Array,
##   "resolved_pos": Vector3,
##   "resolved_unit": Node,
##   "direction": Vector3,
## }
static func validate_skill_target(
	caster: Node,
	skill: SkillData,
	cursor_world_pos: Vector3,
	hovered_unit: Node,
	all_combat_units: Array,
	config: BattleConfig
) -> Dictionary:
	var result := {
		"valid": false,
		"reason": "",
		"affected_units": [],
		"resolved_pos": Vector3(cursor_world_pos.x, 0.0, cursor_world_pos.z),
		"resolved_unit": null,
		"direction": Vector3.RIGHT,
	}

	if caster == null or skill == null:
		result["reason"] = "Invalid caster or skill"
		return result

	var unit_size: float = config.battle_unit_size
	var cast_range_world: float = skill.cast_range * unit_size
	var caster_pos: Vector3 = caster.global_position if caster is Node3D else Vector3.ZERO
	caster_pos.y = 0.0
	var target_pos := Vector3(cursor_world_pos.x, 0.0, cursor_world_pos.z)

	match skill.targeting_type:
		CombatEnums.TargetingType.SELF:
			if caster is Node3D and caster.is_alive():
				result["valid"] = true
				result["resolved_unit"] = caster
				result["resolved_pos"] = caster_pos
				result["affected_units"] = [caster]
			else:
				result["reason"] = "Caster defeated"

		CombatEnums.TargetingType.DIRECTIONAL_CONE:
			var dir := target_pos - caster_pos
			dir.y = 0.0
			if dir.length_squared() < 0.001:
				dir = Vector3.RIGHT if caster.faction == CombatEnums.Faction.PLAYER else Vector3.LEFT
			dir = dir.normalized()
			result["direction"] = dir
			result["resolved_pos"] = caster_pos + dir * (skill.skill_reach * unit_size)

			var reach_world: float = skill.skill_reach * unit_size
			var half_angle_rad: float = deg_to_rad(skill.effect_angle_deg * 0.5)
			var affected: Array = []
			for u in all_combat_units:
				if u == null or not u.is_alive() or u.faction == caster.faction:
					continue
				var to_u: Vector3 = u.global_position - caster_pos
				to_u.y = 0.0
				var dist: float = to_u.length()
				if dist <= reach_world + config.unit_collision_radius:
					var angle := dir.angle_to(to_u.normalized()) if dist > 0.01 else 0.0
					if angle <= half_angle_rad:
						affected.append(u)
			result["affected_units"] = affected
			# Directional cone can be aimed anywhere from caster position
			result["valid"] = true

		CombatEnums.TargetingType.SINGLE_ENEMY:
			var chosen: Node = null
			if hovered_unit != null and hovered_unit.is_alive() and hovered_unit.faction != caster.faction:
				chosen = hovered_unit
			else:
				# Snap to nearest enemy within generous pick radius
				var pick_radius: float = unit_size * 0.85
				var best_d: float = pick_radius
				for u in all_combat_units:
					if u == null or not u.is_alive() or u.faction == caster.faction:
						continue
					var d := horizontal_distance(target_pos, u.global_position)
					if d < best_d:
						best_d = d
						chosen = u

			if chosen == null:
				result["reason"] = "Select an enemy target"
				return result

			var dist_to_caster := horizontal_distance(caster_pos, chosen.global_position)
			if not skill.is_global_range and dist_to_caster > cast_range_world + config.unit_collision_radius:
				result["reason"] = "Target out of range"
				result["resolved_unit"] = chosen
				result["resolved_pos"] = chosen.global_position
				return result

			result["valid"] = true
			result["resolved_unit"] = chosen
			result["resolved_pos"] = chosen.global_position
			result["affected_units"] = [chosen]

		CombatEnums.TargetingType.SINGLE_ALLY:
			var chosen: Node = null
			if hovered_unit != null and hovered_unit.is_alive() and hovered_unit.faction == caster.faction:
				chosen = hovered_unit
			else:
				var pick_radius: float = unit_size * 0.85
				var best_d: float = pick_radius
				for u in all_combat_units:
					if u == null or not u.is_alive() or u.faction != caster.faction:
						continue
					var d := horizontal_distance(target_pos, u.global_position)
					if d < best_d:
						best_d = d
						chosen = u

			if chosen == null:
				result["reason"] = "Select an ally"
				return result

			if not skill.is_global_range and caster is Node3D:
				var dist_to_caster := horizontal_distance(caster_pos, chosen.global_position)
				if dist_to_caster > cast_range_world + config.unit_collision_radius:
					result["reason"] = "Ally out of range"
					result["resolved_unit"] = chosen
					result["resolved_pos"] = chosen.global_position
					return result

			result["valid"] = true
			result["resolved_unit"] = chosen
			result["resolved_pos"] = chosen.global_position
			result["affected_units"] = [chosen]

		CombatEnums.TargetingType.CIRCULAR_GROUND:
			var dist_from_caster := horizontal_distance(caster_pos, target_pos)
			if not skill.is_global_range and dist_from_caster > cast_range_world:
				result["reason"] = "Out of cast range"
				return result

			var radius_world: float = skill.effect_radius * unit_size
			var affected: Array = []
			for u in all_combat_units:
				if u == null or not u.is_alive() or u.faction == caster.faction:
					continue
				if horizontal_distance(target_pos, u.global_position) <= radius_world + config.unit_collision_radius:
					affected.append(u)
			result["valid"] = true
			result["affected_units"] = affected
			result["resolved_pos"] = target_pos

	return result
