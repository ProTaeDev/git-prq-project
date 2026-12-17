class_name MovementSystem
extends RefCounted
## Handles smooth 2D-plane movement in 3D space with unit-to-unit separation avoidance
## and battlefield boundary clamping.

const ARENA_HALF_X: float = 24.0
const ARENA_HALF_Z: float = 9.0

static func move_unit_toward(
	unit: Node3D,
	desired_pos: Vector3,
	move_speed_world: float,
	battle_delta: float,
	all_units: Array,
	config: BattleConfig
) -> void:
	if battle_delta <= 0.0 or move_speed_world <= 0.0:
		return

	var pos := unit.global_position
	var to_dest := Vector3(desired_pos.x - pos.x, 0.0, desired_pos.z - pos.z)
	var dist := to_dest.length()

	var move_dir := Vector3.ZERO
	if dist > 0.05:
		move_dir = to_dest / dist

	var separation := compute_separation(unit, all_units, config)
	var combined := move_dir + separation * 1.15
	combined.y = 0.0
	if combined.length_squared() > 0.0001:
		combined = combined.normalized()

	var step_dist := minf(dist, move_speed_world * battle_delta) if dist > 0.05 else (move_speed_world * 0.5 * battle_delta)
	var next_pos := pos + combined * step_dist
	next_pos.y = 0.0
	next_pos.x = clampf(next_pos.x, -ARENA_HALF_X, ARENA_HALF_X)
	next_pos.z = clampf(next_pos.z, -ARENA_HALF_Z, ARENA_HALF_Z)
	unit.global_position = next_pos

	if move_dir.length_squared() > 0.01:
		unit.face_direction(move_dir)

static func apply_idle_separation(unit: Node3D, battle_delta: float, all_units: Array, config: BattleConfig) -> void:
	if battle_delta <= 0.0:
		return
	var sep := compute_separation(unit, all_units, config)
	if sep.length_squared() < 0.001:
		return
	var next_pos := unit.global_position + sep * (2.2 * battle_delta)
	next_pos.y = 0.0
	next_pos.x = clampf(next_pos.x, -ARENA_HALF_X, ARENA_HALF_X)
	next_pos.z = clampf(next_pos.z, -ARENA_HALF_Z, ARENA_HALF_Z)
	unit.global_position = next_pos

static func compute_separation(unit: Node3D, all_units: Array, config: BattleConfig) -> Vector3:
	var min_sep: float = config.unit_collision_radius * 2.15
	var push := Vector3.ZERO
	var pos := unit.global_position
	for other in all_units:
		if other == null or other == unit or not other.is_alive():
			continue
		var diff := Vector3(pos.x - other.global_position.x, 0.0, pos.z - other.global_position.z)
		var d := diff.length()
		if d < min_sep:
			if d < 0.001:
				diff = Vector3(1.0, 0.0, 0.3).normalized()
				d = 0.01
			var strength := (min_sep - d) / min_sep
			push += (diff / d) * strength
	return push
