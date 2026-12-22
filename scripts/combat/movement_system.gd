class_name MovementSystem
extends RefCounted
## 2D X/Y Battlefield Movement System:
## - Free X/Y movement clamped cleanly to the 2D arena depth lane.
## - Allies can pass through / smoothly sidestep each other (melee NEVER gets blocked by ranged allies).
## - Soft separation reduces sprite overlap while keeping ranged units jitter-free.

static func move_unit_toward(
	unit: Node2D,
	desired_pos: Vector2,
	move_speed_px: float,
	battle_delta: float,
	all_units: Array,
	config: BattleConfig
) -> void:
	if battle_delta <= 0.0 or move_speed_px <= 0.0:
		return

	var pos: Vector2 = unit.global_position
	var to_dest: Vector2 = desired_pos - pos
	var dist: float = to_dest.length()

	var move_dir := Vector2.ZERO
	if dist > 1.0:
		move_dir = to_dest / dist

	# Compute soft separation; allies yield tangentially on Y so melee units walk smoothly past ranged allies!
	var separation := compute_separation(unit, move_dir, all_units, config)
	var combined: Vector2 = move_dir + separation * 0.65
	if combined.length_squared() > 0.0001:
		combined = combined.normalized()

	var step_dist: float = minf(dist, move_speed_px * battle_delta) if dist > 1.0 else (move_speed_px * 0.4 * battle_delta)
	var next_pos: Vector2 = pos + combined * step_dist
	next_pos.x = clampf(next_pos.x, config.arena_min_x, config.arena_max_x)
	next_pos.y = clampf(next_pos.y, config.arena_min_y, config.arena_max_y)
	unit.global_position = next_pos

static func apply_idle_separation(unit: Node2D, battle_delta: float, all_units: Array, config: BattleConfig) -> void:
	if battle_delta <= 0.0:
		return
	var sep := compute_separation(unit, Vector2.ZERO, all_units, config)
	if sep.length_squared() < 0.04:
		return
	# Gentle vertical/lateral unstacking when idle so sprites stay readable without jittering out of range
	var push := Vector2(sep.x * 0.25, sep.y * 0.85)
	var next_pos: Vector2 = unit.global_position + push * (42.0 * battle_delta)
	next_pos.x = clampf(next_pos.x, config.arena_min_x, config.arena_max_x)
	next_pos.y = clampf(next_pos.y, config.arena_min_y, config.arena_max_y)
	unit.global_position = next_pos

static func _get_unit_radius(u: Node, config: BattleConfig) -> float:
	if u != null and u.has_method("get_collision_radius"):
		return float(u.get_collision_radius())
	return config.unit_collision_radius if config != null else 38.0

static func compute_separation(unit: Node2D, move_dir: Vector2, all_units: Array, config: BattleConfig) -> Vector2:
	var r_self: float = _get_unit_radius(unit, config)
	var push := Vector2.ZERO
	var pos: Vector2 = unit.global_position

	for other in all_units:
		if other == null or other == unit or not is_instance_valid(other) or not other.is_alive():
			continue
		var other2d: Node2D = other
		var min_sep: float = (r_self + _get_unit_radius(other2d, config)) * 0.98
		var diff: Vector2 = pos - other2d.global_position
		var d: float = diff.length()
		if d < min_sep:
			if d < 0.5:
				# Deterministic vertical nudge based on instance id so two units never lock symmetrically
				var sign_y: float = 1.0 if (unit.get_instance_id() > other.get_instance_id()) else -1.0
				diff = Vector2(0.0, sign_y)
				d = 1.0
			var strength: float = (min_sep - d) / min_sep
			var norm_diff: Vector2 = diff / d

			if other.faction == unit.faction and move_dir.length_squared() > 0.01:
				# Ally pass-through: deflect primarily on Y (depth lane) so melee passes right past ranged allies!
				var sidestep_y: float = norm_diff.y
				if absf(sidestep_y) < 0.25:
					sidestep_y = 1.0 if (unit.get_instance_id() % 2 == 0) else -1.0
				push += Vector2(norm_diff.x * 0.15, signf(sidestep_y) * 0.95) * strength
			else:
				push += norm_diff * strength
	return push
