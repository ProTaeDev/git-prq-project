class_name TargetingSystem
extends RefCounted
## Handles Universal Automatic AI Targeting (no class-specific AI)
## and Manual 2D EX Skill Validation for all 5 Targeting Types.

static func dist_2d(a: Vector2, b: Vector2) -> float:
	return a.distance_to(b)

## Projects a 2D world-space delta onto the un-foreshortened 2.5D floor plane.
static func to_ground_vec(world_delta: Vector2, config: BattleConfig) -> Vector2:
	var ys: float = maxf(0.15, config.ground_y_scale) if config != null else 0.46
	return Vector2(world_delta.x, world_delta.y / ys)

## Converts a floor-plane vector back into 2D screen/world pixels.
static func from_ground_vec(ground_vec: Vector2, config: BattleConfig) -> Vector2:
	var ys: float = maxf(0.15, config.ground_y_scale) if config != null else 0.46
	return Vector2(ground_vec.x, ground_vec.y * ys)

static func ground_dist(a: Vector2, b: Vector2, config: BattleConfig) -> float:
	return to_ground_vec(b - a, config).length()

static func get_opponents(unit: Node, all_units: Array) -> Array:
	var result: Array = []
	for u in all_units:
		if u == null or not is_instance_valid(u) or not u.is_alive():
			continue
		if "behavior_targetable" in u and not bool(u.behavior_targetable):
			continue
		if u.faction != unit.faction:
			result.append(u)
	return result

static func get_allies(unit: Node, all_units: Array, include_self: bool = true) -> Array:
	var result: Array = []
	for u in all_units:
		if u == null or not is_instance_valid(u) or not u.is_alive():
			continue
		if u.faction == unit.faction:
			if include_self or u != unit:
				result.append(u)
	return result

## Universal Combat AI Target Acquisition:
## - Respects player Focus Target if enabled and valid
## - Otherwise selects nearest alive opponent (same rule for every class!)
static func find_universal_target(unit: Node2D, all_units: Array, focus_target: Node2D, config: BattleConfig) -> Node2D:
	# T03-05 MK09 Provoke Override: while provoked, unit MUST target the alive Provoker!
	if "status_manager" in unit and unit.status_manager != null:
		var provoker: Node2D = unit.status_manager.get_active_provoker()
		if provoker != null and is_instance_valid(provoker) and provoker.is_alive() and provoker.faction != unit.faction:
			return provoker

	var opponents := get_opponents(unit, all_units)
	if opponents.is_empty():
		return null

	if (
		config.enable_focus_target
		and unit.faction == CombatEnums.Faction.PLAYER
		and focus_target != null
		and is_instance_valid(focus_target)
		and focus_target.is_alive()
		and focus_target.faction != unit.faction
	):
		return focus_target

	var nearest: Node2D = null
	var min_dist: float = INF
	for opp in opponents:
		var opp2d: Node2D = opp
		var d: float = dist_2d(unit.global_position, opp2d.global_position)
		if d < min_dist:
			min_dist = d
			nearest = opp2d
	return nearest

## Validates Manual EX Skill targeting on the 2D battlefield for all 5 TargetingTypes.
static func validate_skill_target(
	caster: Node,
	skill: SkillData,
	cursor_world_pos: Vector2,
	hovered_unit: Node,
	all_combat_units: Array,
	config: BattleConfig
) -> Dictionary:
	var result := {
		"valid": false,
		"reason": "",
		"affected_units": [],
		"resolved_pos": cursor_world_pos,
		"resolved_unit": null,
		"direction": Vector2.RIGHT,
	}

	if caster == null or skill == null:
		result["reason"] = "Invalid caster or skill"
		return result

	var u_px: float = config.battle_unit_pixels
	var cast_range_px: float = skill.cast_range * u_px
	var caster_pos: Vector2 = (caster as Node2D).global_position if caster is Node2D else Vector2.ZERO

	match skill.targeting_type:
		CombatEnums.TargetingType.SELF:
			if caster is Node2D and caster.is_alive():
				result["valid"] = true
				result["resolved_unit"] = caster
				result["resolved_pos"] = caster_pos
				if skill.provoke_radius > 0.0:
					var p_rad: float = skill.provoke_radius * u_px
					var prov_targets: Array = []
					for u in all_combat_units:
						if u == null or not is_instance_valid(u) or not u.is_alive() or u.faction == caster.faction:
							continue
						if ground_dist(caster_pos, (u as Node2D).global_position, config) <= p_rad + config.unit_collision_radius:
							prov_targets.append(u)
					result["affected_units"] = prov_targets
				else:
					result["affected_units"] = [caster]
			else:
				result["reason"] = "Caster defeated"

		CombatEnums.TargetingType.DIRECTIONAL_CONE:
			var raw_dir: Vector2 = to_ground_vec(cursor_world_pos - caster_pos, config)
			if raw_dir.length_squared() < 1.0:
				raw_dir = Vector2.RIGHT if caster.faction == CombatEnums.Faction.PLAYER else Vector2.LEFT
			var dir: Vector2 = raw_dir.normalized()
			var reach_px: float = skill.skill_reach * u_px
			result["direction"] = dir
			result["resolved_pos"] = caster_pos + from_ground_vec(dir * reach_px, config)

			var half_angle_rad: float = deg_to_rad(skill.effect_angle_deg * 0.5)
			var affected: Array = []
			for u in all_combat_units:
				if u == null or not is_instance_valid(u) or not u.is_alive() or u.faction == caster.faction:
					continue
				var u2d: Node2D = u
				var to_u: Vector2 = to_ground_vec(u2d.global_position - caster_pos, config)
				var d: float = to_u.length()
				if d <= reach_px + config.unit_collision_radius:
					var angle: float = absf(dir.angle_to(to_u.normalized())) if d > 0.5 else 0.0
					if angle <= half_angle_rad:
						affected.append(u)
			result["affected_units"] = affected
			result["valid"] = true

		CombatEnums.TargetingType.SINGLE_ENEMY:
			var chosen: Node2D = null
			if hovered_unit != null and is_instance_valid(hovered_unit) and hovered_unit.is_alive() and hovered_unit.faction != caster.faction:
				chosen = hovered_unit as Node2D
			else:
				var pick_r: float = u_px * 0.95
				var best_d: float = pick_r
				for u in all_combat_units:
					if u == null or not is_instance_valid(u) or not u.is_alive() or u.faction == caster.faction:
						continue
					var u2d: Node2D = u
					var d: float = dist_2d(cursor_world_pos, u2d.global_position)
					if d < best_d:
						best_d = d
						chosen = u2d

			if chosen == null:
				result["reason"] = "Select an enemy target"
				return result

			var dist_to_caster: float = ground_dist(caster_pos, chosen.global_position, config)
			if not skill.is_global_range and dist_to_caster > cast_range_px + config.unit_collision_radius:
				result["reason"] = "Target out of range"
				result["resolved_unit"] = chosen
				result["resolved_pos"] = chosen.global_position
				return result

			result["valid"] = true
			result["resolved_unit"] = chosen
			result["resolved_pos"] = chosen.global_position
			result["affected_units"] = [chosen]

		CombatEnums.TargetingType.SINGLE_ALLY:
			var chosen: Node2D = null
			if hovered_unit != null and is_instance_valid(hovered_unit) and hovered_unit.is_alive() and hovered_unit.faction == caster.faction:
				chosen = hovered_unit as Node2D
			else:
				var pick_r: float = u_px * 0.95
				var best_d: float = pick_r
				for u in all_combat_units:
					if u == null or not is_instance_valid(u) or not u.is_alive() or u.faction != caster.faction:
						continue
					var u2d: Node2D = u
					var d: float = dist_2d(cursor_world_pos, u2d.global_position)
					if d < best_d:
						best_d = d
						chosen = u2d

			if chosen == null:
				result["reason"] = "Select an ally"
				return result

			if not skill.is_global_range and caster is Node2D:
				var dist_to_caster: float = ground_dist(caster_pos, chosen.global_position, config)
				if dist_to_caster > cast_range_px + config.unit_collision_radius:
					result["reason"] = "Ally out of range"
					result["resolved_unit"] = chosen
					result["resolved_pos"] = chosen.global_position
					return result

			result["valid"] = true
			result["resolved_unit"] = chosen
			result["resolved_pos"] = chosen.global_position
			result["affected_units"] = [chosen]

		CombatEnums.TargetingType.CIRCULAR_GROUND:
			if skill.spawns_supply_drop:
				var clamped_pos := Vector2(
					clampf(cursor_world_pos.x, config.arena_min_x + 28.0, config.arena_max_x - 28.0),
					clampf(cursor_world_pos.y, config.arena_min_y + 18.0, config.arena_max_y - 18.0)
				)
				result["valid"] = true
				result["affected_units"] = []
				result["resolved_pos"] = clamped_pos
				return result
			var dist_from_caster: float = ground_dist(caster_pos, cursor_world_pos, config)
			if not skill.is_global_range and dist_from_caster > cast_range_px:
				result["reason"] = "Out of cast range"
				return result

			var rad_px: float = skill.effect_radius * u_px
			var affected: Array = []
			for u in all_combat_units:
				if u == null or not is_instance_valid(u) or not u.is_alive() or u.faction == caster.faction:
					continue
				var u2d: Node2D = u
				if ground_dist(cursor_world_pos, u2d.global_position, config) <= rad_px + config.unit_collision_radius:
					affected.append(u)
			result["valid"] = true
			result["affected_units"] = affected
			result["resolved_pos"] = cursor_world_pos

	return result
