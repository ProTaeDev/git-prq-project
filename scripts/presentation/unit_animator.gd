class_name UnitAnimator
extends RefCounted
## Procedural Functional Combat Animation Controller (M03C).
## Drives placeholder 3D body & weapon pivots purely from Unified Battle Time
## (automatically respects Pause, Battle Speed x1/x2, and Aiming Slow-Mo).

var body_pivot: Node3D
var weapon_pivot: Node3D
var head_pivot: Node3D
var ponytail_pivot: Node3D
var left_arm_pivot: Node3D
var right_arm_pivot: Node3D
var left_leg_pivot: Node3D
var right_leg_pivot: Node3D
var unit_class: CombatEnums.UnitClass = CombatEnums.UnitClass.FIGHTER

var _cycle_time: float = 0.0
var _base_weapon_pos: Vector3 = Vector3.ZERO
var _base_weapon_rot: Vector3 = Vector3.ZERO
var _base_left_arm_rot: Vector3 = Vector3.ZERO
var _base_right_arm_rot: Vector3 = Vector3.ZERO

func setup(p_body_pivot: Node3D, p_weapon_pivot: Node3D, p_unit_class: CombatEnums.UnitClass, rig_parts: Dictionary = {}) -> void:
	body_pivot = p_body_pivot
	weapon_pivot = p_weapon_pivot
	unit_class = p_unit_class
	head_pivot = rig_parts.get("head", null)
	ponytail_pivot = rig_parts.get("ponytail", null)
	left_arm_pivot = rig_parts.get("left_arm", null)
	right_arm_pivot = rig_parts.get("right_arm", null)
	left_leg_pivot = rig_parts.get("left_leg", null)
	right_leg_pivot = rig_parts.get("right_leg", null)
	if weapon_pivot != null:
		_base_weapon_pos = weapon_pivot.position
		_base_weapon_rot = weapon_pivot.rotation
	if left_arm_pivot != null:
		_base_left_arm_rot = left_arm_pivot.rotation
	if right_arm_pivot != null:
		_base_right_arm_rot = right_arm_pivot.rotation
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
	if weapon_pivot != null and right_arm_pivot == null:
		weapon_pivot.position = weapon_pivot.position.lerp(target_w_pos, blend)
		weapon_pivot.rotation = weapon_pivot.rotation.lerp(target_w_rot, blend)

	# Articulated Semi-Chibi Limb & Secondary Physics Animation (when model exposes articulated rig)
	if left_leg_pivot != null and right_leg_pivot != null:
		_step_articulated_rig(anim_state, p, blend)

func _step_articulated_rig(anim_state: CombatEnums.UnitAnimState, p: float, blend: float) -> void:
	var l_leg_rot := Vector3.ZERO
	var r_leg_rot := Vector3.ZERO
	var l_arm_rot := _base_left_arm_rot
	var r_arm_rot := _base_right_arm_rot
	var head_rot := Vector3.ZERO
	var pt_rot := Vector3.ZERO

	match anim_state:
		CombatEnums.UnitAnimState.IDLE:
			var b := sin(_cycle_time * 2.6)
			l_arm_rot.x = b * 0.06
			r_arm_rot.x = -0.18 + b * 0.06
			pt_rot.z = b * 0.08
			pt_rot.x = -b * 0.05

		CombatEnums.UnitAnimState.MOVE:
			var s := sin(_cycle_time * 10.5)
			l_leg_rot.x = s * 0.62
			r_leg_rot.x = -s * 0.62
			l_arm_rot.x = -s * 0.55
			r_arm_rot.x = -0.35 + s * 0.35
			head_rot.x = -0.10
			pt_rot.x = -0.28 + absf(s) * 0.16
			pt_rot.z = s * 0.18

		CombatEnums.UnitAnimState.ATTACK_WINDUP:
			var e := ease(p, 0.5)
			# Raise sword arm high & back for wide slash anticipation
			r_arm_rot.x = lerpf(-0.2, -1.55, e)
			r_arm_rot.y = lerpf(0.0, -0.55, e)
			l_arm_rot.x = lerpf(0.0, 0.45, e)
			pt_rot.z = 0.25 * e

		CombatEnums.UnitAnimState.ATTACK_EXECUTION:
			var snap := sin(p * PI * 0.5)
			# Fast sweeping sword arc forward & across!
			r_arm_rot.x = lerpf(-1.55, 0.95, snap)
			r_arm_rot.y = lerpf(-0.55, 0.85, snap)
			l_arm_rot.x = lerpf(0.45, -0.55, snap)
			pt_rot.z = -0.38 * snap

		CombatEnums.UnitAnimState.ATTACK_RECOVERY:
			var rem := 1.0 - ease(p, 0.4)
			r_arm_rot.x = lerpf(-0.18, 0.85, rem)
			r_arm_rot.y = 0.70 * rem
			pt_rot.z = -0.20 * rem

		CombatEnums.UnitAnimState.SKILL_CAST:
			# Heroic Shepherd's Arc charge pose (sword raised overhead)
			var c := ease(p, 0.5)
			var vib := sin(_cycle_time * 20.0) * 0.05
			r_arm_rot.x = lerpf(-0.2, -2.15, c) + vib
			l_arm_rot.x = lerpf(0.0, -0.75, c)
			head_rot.x = -0.18 * c
			pt_rot.x = -0.35 * c
			pt_rot.z = 0.22 * c + vib * 2.0

		CombatEnums.UnitAnimState.SKILL_RECOVERY:
			var rem := 1.0 - ease(p, 0.35)
			r_arm_rot.x = lerpf(-0.18, 1.15, rem)
			r_arm_rot.y = 0.95 * rem
			l_arm_rot.x = -0.65 * rem
			pt_rot.z = -0.42 * rem

	left_leg_pivot.rotation = left_leg_pivot.rotation.lerp(l_leg_rot, blend)
	right_leg_pivot.rotation = right_leg_pivot.rotation.lerp(r_leg_rot, blend)
	if left_arm_pivot != null:
		left_arm_pivot.rotation = left_arm_pivot.rotation.lerp(l_arm_rot, blend)
	if right_arm_pivot != null:
		right_arm_pivot.rotation = right_arm_pivot.rotation.lerp(r_arm_rot, blend)
	if head_pivot != null:
		head_pivot.rotation = head_pivot.rotation.lerp(head_rot, blend)
	if ponytail_pivot != null:
		ponytail_pivot.rotation = ponytail_pivot.rotation.lerp(pt_rot, blend)
