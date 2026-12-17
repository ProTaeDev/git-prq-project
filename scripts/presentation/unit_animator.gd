class_name UnitAnimator
extends RefCounted
## Procedural Functional Combat Animation Controller (M03C).
## Drives placeholder 3D body & weapon pivots purely from Unified Battle Time
## (automatically respects Pause, Battle Speed x1/x2, and Aiming Slow-Mo).

var body_pivot: Node3D
var weapon_pivot: Node3D
var unit_class: CombatEnums.UnitClass = CombatEnums.UnitClass.FIGHTER

var _cycle_time: float = 0.0
var _base_weapon_pos: Vector3 = Vector3.ZERO
var _base_weapon_rot: Vector3 = Vector3.ZERO

func setup(p_body_pivot: Node3D, p_weapon_pivot: Node3D, p_unit_class: CombatEnums.UnitClass) -> void:
	body_pivot = p_body_pivot
	weapon_pivot = p_weapon_pivot
	unit_class = p_unit_class
	if weapon_pivot != null:
		_base_weapon_pos = weapon_pivot.position
		_base_weapon_rot = weapon_pivot.rotation
	_cycle_time = randf_range(0.0, TAU)

## Updates procedural transforms for the active UnitAnimState and normalized phase progress [0..1].
func step(battle_delta: float, anim_state: CombatEnums.UnitAnimState, phase_progress: float) -> void:
	if body_pivot == null or battle_delta <= 0.0:
		return

	_cycle_time += battle_delta
	var p := clampf(phase_progress, 0.0, 1.0)

	var target_body_pos := Vector3.ZERO
	var target_body_rot := Vector3.ZERO
	var target_body_scale := Vector3.ONE
	var target_w_pos := _base_weapon_pos
	var target_w_rot := _base_weapon_rot

	match anim_state:
		CombatEnums.UnitAnimState.IDLE:
			# Gentle breathing bob + subtle weapon sway
			var breath := sin(_cycle_time * 2.6)
			target_body_pos.y = breath * 0.035
			target_body_scale = Vector3(1.0 - breath * 0.015, 1.0 + breath * 0.02, 1.0 - breath * 0.015)
			target_w_rot.x = breath * 0.06

		CombatEnums.UnitAnimState.MOVE:
			# Crisp rhythmic stride bounce + forward lean
			var stride := sin(_cycle_time * 10.5)
			target_body_pos.y = absf(stride) * 0.14
			target_body_rot.x = 0.18 # Lean forward into movement (+Z local forward)
			target_body_rot.z = stride * 0.09
			target_w_rot.x = -0.15 + stride * 0.18

		CombatEnums.UnitAnimState.ATTACK_WINDUP:
			# Anticipation wind-up pose (distinct per class)
			var ease_p := ease(p, 0.5)
			match unit_class:
				CombatEnums.UnitClass.ARCHER:
					target_body_pos.z = -0.14 * ease_p
					target_body_rot.x = -0.10 * ease_p
					target_w_pos.z = _base_weapon_pos.z + 0.18 * ease_p
					target_w_rot.x = -0.18 * ease_p
				CombatEnums.UnitClass.MAGE:
					target_body_pos.y = 0.08 * ease_p
					target_body_rot.x = -0.16 * ease_p
					target_w_pos.y = _base_weapon_pos.y + 0.24 * ease_p
					target_w_rot.x = -0.35 * ease_p
				CombatEnums.UnitClass.TANK, CombatEnums.UnitClass.GUARDIAN:
					target_body_pos.z = -0.18 * ease_p
					target_body_rot.y = -0.22 * ease_p
					target_w_pos.z = _base_weapon_pos.z - 0.14 * ease_p
				_:
					# Fighter / Assassin: pull sword back to right-rear
					target_body_pos.z = -0.16 * ease_p
					target_body_rot.y = -0.45 * ease_p
					target_body_rot.x = -0.12 * ease_p
					target_w_rot.y = -0.85 * ease_p
					target_w_rot.x = -0.35 * ease_p

		CombatEnums.UnitAnimState.ATTACK_EXECUTION:
			# Impact strike / projectile release snap!
			var snap := sin(p * PI * 0.5)
			match unit_class:
				CombatEnums.UnitClass.ARCHER:
					# Bow release recoil
					target_body_pos.z = -0.22 * snap
					target_body_rot.x = -0.16 * snap
					target_w_pos.z = _base_weapon_pos.z + 0.08
				CombatEnums.UnitClass.MAGE:
					# Staff forward thrust
					target_body_pos.z = 0.22 * snap
					target_body_rot.x = 0.22 * snap
					target_w_pos.z = _base_weapon_pos.z + 0.35 * snap
					target_w_rot.x = 0.55 * snap
				CombatEnums.UnitClass.TANK, CombatEnums.UnitClass.GUARDIAN:
					# Heavy forward thrust / bash
					target_body_pos.z = 0.34 * snap
					target_body_rot.x = 0.20 * snap
					target_w_pos.z = _base_weapon_pos.z + 0.32 * snap
				_:
					# Sweeping forward sword slash
					target_body_pos.z = 0.36 * snap
					target_body_rot.y = lerpf(-0.45, 0.55, snap)
					target_body_rot.x = 0.22 * snap
					target_w_rot.y = lerpf(-0.85, 1.05, snap)
					target_w_rot.x = 0.45 * snap

		CombatEnums.UnitAnimState.ATTACK_RECOVERY:
			# Smooth settle back from strike pose to neutral stance
			var settle := 1.0 - ease(p, 0.4)
			target_body_pos.z = 0.22 * settle
			target_body_rot.x = 0.14 * settle
			target_body_rot.y = 0.28 * settle
			target_w_rot.y = 0.45 * settle
			target_w_rot.x = 0.20 * settle

		CombatEnums.UnitAnimState.SKILL_CAST:
			# Dramatic EX Skill Preparation / Channeling pose + charging pulse
			var charge := ease(p, 0.5)
			var pulse := sin(_cycle_time * 18.0) * 0.04
			target_body_pos.y = 0.14 * charge + absf(pulse)
			target_body_pos.z = -0.12 * charge
			target_body_rot.x = -0.22 * charge
			target_body_scale = Vector3(1.0 + pulse, 1.0 + 0.06 * charge, 1.0 + pulse)
			target_w_pos.y = _base_weapon_pos.y + 0.38 * charge
			target_w_rot.x = -0.65 * charge

		CombatEnums.UnitAnimState.SKILL_RECOVERY:
			# Explosive EX Skill follow-through settling smoothly back to Idle
			var rem := 1.0 - ease(p, 0.35)
			target_body_pos.z = 0.42 * rem
			target_body_rot.x = 0.28 * rem
			target_w_pos.z = _base_weapon_pos.z + 0.32 * rem
			target_w_rot.x = 0.65 * rem

		CombatEnums.UnitAnimState.DEFEATED:
			target_body_pos.y = -0.4
			target_body_rot.x = 1.4

	# Smooth blend into target pose (responsive at both 1x and 2x speed)
	var blend := 1.0 - exp(-22.0 * battle_delta)
	body_pivot.position = body_pivot.position.lerp(target_body_pos, blend)
	body_pivot.rotation = body_pivot.rotation.lerp(target_body_rot, blend)
	body_pivot.scale = body_pivot.scale.lerp(target_body_scale, blend)
	if weapon_pivot != null:
		weapon_pivot.position = weapon_pivot.position.lerp(target_w_pos, blend)
		weapon_pivot.rotation = weapon_pivot.rotation.lerp(target_w_rot, blend)
