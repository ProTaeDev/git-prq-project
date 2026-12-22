class_name BossSkillController
extends RefCounted
## Boss Conditional Skill Rotation & Telegraph Controller (T03-01 — Blue Archive style).
## - Lifecycle: READY -> TELEGRAPH / CASTING -> EXECUTION -> RECOVERY
## - Deterministic Conditional Rotation (NO random primary behavior):
##   Supports Rotation, HP Threshold (guaranteed non-repeating), and Timer (one-shot or repeating),
##   with Priority-based Conditional interruption that resumes the original Rotation afterward.
## - Exact Telegraph-to-Damage parity across Circle, Line, Multi Circle, and Full Battlefield (NO Max Targets cap!).
## - Does NOT consume Shared Player Cost.

var boss_unit: Node2D # CombatUnit
var battle_manager: BattleManager
var enabled: bool = true

var state: CombatEnums.BossSkillState = CombatEnums.BossSkillState.READY
var active_skill: BossSkillData = null
var active_telegraph: Dictionary = {}

var _state_timer: float = 0.0
var _combat_elapsed: float = 0.0
var _normal_attacks_since_skill: int = 0
var _rotation_cursor: int = 0
var _triggered_once_ids: Dictionary = {} ## Prevents duplicate HP Threshold / one-shot Timer triggers
var _timer_next_due: Dictionary = {}     ## skill_id -> next trigger timestamp

func setup(p_boss: Node2D, p_bm: BattleManager) -> void:
	boss_unit = p_boss
	battle_manager = p_bm
	reset()

func reset() -> void:
	state = CombatEnums.BossSkillState.READY
	active_skill = null
	active_telegraph.clear()
	_state_timer = 0.0
	_combat_elapsed = 0.0
	_normal_attacks_since_skill = 0
	_rotation_cursor = 0
	_triggered_once_ids.clear()
	_timer_next_due.clear()
	if boss_unit != null and boss_unit.unit_data != null:
		for sk in boss_unit.unit_data.boss_skills:
			if sk != null and sk.enabled and sk.trigger_type == CombatEnums.BossTriggerType.TIMER:
				_timer_next_due[sk.skill_id] = maxf(0.5, sk.trigger_value)

func is_busy() -> bool:
	return state != CombatEnums.BossSkillState.READY

func notify_normal_attack_completed() -> void:
	_normal_attacks_since_skill += 1

func cancel_active(interrupted: bool = false) -> void:
	if active_skill != null:
		var sk := active_skill
		active_skill = null
		active_telegraph.clear()
		state = CombatEnums.BossSkillState.READY
		_state_timer = 0.0
		CombatEvents.boss_skill_cancelled.emit(boss_unit, sk, interrupted)

func try_interrupt() -> bool:
	if state == CombatEnums.BossSkillState.TELEGRAPH and active_skill != null and active_skill.interruptible:
		cancel_active(true)
		return true
	return false

func step(battle_delta: float, all_units: Array, config: BattleConfig) -> void:
	if not enabled or boss_unit == null or not is_instance_valid(boss_unit) or not boss_unit.is_alive():
		if active_skill != null:
			cancel_active(false)
		return
	if boss_unit.unit_data == null or boss_unit.unit_data.boss_skills.is_empty():
		return
	if battle_delta <= 0.0:
		return

	_combat_elapsed += battle_delta

	match state:
		CombatEnums.BossSkillState.READY:
			if boss_unit.is_performing_normal_attack():
				return
			var next_sk: BossSkillData = _select_next_skill(all_units)
			if next_sk != null:
				_begin_telegraph(next_sk, all_units, config)

		CombatEnums.BossSkillState.TELEGRAPH:
			_state_timer += battle_delta
			var dur: float = maxf(0.1, active_skill.cast_time)
			var prog: float = clampf(_state_timer / dur, 0.0, 1.0)
			active_telegraph["progress"] = prog
			boss_unit.anim_state = CombatEnums.UnitAnimState.SKILL_CAST
			CombatEvents.boss_skill_telegraph_updated.emit(boss_unit, active_telegraph)
			if _state_timer >= dur:
				_execute_active_skill(all_units, config)

		CombatEnums.BossSkillState.RECOVERY:
			_state_timer += battle_delta
			boss_unit.anim_state = CombatEnums.UnitAnimState.SKILL_RECOVERY
			if _state_timer >= maxf(0.05, active_skill.recovery_time):
				active_skill = null
				active_telegraph.clear()
				state = CombatEnums.BossSkillState.READY
				_state_timer = 0.0
				boss_unit.anim_state = CombatEnums.UnitAnimState.IDLE

func _select_next_skill(all_units: Array) -> BossSkillData:
	var opponents := TargetingSystem.get_opponents(boss_unit, all_units)
	if opponents.is_empty():
		return null

	var hp_ratio: float = boss_unit.current_hp / maxf(1.0, boss_unit.max_hp)

	# 1) Check Conditional Skills first (HP Threshold & Timer) ordered by highest Priority!
	var ready_cond: Array[BossSkillData] = []
	for sk in boss_unit.unit_data.boss_skills:
		if sk == null or not sk.enabled:
			continue
		if sk.trigger_type == CombatEnums.BossTriggerType.HP_THRESHOLD:
			if not _triggered_once_ids.has(sk.skill_id) and hp_ratio <= sk.trigger_value + 0.0001:
				ready_cond.append(sk)
		elif sk.trigger_type == CombatEnums.BossTriggerType.TIMER:
			if not sk.repeat_condition and _triggered_once_ids.has(sk.skill_id):
				continue
			var due: float = float(_timer_next_due.get(sk.skill_id, maxf(0.5, sk.trigger_value)))
			if _combat_elapsed >= due:
				ready_cond.append(sk)

	if not ready_cond.is_empty():
		ready_cond.sort_custom(func(a: BossSkillData, b: BossSkillData) -> bool:
			if a.priority != b.priority:
				return a.priority > b.priority
			return a.rotation_order < b.rotation_order
		)
		var chosen_c: BossSkillData = ready_cond[0]
		if chosen_c.trigger_type == CombatEnums.BossTriggerType.HP_THRESHOLD or not chosen_c.repeat_condition:
			_triggered_once_ids[chosen_c.skill_id] = true
		if chosen_c.trigger_type == CombatEnums.BossTriggerType.TIMER and chosen_c.repeat_condition:
			_timer_next_due[chosen_c.skill_id] = _combat_elapsed + maxf(1.0, chosen_c.trigger_value)
		return chosen_c

	# 2) Deterministic Repeating Rotation Skills (preserves Rotation Cursor across Conditional interruptions!)
	var rot_skills: Array[BossSkillData] = []
	for sk in boss_unit.unit_data.boss_skills:
		if sk != null and sk.enabled and sk.trigger_type == CombatEnums.BossTriggerType.ROTATION:
			rot_skills.append(sk)
	if rot_skills.is_empty():
		return null
	rot_skills.sort_custom(func(a: BossSkillData, b: BossSkillData) -> bool:
		return a.rotation_order < b.rotation_order
	)
	var idx: int = _rotation_cursor % rot_skills.size()
	var cand: BossSkillData = rot_skills[idx]
	if _normal_attacks_since_skill >= cand.normal_attacks_before:
		_rotation_cursor = (idx + 1) % rot_skills.size()
		_normal_attacks_since_skill = 0
		return cand

	return null

func _begin_telegraph(sk: BossSkillData, all_units: Array, config: BattleConfig) -> void:
	active_skill = sk
	state = CombatEnums.BossSkillState.TELEGRAPH
	_state_timer = 0.0
	boss_unit.cancel_normal_attack()
	boss_unit.anim_state = CombatEnums.UnitAnimState.SKILL_CAST

	var u_px: float = config.battle_unit_pixels if config != null else 95.0
	var opponents := TargetingSystem.get_opponents(boss_unit, all_units)
	var origin: Vector2 = boss_unit.global_position
	var primary_opp: Node2D = _pick_primary_opponent(sk.target_selection, opponents)
	var dir := Vector2.LEFT if boss_unit.faction == CombatEnums.Faction.ENEMY else Vector2.RIGHT
	if primary_opp != null:
		var gv := TargetingSystem.to_ground_vec(primary_opp.global_position - origin, config)
		if gv.length_squared() > 1.0:
			dir = gv.normalized()

	var circle_centers: Array[Vector2] = []
	var circle_center: Vector2 = origin
	match sk.attack_area_type:
		CombatEnums.BossAreaType.CIRCLE:
			circle_center = origin if sk.target_selection == CombatEnums.BossTargetPolicy.SELF_AROUND else (primary_opp.global_position if primary_opp != null else origin)
		CombatEnums.BossAreaType.MULTI_CIRCLE:
			var sorted_opps: Array = opponents.duplicate()
			# Backline Priority sorts furthest-left Player units first (mid & backline!)
			sorted_opps.sort_custom(func(a: Node2D, b: Node2D) -> bool:
				if sk.target_selection == CombatEnums.BossTargetPolicy.BACKLINE_PRIORITY:
					return a.global_position.x < b.global_position.x
				return a.global_position.distance_to(origin) < b.global_position.distance_to(origin)
			)
			for i in range(mini(sk.multi_circle_count, sorted_opps.size())):
				circle_centers.append((sorted_opps[i] as Node2D).global_position)
			if circle_centers.is_empty():
				circle_centers.append(origin + Vector2(-180.0, 0.0))

	active_telegraph = {
		"boss": boss_unit,
		"skill_id": sk.skill_id,
		"skill_name": sk.skill_name,
		"area_type": sk.attack_area_type,
		"origin": origin,
		"center": circle_center,
		"direction": dir,
		"radius_px": sk.attack_area_size * u_px,
		"length_px": sk.attack_area_size * u_px,
		"width_px": sk.attack_area_width * u_px,
		"circle_centers": circle_centers,
		"arena_rect": Rect2(
			config.arena_min_x if config != null else -540.0,
			config.arena_min_y if config != null else 260.0,
			(config.arena_max_x - config.arena_min_x) if config != null else 1080.0,
			(config.arena_max_y - config.arena_min_y) if config != null else 280.0
		),
		"cast_time": sk.cast_time,
		"progress": 0.0,
		"interruptible": sk.interruptible,
	}
	CombatEvents.boss_skill_telegraph_started.emit(boss_unit, active_telegraph)

func _pick_primary_opponent(policy: CombatEnums.BossTargetPolicy, opponents: Array) -> Node2D:
	if opponents.is_empty():
		return null
	var origin: Vector2 = boss_unit.global_position
	var chosen: Node2D = opponents[0]
	match policy:
		CombatEnums.BossTargetPolicy.BACKLINE_PRIORITY:
			var min_x: float = INF
			for o in opponents:
				var o2: Node2D = o
				if o2.global_position.x < min_x:
					min_x = o2.global_position.x
					chosen = o2
		_:
			var best_d: float = INF
			for o in opponents:
				var o2: Node2D = o
				var d := origin.distance_to(o2.global_position)
				if d < best_d:
					best_d = d
					chosen = o2
	return chosen

## Evaluates exact targets inside the frozen Telegraph Area (NO Max Targets cap, zero duplicate hits!).
func collect_targets_in_telegraph(telegraph: Dictionary, all_units: Array, config: BattleConfig) -> Array:
	var hits: Array = []
	var seen: Dictionary = {}
	var area_type: CombatEnums.BossAreaType = int(telegraph.get("area_type", 0)) as CombatEnums.BossAreaType
	var origin: Vector2 = telegraph.get("origin", Vector2.ZERO)
	var center: Vector2 = telegraph.get("center", origin)
	var dir: Vector2 = telegraph.get("direction", Vector2.LEFT)
	var radius_px: float = float(telegraph.get("radius_px", 180.0))
	var length_px: float = float(telegraph.get("length_px", 400.0))
	var half_w_px: float = float(telegraph.get("width_px", 100.0)) * 0.5
	var centers: Array = telegraph.get("circle_centers", [])

	for u in all_units:
		if u == null or not is_instance_valid(u) or not u.is_alive() or u.faction == boss_unit.faction:
			continue
		var uid: int = u.get_instance_id()
		if seen.has(uid):
			continue
		var u2d: Node2D = u
		var ur: float = float(u.get_collision_radius()) if u.has_method("get_collision_radius") else 32.0
		var inside := false

		match area_type:
			CombatEnums.BossAreaType.CIRCLE:
				inside = TargetingSystem.ground_dist(center, u2d.global_position, config) <= radius_px + ur
			CombatEnums.BossAreaType.LINE:
				var to_u := TargetingSystem.to_ground_vec(u2d.global_position - origin, config)
				var along: float = to_u.dot(dir)
				var perp: float = absf(to_u.cross(dir))
				inside = (along >= -ur * 0.5 and along <= length_px + ur and perp <= half_w_px + ur)
			CombatEnums.BossAreaType.MULTI_CIRCLE:
				for c_pt in centers:
					if TargetingSystem.ground_dist(c_pt as Vector2, u2d.global_position, config) <= radius_px + ur:
						inside = true
						break
			CombatEnums.BossAreaType.FULL_BATTLEFIELD:
				inside = true

		if inside:
			seen[uid] = true
			hits.append(u2d)

	return hits

func _execute_active_skill(all_units: Array, config: BattleConfig) -> void:
	state = CombatEnums.BossSkillState.EXECUTION
	var sk := active_skill
	var hit_units := collect_targets_in_telegraph(active_telegraph, all_units, config)
	var total_dmg: float = 0.0
	var eff_atk: float = boss_unit.get_effective_atk()

	for target in hit_units:
		if not is_instance_valid(target) or not target.is_alive():
			continue
		var dmg_mod: float = target.status_manager.get_incoming_damage_multiplier()
		var res: DamageCalculator.DamageResult = battle_manager.damage_calculator.calculate(
			eff_atk,
			sk.damage_multiplier,
			sk.attack_type,
			target.unit_data.defense_type,
			dmg_mod
		)
		total_dmg += res.final_damage
		CombatEvents.hit_landed.emit(boss_unit, target, target.global_position + Vector2(0.0, -52.0), sk.attack_type, true)
		target.apply_damage(boss_unit, res.final_damage, res.type_multiplier, sk.attack_type, true)

	CombatEvents.boss_skill_executed.emit(boss_unit, sk, hit_units, total_dmg)
	active_telegraph.clear()
	state = CombatEnums.BossSkillState.RECOVERY
	_state_timer = 0.0
