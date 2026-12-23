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

# Damage-Weighted Pressure Retreat state (Option A: Ranged units >= 2.5 range; Guardians/Melee never retreat)
var _ai_clock: float = 0.0
var _recent_hp_hits: Array[Dictionary] = [] ## [{ "time": float, "ratio": float }]
var _retreat_pending: bool = false
var _retreat_active: bool = false
var _retreat_timer: float = 0.0
var _retreat_cooldown: float = 0.0
var _retreat_goal: Vector2 = Vector2.ZERO

func _init(owner_unit: Node2D) -> void:
	unit = owner_unit

func reset(entry_delay_sec: float = 0.0) -> void:
	state = CombatEnums.AIState.ADVANCE if entry_delay_sec > 0.0 else CombatEnums.AIState.IDLE
	current_target = null
	_entry_delay = maxf(0.0, entry_delay_sec)
	_retarget_timer = 0.0
	_attack_cooldown = 0.20
	_in_attack_stance = false
	_ai_clock = 0.0
	_recent_hp_hits.clear()
	_retreat_pending = false
	_retreat_active = false
	_retreat_timer = 0.0
	_retreat_cooldown = 0.0
	_retreat_goal = Vector2.ZERO

func is_retreating() -> bool:
	return _retreat_active

func can_unit_retreat(config: BattleConfig) -> bool:
	if config == null or not config.retreat_enabled or unit == null or unit.unit_data == null:
		return false
	if "behavior_movement_enabled" in unit and not bool(unit.behavior_movement_enabled):
		return false
	# Option A: Guardians and Melee Frontline NEVER auto-retreat; only Ranged / Middle-Back (range >= 2.5)
	if unit.unit_data.unit_class == CombatEnums.UnitClass.GUARDIAN or unit.unit_data.unit_class == CombatEnums.UnitClass.BOSS:
		return false
	return unit.get_effective_attack_range() >= config.retreat_min_attack_range

## Records ONLY real post-shield HP damage into the rolling pressure window.
## - Shielded hits (hp_damage == 0) NEVER reach this method.
## - Condition A (Swarm / Burst HP Drop >= 20% in 3s) counts ALL real HP loss so Slime swarms eating 20%+ HP trigger retreat!
## - Single/few light chip hits (< 4% each, total < 20%) still NEVER trigger retreat!
## - Condition B (Heavy Multi-Hit) counts ONLY heavy hits >= 5% Max HP (ignoring light chip hits < 4%).
func record_hp_damage_taken(hp_damage: float, unit_max_hp: float, config: BattleConfig) -> void:
	if hp_damage <= 0.0 or unit_max_hp <= 0.0 or not can_unit_retreat(config):
		return
	var loss_ratio: float = hp_damage / unit_max_hp
	_recent_hp_hits.append({ "time": _ai_clock, "ratio": loss_ratio })
	_prune_damage_window(config.retreat_window_sec)
	if _retreat_active or _retreat_cooldown > 0.0:
		return
	var total_loss: float = 0.0
	var heavy_hits: int = 0
	for h in _recent_hp_hits:
		var r: float = float(h["ratio"])
		total_loss += r
		if r >= config.retreat_heavy_hit_ratio and r >= config.retreat_chip_ignore_ratio:
			heavy_hits += 1
	var burst_or_swarm_trigger: bool = total_loss >= config.retreat_burst_hp_loss_ratio
	var multi_trigger: bool = (heavy_hits >= config.retreat_heavy_hit_count and total_loss >= config.retreat_multi_hit_hp_loss_ratio)
	if burst_or_swarm_trigger or multi_trigger:
		# Queue retreat: Action Completion Guard waits until current attack/skill finishes!
		_retreat_pending = true

func _prune_damage_window(window_sec: float) -> void:
	var cutoff: float = _ai_clock - maxf(0.5, window_sec)
	while not _recent_hp_hits.is_empty() and float(_recent_hp_hits[0]["time"]) < cutoff:
		_recent_hp_hits.remove_at(0)

func _begin_retreat(all_units: Array, config: BattleConfig) -> void:
	_retreat_pending = false
	_retreat_active = true
	_retreat_timer = maxf(0.25, config.retreat_max_duration_sec)
	_retreat_cooldown = maxf(1.0, config.retreat_cooldown_sec)
	_recent_hp_hits.clear()
	_in_attack_stance = false

	# Compute threat centroid of nearby enemies (within 3.0 Battle Units) so we retreat away from the SWARM pack, not into it!
	var opponents := TargetingSystem.get_opponents(unit, all_units)
	var u_px: float = config.battle_unit_pixels
	var threat_sum := Vector2.ZERO
	var threat_count: int = 0
	var nearest_opp: Node2D = null
	var min_d: float = INF
	for opp in opponents:
		var o2d: Node2D = opp
		var d: float = TargetingSystem.dist_2d(unit.global_position, o2d.global_position)
		if d < min_d:
			min_d = d
			nearest_opp = o2d
		if d <= u_px * 3.0:
			threat_sum += o2d.global_position
			threat_count += 1

	var threat_center: Vector2 = (threat_sum / float(threat_count)) if threat_count > 0 else (nearest_opp.global_position if nearest_opp != null else unit.global_position + Vector2(120.0, 0.0))
	var retreat_dir_x: float = -1.0 if unit.faction == CombatEnums.Faction.PLAYER else 1.0
	var away_y: float = 0.0
	if nearest_opp != null:
		var dx: float = unit.global_position.x - threat_center.x
		if absf(dx) > 18.0:
			retreat_dir_x = 1.0 if dx > 0.0 else -1.0
		var dy: float = unit.global_position.y - threat_center.y
		away_y = (1.0 if dy >= 0.0 else -1.0) * 65.0

	var desired_dist: float = config.retreat_distance_units * u_px
	# Cap retreat so we don't run further than our own attack_range from the nearest enemy!
	if nearest_opp != null:
		var max_useful_dist: float = maxf(60.0, unit.get_effective_attack_range() * u_px * 0.90 - min_d)
		desired_dist = minf(desired_dist, maxf(90.0, max_useful_dist))

	var wall_margin: float = 70.0
	var near_left_wall: bool = (retreat_dir_x < 0.0 and unit.global_position.x <= config.arena_min_x + wall_margin)
	var near_right_wall: bool = (retreat_dir_x > 0.0 and unit.global_position.x >= config.arena_max_x - wall_margin)

	if near_left_wall or near_right_wall:
		# Corner / Wall Guard: slide vertically on Y away from threat instead of grinding against wall!
		var mid_y: float = (config.arena_min_y + config.arena_max_y) * 0.5
		var slide_dir: float = -1.0 if unit.global_position.y > mid_y else 1.0
		if nearest_opp != null and absf(unit.global_position.y - nearest_opp.global_position.y) > 12.0:
			slide_dir = 1.0 if unit.global_position.y > nearest_opp.global_position.y else -1.0
		_retreat_goal = Vector2(
			unit.global_position.x,
			clampf(unit.global_position.y + slide_dir * 120.0, config.arena_min_y + 18.0, config.arena_max_y - 18.0)
		)
	else:
		_retreat_goal = Vector2(
			clampf(unit.global_position.x + retreat_dir_x * desired_dist, config.arena_min_x + 36.0, config.arena_max_x - 36.0),
			clampf(unit.global_position.y + away_y, config.arena_min_y + 18.0, config.arena_max_y - 18.0)
		)

func step(battle_delta: float, all_units: Array, focus_target: Node2D, config: BattleConfig) -> void:
	if not unit.is_alive():
		state = CombatEnums.AIState.DEFEATED
		current_target = null
		return

	if battle_delta <= 0.0:
		return

	_ai_clock += battle_delta
	if _attack_cooldown > 0.0:
		_attack_cooldown -= battle_delta
	if _retarget_timer > 0.0:
		_retarget_timer -= battle_delta
	if _retreat_cooldown > 0.0:
		_retreat_cooldown = maxf(0.0, _retreat_cooldown - battle_delta)

	# Casting EX Skill, Boss Skill, or executing Normal Attack animation locks movement/retargeting
	# (Action Completion Guard: pending retreat waits cleanly until current action finishes!)
	if state == CombatEnums.AIState.CAST_SKILL or unit.is_casting_skill or unit.is_performing_boss_skill():
		return
	if unit.is_performing_normal_attack():
		return

	# Execute Damage-Weighted Pressure Retreat once current action has completed!
	if _retreat_pending and can_unit_retreat(config):
		_begin_retreat(all_units, config)

	if _retreat_active:
		_retreat_timer -= battle_delta
		state = CombatEnums.AIState.RETREAT
		unit.anim_state = CombatEnums.UnitAnimState.RUN
		unit.set_facing_toward_x(_retreat_goal.x)
		MovementSystem.move_unit_toward(
			unit,
			_retreat_goal,
			unit.get_effective_move_speed() * config.battle_unit_pixels * 1.15,
			battle_delta,
			all_units,
			config
		)
		if _retreat_timer <= 0.0 or unit.global_position.distance_to(_retreat_goal) <= 18.0:
			_retreat_active = false
			state = CombatEnums.AIState.ACQUIRE_TARGET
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
