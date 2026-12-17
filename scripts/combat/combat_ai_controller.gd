class_name CombatAIController
extends RefCounted
## Finite State Machine + Behavior Profile AI for both Player and Enemy Combat Units.
## States: IDLE, ACQUIRE_TARGET, MOVE, ATTACK, CAST_SKILL, PROTECT, DEFEATED
## Separates Intercept (Protective movement), Cover (Basic skill hook), and Taunt.

var unit: Node3D # CombatUnit
var state: CombatEnums.AIState = CombatEnums.AIState.IDLE
var current_target: Node3D = null
var protected_ally: Node3D = null
var protect_threat: Node3D = null

var _retarget_timer: float = 0.0
var _protect_lock_timer: float = 0.0
var _attack_cooldown: float = 0.0

func _init(owner_unit: Node3D) -> void:
	unit = owner_unit

func reset() -> void:
	state = CombatEnums.AIState.IDLE
	current_target = null
	protected_ally = null
	protect_threat = null
	_retarget_timer = 0.0
	_protect_lock_timer = 0.0
	_attack_cooldown = 0.25

func step(battle_delta: float, all_units: Array, focus_target: Node3D, config: BattleConfig) -> void:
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
	if _protect_lock_timer > 0.0:
		_protect_lock_timer -= battle_delta

	# Casting an EX Skill or executing a Normal Attack animation locks movement/retargeting
	if state == CombatEnums.AIState.CAST_SKILL or unit.is_casting_skill:
		return
	if unit.is_performing_normal_attack():
		MovementSystem.apply_idle_separation(unit, battle_delta, all_units, config)
		return

	var profile: BehaviorProfileData = unit.unit_data.behavior_profile
	var unit_size: float = config.battle_unit_size
	var attack_range_world: float = unit.get_effective_attack_range() * unit_size

	# 1. Protective Tank Evaluation (Intercept behavior - distinct from Cover & Taunt)
	if profile != null and profile.is_protector:
		var protect_invalid: bool = (
			not is_instance_valid(protected_ally)
			or not protected_ally.is_alive()
			or not is_instance_valid(protect_threat)
			or not protect_threat.is_alive()
		)
		if _protect_lock_timer <= 0.0 or protect_invalid:
			var threat_info := TargetingSystem.find_threatened_ally(unit, all_units, config)
			if not threat_info.is_empty():
				protected_ally = threat_info["ally"]
				protect_threat = threat_info["threat"]
				_protect_lock_timer = config.protect_retarget_cooldown
				state = CombatEnums.AIState.PROTECT
			else:
				protected_ally = null
				protect_threat = null

		if state == CombatEnums.AIState.PROTECT and is_instance_valid(protected_ally) and is_instance_valid(protect_threat):
			_step_protect(battle_delta, all_units, attack_range_world, config)
			return

	# 2. Acquire / Validate Target
	var need_target: bool = (
		current_target == null
		or not is_instance_valid(current_target)
		or not current_target.is_alive()
		or _retarget_timer <= 0.0
	)
	if need_target:
		state = CombatEnums.AIState.ACQUIRE_TARGET
		current_target = TargetingSystem.find_auto_target(unit, all_units, focus_target, config)
		_retarget_timer = profile.retarget_interval if profile else 0.6

	if current_target == null:
		state = CombatEnums.AIState.IDLE
		unit.anim_state = CombatEnums.UnitAnimState.IDLE
		MovementSystem.apply_idle_separation(unit, battle_delta, all_units, config)
		return

	# 3. Distance check: Move vs Attack
	# Ranged units finish their attack action first and only step back if heavily damaged.
	var dist := TargetingSystem.horizontal_distance(unit.global_position, current_target.global_position)
	var effective_reach: float = attack_range_world + config.unit_collision_radius * 0.9

	if dist > effective_reach:
		state = CombatEnums.AIState.MOVE
		unit.anim_state = CombatEnums.UnitAnimState.MOVE
		MovementSystem.move_unit_toward(unit, current_target.global_position, unit.get_effective_move_speed() * unit_size, battle_delta, all_units, config)
		return

	# Target is in attack range: always prioritize completing the attack action first
	if _attack_cooldown <= 0.0:
		state = CombatEnums.AIState.ATTACK
		MovementSystem.apply_idle_separation(unit, battle_delta, all_units, config)
		unit.face_position(current_target.global_position)
		if unit.perform_normal_attack(current_target):
			_attack_cooldown = 1.0 / maxf(0.1, unit.unit_data.attack_speed)
		return

	# Between attacks: ranged unit only retreats if it has taken significant damage AND enemy is too close
	var hp_ratio: float = unit.current_hp / maxf(1.0, unit.max_hp)
	if profile != null and profile.is_ranged and profile.can_kite and hp_ratio <= profile.retreat_hp_threshold:
		var kite_dist := attack_range_world * profile.kite_trigger_ratio
		if dist < kite_dist and _attack_cooldown > 0.2:
			state = CombatEnums.AIState.MOVE
			unit.anim_state = CombatEnums.UnitAnimState.MOVE
			var away: Vector3 = unit.global_position - current_target.global_position
			away.y = 0.0
			if away.length_squared() < 0.01:
				away = Vector3.LEFT if unit.faction == CombatEnums.Faction.PLAYER else Vector3.RIGHT
			var desired: Vector3 = unit.global_position + away.normalized() * unit_size
			MovementSystem.move_unit_toward(unit, desired, unit.get_effective_move_speed() * unit_size, battle_delta, all_units, config)
			return

	state = CombatEnums.AIState.ATTACK
	unit.anim_state = CombatEnums.UnitAnimState.IDLE
	MovementSystem.apply_idle_separation(unit, battle_delta, all_units, config)
	unit.face_position(current_target.global_position)

func _step_protect(battle_delta: float, all_units: Array, attack_range_world: float, config: BattleConfig) -> void:
	var unit_size: float = config.battle_unit_size
	current_target = protect_threat

	# Compute intercept point between threatened ally and enemy threat
	var ally_pos: Vector3 = protected_ally.global_position
	var threat_pos: Vector3 = protect_threat.global_position
	var ally_to_threat := Vector3(threat_pos.x - ally_pos.x, 0.0, threat_pos.z - ally_pos.z)
	var dist_ally_threat := ally_to_threat.length()
	var intercept_pos: Vector3
	if dist_ally_threat > 0.1:
		var intercept_offset := minf(dist_ally_threat * 0.55, config.protect_intercept_distance * unit_size)
		intercept_pos = ally_pos + (ally_to_threat / dist_ally_threat) * intercept_offset
	else:
		intercept_pos = threat_pos

	var dist_to_threat := TargetingSystem.horizontal_distance(unit.global_position, threat_pos)
	var dist_to_intercept := TargetingSystem.horizontal_distance(unit.global_position, intercept_pos)

	if dist_to_intercept > 0.65 and dist_to_threat > attack_range_world:
		unit.anim_state = CombatEnums.UnitAnimState.MOVE
		MovementSystem.move_unit_toward(unit, intercept_pos, unit.get_effective_move_speed() * unit_size, battle_delta, all_units, config)
	elif dist_to_threat <= attack_range_world + config.unit_collision_radius:
		MovementSystem.apply_idle_separation(unit, battle_delta, all_units, config)
		unit.face_position(threat_pos)
		if _attack_cooldown <= 0.0:
			if unit.perform_normal_attack(protect_threat):
				_attack_cooldown = 1.0 / maxf(0.1, unit.unit_data.attack_speed)
		else:
			unit.anim_state = CombatEnums.UnitAnimState.IDLE
	else:
		unit.anim_state = CombatEnums.UnitAnimState.MOVE
		MovementSystem.move_unit_toward(unit, threat_pos, unit.get_effective_move_speed() * unit_size, battle_delta, all_units, config)
