class_name NormalAttackPatternResolver
extends RefCounted
## Spatial Hit Detection for Normal Attack Patterns (T02-09 Experimental + Scope Amendment).
## - Supports Single, Arc, Line, and Splash
## - Pure spatial hit detection — NO Max Targets cap! Every alive opponent inside the area is hit.
## - Shared identically by Player, Enemy, and Competitive AI.
## - Evaluates using real live positions at the exact moment Normal Attack deals damage.
## - Guarantees: no friendly fire, no dead units, no duplicate hits, Primary Target first, deterministic secondary ordering.

static func resolve(
	attacker: Node2D,
	primary_target: Node2D,
	all_combat_units: Array,
	config: BattleConfig
) -> Dictionary:
	var udata: UnitData = attacker.unit_data if (attacker != null and "unit_data" in attacker) else null
	var pattern: CombatEnums.AttackPattern = udata.attack_pattern if udata != null else CombatEnums.AttackPattern.SINGLE
	var u_px: float = config.battle_unit_pixels if config != null else 95.0

	var attacker_pos: Vector2 = attacker.global_position if attacker != null else Vector2.ZERO
	var primary_pos: Vector2 = primary_target.global_position if (primary_target != null and is_instance_valid(primary_target)) else attacker_pos

	var raw_dir: Vector2 = TargetingSystem.to_ground_vec(primary_pos - attacker_pos, config)
	if raw_dir.length_squared() < 0.001:
		var facing_x: float = 1.0 if (attacker != null and attacker.faction == CombatEnums.Faction.PLAYER) else -1.0
		raw_dir = Vector2(facing_x, 0.0)
	var dir: Vector2 = raw_dir.normalized()

	var arc_angle_deg: float = clampf(udata.normal_arc_angle_deg, 5.0, 360.0) if udata != null else 110.0
	var arc_range_px: float = maxf(0.1, udata.normal_arc_range) * u_px if udata != null else 2.0 * u_px
	var line_len_px: float = maxf(0.1, udata.normal_line_length) * u_px if udata != null else 3.2 * u_px
	var line_width_px: float = maxf(0.1, udata.normal_line_width) * u_px if udata != null else 0.9 * u_px
	var splash_radius_px: float = maxf(0.1, udata.normal_splash_radius) * u_px if udata != null else 1.6 * u_px

	var result := {
		"pattern": pattern,
		"attacker_pos": attacker_pos,
		"primary_pos": primary_pos,
		"direction": dir,
		"primary_target": primary_target,
		"secondary_targets": [],
		"arc_angle_deg": arc_angle_deg,
		"arc_range_px": arc_range_px,
		"line_length_px": line_len_px,
		"line_width_px": line_width_px,
		"splash_radius_px": splash_radius_px,
	}

	if attacker == null or primary_target == null or not is_instance_valid(primary_target) or not primary_target.is_alive():
		return result
	if primary_target.faction == attacker.faction:
		result["primary_target"] = null
		return result

	if pattern == CombatEnums.AttackPattern.SINGLE:
		return result

	# Collect ALL alive enemy secondary targets inside pattern geometry (NO Max Targets limit!)
	var seen_ids: Dictionary = {}
	seen_ids[primary_target.get_instance_id()] = true
	var candidates: Array = []

	var half_angle_rad: float = deg_to_rad(arc_angle_deg * 0.5)
	var half_line_width_px: float = line_width_px * 0.5

	for u in all_combat_units:
		if u == null or not is_instance_valid(u) or not u.is_alive():
			continue
		if u.faction == attacker.faction:
			continue
		var uid: int = u.get_instance_id()
		if seen_ids.has(uid):
			continue
		var u2d: Node2D = u
		var u_radius: float = _unit_radius(u2d, config)
		var matched := false

		match pattern:
			CombatEnums.AttackPattern.ARC:
				var to_u: Vector2 = TargetingSystem.to_ground_vec(u2d.global_position - attacker_pos, config)
				var d: float = to_u.length()
				if d <= arc_range_px + u_radius:
					var ang: float = absf(dir.angle_to(to_u.normalized())) if d > 0.5 else 0.0
					if ang <= half_angle_rad:
						matched = true

			CombatEnums.AttackPattern.LINE:
				var to_u: Vector2 = TargetingSystem.to_ground_vec(u2d.global_position - attacker_pos, config)
				var along: float = to_u.dot(dir)
				var perp: float = absf(to_u.cross(dir))
				if along >= -u_radius * 0.5 and along <= line_len_px + u_radius and perp <= half_line_width_px + u_radius:
					matched = true

			CombatEnums.AttackPattern.SPLASH:
				var d_primary: float = TargetingSystem.ground_dist(primary_pos, u2d.global_position, config)
				if d_primary <= splash_radius_px + u_radius:
					matched = true

		if matched:
			seen_ids[uid] = true
			candidates.append({
				"unit": u2d,
				"dist": TargetingSystem.ground_dist(primary_pos, u2d.global_position, config),
				"id": uid,
			})

	# Deterministic ordering: nearest to primary target, tie-broken by instance ID
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = float(a["dist"])
		var db: float = float(b["dist"])
		if not is_equal_approx(da, db):
			return da < db
		return int(a["id"]) < int(b["id"])
	)

	var secondaries: Array = []
	for c in candidates:
		secondaries.append(c["unit"])
	result["secondary_targets"] = secondaries
	return result

static func _unit_radius(u: Node, config: BattleConfig) -> float:
	if u != null and u.has_method("get_collision_radius"):
		return float(u.get_collision_radius())
	return config.unit_collision_radius if config != null else 38.0
