class_name CombatAIController
extends RefCounted
## Universal Combat AI (M2D-02) — ONE shared behavior for ALL Combat Units (zero class-specific AI!):
## 1. Advance (ordered slot entry stagger so Slot 1 leads)
## 2. Acquire Target (nearest alive opponent or player Focus Target)
## 3. Check Attack Range (with Anti-Jitter Hysteresis)
## 4. Move Toward Target (passing smoothly past allies)
## 5. Stop Within Attack Range
## 6. Perform Normal Attack
## 7. Re-evaluate Target
## 8. Resume Combat
##
## Class defines identity. CombatPosition defines initial placement. Attack Range defines movement.

var unit: Node2D # CombatUnit
var state: CombatEnums.AIState = CombatEnums.AIState.IDLE
var current_target: Node2D = null

var _entry_delay: float = 0.0
var _retarget_timer: float = 0.0
var _attack_cooldown: float = 0.0
var _in_attack_stance: bool = false ## Hysteresis latch to eliminate range-edge jitter

func _init(owner_unit: Node2D) -> void:
	unit = owner_unit

func reset(entry_delay_sec: float = 0.0) -> void:
	state = CombatEnums.AIState.ADVANCE if entry_delay_sec > 0.0 else CombatEnums.AIState.IDLE
	current_target = null
	_entry_delay = maxf(0.0, entry_delay_sec)
	_retarget_timer = 0.0
	_attack_cooldown = 0.20
	_in_attack_stance = false

func step(battle_delta: float, all_units: Array, focus_target: Node2D, config: BattleConfig) -> void:
	if not unit.is_alive():
		state = CombatEnums.AIState.DEFEATED
		current_target = null
		return

	if battle_delta <= 0.0:
		return

	if _attack_cooldown > 0.0:
		_attack_cooldown -= battle_delta
	if _retarget_timer > 0.0:
		_retarget_timer -= battle_delta

	# Casting EX Skill, Boss Skill, or executing Normal Attack animation locks movement/retargeting
	if state == CombatEnums.AIState.CAST_SKILL or unit.is_casting_skill or unit.is_performing_boss_skill():
		return
	if unit.is_performing_normal_attack():
		return

	# Ordered Party Slot stagger (Slot 1 advances immediately, Slot 2..4 follow cleanly)
	if _entry_delay > 0.0:
		_entry_delay -= battle_delta
		state = CombatEnums.AIState.IDLE
		unit.anim_state = CombatEnums.UnitAnimState.IDLE
		return

	# T03-05 MK10 Supply Drop Pickup: assigned ally temporarily moves to pick up ground supply, then resumes Combat!
	var can_move_pre: bool = unit.behavior_movement_enabled if ("behavior_movement_enabled" in unit) else true
	if can_move_pre and unit.battle_manager != null and unit.battle_manager.has_method("get_assigned_supply_drop"):
		var supply: Node2D = unit.battle_manager.get_assigned_supply_drop(unit)
		if supply != null and is_instance_valid(supply):
			state = CombatEnums.AIState.MOVE
			_in_attack_stance = false
			unit.anim_state = CombatEnums.UnitAnimState.RUN
			unit.set_facing_toward_x(supply.global_position.x)
			MovementSystem.move_unit_toward(
				unit,
				supply.global_position,
				unit.get_effective_move_speed() * config.battle_unit_pixels,
				battle_delta,
				all_units,
				config
			)
			return

	# 1. Acquire / Re-evaluate Target (Universal nearest opponent OR T03-05 MK09 Provoke Override)
	var active_provoker: Node2D = unit.status_manager.get_active_provoker() if unit.status_manager != null else null
	var need_target: bool = (
		current_target == null
		or not is_instance_valid(current_target)
		or not current_target.is_alive()
		or _retarget_timer <= 0.0
		or (active_provoker != null and current_target != active_provoker)
	)
	if need_target:
		state = CombatEnums.AIState.ACQUIRE_TARGET
		var next_t := TargetingSystem.find_universal_target(unit, all_units, focus_target, config)
		if next_t != current_target:
			_in_attack_stance = false
		current_target = next_t
		_retarget_timer = 0.55

	if current_target == null:
		state = CombatEnums.AIState.IDLE
		unit.anim_state = CombatEnums.UnitAnimState.IDLE
		MovementSystem.apply_idle_separation(unit, battle_delta, all_units, config)
		return

	# 2. Range Check with Anti-Jitter Hysteresis
	var u_px: float = config.battle_unit_pixels
	var base_range_px: float = unit.get_effective_attack_range() * u_px + config.unit_collision_radius * 0.9
	var hyst: float = config.range_stop_hysteresis
	var enter_range_px: float = base_range_px * (1.0 - hyst * 0.5)
	var exit_range_px: float = base_range_px * (1.0 + hyst)

	var dist: float = TargetingSystem.dist_2d(unit.global_position, current_target.global_position)

	if _in_attack_stance:
		if dist > exit_range_px:
			_in_attack_stance = false
	else:
		if dist <= enter_range_px:
			_in_attack_stance = true

	# 3. Move Toward Target OR Stop & Attack (respects T03-04 Enemy Behavior Override!)
	var can_move: bool = unit.behavior_movement_enabled if ("behavior_movement_enabled" in unit) else true
	var can_atk: bool = unit.behavior_normal_attack_enabled if ("behavior_normal_attack_enabled" in unit) else true
	if not can_move and not can_atk:
		state = CombatEnums.AIState.IDLE
		unit.anim_state = CombatEnums.UnitAnimState.IDLE
		return
	if not _in_attack_stance:
		if can_move:
			state = CombatEnums.AIState.MOVE
			unit.anim_state = CombatEnums.UnitAnimState.RUN
			unit.set_facing_toward_x(current_target.global_position.x)
			MovementSystem.move_unit_toward(
				unit,
				current_target.global_position,
				unit.get_effective_move_speed() * u_px,
				battle_delta,
				all_units,
				config
			)
		else:
			state = CombatEnums.AIState.IDLE
			unit.anim_state = CombatEnums.UnitAnimState.IDLE
	else:
		state = CombatEnums.AIState.ATTACK
		unit.set_facing_toward_x(current_target.global_position.x)
		if can_move:
			MovementSystem.apply_idle_separation(unit, battle_delta, all_units, config)
		if can_atk and _attack_cooldown <= 0.0:
			if unit.perform_normal_attack(current_target):
				_attack_cooldown = 1.0 / maxf(0.1, unit.unit_data.attack_speed)
		else:
			unit.anim_state = CombatEnums.UnitAnimState.IDLE
