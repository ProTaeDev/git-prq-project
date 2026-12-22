class_name SkillEngine
extends RefCounted
## 5-Stage Skill Execution Pipeline (Preserved from M03B, adapted cleanly to 2D Vector2):
## 1. Preparation / Casting -> 2. Execution -> 3. Impact / Effect -> 4. Recovery -> 5. Return to Auto Combat

enum CastStage {
	PREPARATION,
	RECOVERY,
}

class ActiveSkillCast:
	var caster: Node
	var skill: SkillData
	var target_unit: Node
	var target_pos: Vector2
	var direction: Vector2
	var stage: CastStage = CastStage.PREPARATION
	var elapsed: float = 0.0
	var duration: float = 0.5

class PendingSkillImpact:
	var caster: Node
	var skill: SkillData
	var target_unit: Node
	var target_pos: Vector2
	var direction: Vector2
	var remaining_time: float

var battle_manager: Node
var damage_calculator: DamageCalculator
var config: BattleConfig

var _active_casts: Array[ActiveSkillCast] = []
var _pending_impacts: Array[PendingSkillImpact] = []
var _internal_cooldowns: Dictionary = {}

func _init(p_battle_manager: Node, p_damage_calculator: DamageCalculator, p_config: BattleConfig) -> void:
	battle_manager = p_battle_manager
	damage_calculator = p_damage_calculator
	config = p_config

func reset() -> void:
	for c in _active_casts:
		if is_instance_valid(c.caster) and c.caster.has_method("end_skill_cast"):
			c.caster.end_skill_cast()
	_active_casts.clear()
	_pending_impacts.clear()
	_internal_cooldowns.clear()

func clear_pending_enemy_impacts() -> void:
	_pending_impacts.clear()

func is_unit_casting(unit: Node) -> bool:
	if unit == null:
		return false
	for c in _active_casts:
		if c.caster == unit:
			return true
	return false

func cancel_casts_for_unit(unit: Node) -> void:
	for i in range(_active_casts.size() - 1, -1, -1):
		var c: ActiveSkillCast = _active_casts[i]
		if c.caster == unit:
			_active_casts.remove_at(i)
			if is_instance_valid(unit) and unit.has_method("end_skill_cast"):
				unit.end_skill_cast()
			CombatEvents.skill_cast_cancelled.emit(unit, c.skill)

func step(battle_delta: float) -> void:
	if battle_delta <= 0.0:
		return

	var expired_keys: Array[String] = []
	for k in _internal_cooldowns.keys():
		_internal_cooldowns[k] = float(_internal_cooldowns[k]) - battle_delta
		if float(_internal_cooldowns[k]) <= 0.0:
			expired_keys.append(k)
	for k in expired_keys:
		_internal_cooldowns.erase(k)

	for i in range(_active_casts.size() - 1, -1, -1):
		var c: ActiveSkillCast = _active_casts[i]
		if not is_instance_valid(c.caster) or not c.caster.is_alive():
			_active_casts.remove_at(i)
			if is_instance_valid(c.caster) and c.caster.has_method("end_skill_cast"):
				c.caster.end_skill_cast()
			CombatEvents.skill_cast_cancelled.emit(c.caster, c.skill)
			continue

		c.elapsed += battle_delta
		var progress := clampf(c.elapsed / maxf(0.01, c.duration), 0.0, 1.0)

		if c.stage == CastStage.PREPARATION:
			if c.caster.has_method("update_skill_cast_progress"):
				c.caster.update_skill_cast_progress(progress, false)
			if c.elapsed >= c.duration:
				_execute_prepared_skill(c)
				c.stage = CastStage.RECOVERY
				c.elapsed = 0.0
				c.duration = maxf(0.05, c.skill.recovery_time)
				if c.caster.has_method("update_skill_cast_progress"):
					c.caster.update_skill_cast_progress(1.0, true)
		elif c.stage == CastStage.RECOVERY:
			if c.caster.has_method("update_skill_cast_progress"):
				c.caster.update_skill_cast_progress(progress, true)
			if c.elapsed >= c.duration:
				_active_casts.remove_at(i)
				if c.caster.has_method("end_skill_cast"):
					c.caster.end_skill_cast()

	for i in range(_pending_impacts.size() - 1, -1, -1):
		var p: PendingSkillImpact = _pending_impacts[i]
		p.remaining_time -= battle_delta
		if p.remaining_time <= 0.0:
			_pending_impacts.remove_at(i)
			if is_instance_valid(p.caster):
				var valid_target: Node = p.target_unit if is_instance_valid(p.target_unit) else null
				_apply_skill_payload(p.caster, p.skill, valid_target, p.target_pos, p.direction)

func execute_ex_skill(caster: Node, skill: SkillData, validation: Dictionary) -> bool:
	if caster == null or skill == null or not caster.is_alive():
		return false
	if is_unit_casting(caster):
		return false

	var target_pos: Vector2 = validation.get("resolved_pos", Vector2.ZERO)
	var target_unit: Node = validation.get("resolved_unit", null)
	var direction: Vector2 = validation.get("direction", Vector2.RIGHT)

	var prep_time: float = maxf(0.05, skill.preparation_time)
	var cast := ActiveSkillCast.new()
	cast.caster = caster
	cast.skill = skill
	cast.target_unit = target_unit
	cast.target_pos = target_pos
	cast.direction = direction
	cast.stage = CastStage.PREPARATION
	cast.elapsed = 0.0
	cast.duration = prep_time
	_active_casts.append(cast)

	if caster.has_method("begin_skill_cast"):
		caster.begin_skill_cast(skill, prep_time)

	CombatEvents.skill_cast_started.emit(caster, skill, prep_time)
	return true

func _execute_prepared_skill(c: ActiveSkillCast) -> void:
	var valid_target: Node = c.target_unit if is_instance_valid(c.target_unit) and c.target_unit.is_alive() else null
	var resolved_pos: Vector2 = c.target_pos
	if valid_target is Node2D:
		resolved_pos = (valid_target as Node2D).global_position

	CombatEvents.skill_cast.emit(c.caster, c.skill, resolved_pos, valid_target)

	if c.skill.projectile_speed > 0.0 and c.caster is Node2D:
		var start_pos: Vector2 = (c.caster as Node2D).global_position + Vector2(0.0, -34.0)
		var end_pos: Vector2 = resolved_pos + Vector2(0.0, -34.0)
		var speed_px: float = c.skill.projectile_speed * config.battle_unit_pixels
		var travel_time: float = clampf(start_pos.distance_to(end_pos) / maxf(40.0, speed_px), 0.08, 0.80)

		CombatEvents.projectile_launched.emit(c.caster, valid_target, start_pos, end_pos, c.skill.accent_color, speed_px, true)

		var pending := PendingSkillImpact.new()
		pending.caster = c.caster
		pending.skill = c.skill
		pending.target_unit = valid_target
		pending.target_pos = resolved_pos
		pending.direction = c.direction
		pending.remaining_time = travel_time
		_pending_impacts.append(pending)
	elif c.skill.impact_delay > 0.0:
		var pending := PendingSkillImpact.new()
		pending.caster = c.caster
		pending.skill = c.skill
		pending.target_unit = valid_target
		pending.target_pos = resolved_pos
		pending.direction = c.direction
		pending.remaining_time = c.skill.impact_delay
		_pending_impacts.append(pending)
	else:
		_apply_skill_payload(c.caster, c.skill, valid_target, resolved_pos, c.direction)

func _apply_skill_payload(caster: Node, skill: SkillData, target_unit: Node, target_pos: Vector2, direction: Vector2) -> void:
	if caster == null or skill == null:
		return

	var caster_atk: float = caster.get_effective_atk() if caster.has_method("get_effective_atk") else caster.unit_data.atk
	var atk_type: CombatEnums.AttackType = skill.attack_type if skill.attack_type != CombatEnums.AttackType.NONE else caster.unit_data.attack_type
	var affected_units := _resolve_impact_targets(caster, skill, target_unit, target_pos, direction)

	# T03-05 MK09: AoE Provoke — overrides target of ALL alive opponents inside radius (NO Max Targets cap!)
	if skill.provoke_radius > 0.0 and caster is Node2D and battle_manager != null:
		var caster_pos: Vector2 = (caster as Node2D).global_position
		var p_rad_px: float = skill.provoke_radius * config.battle_unit_pixels
		var prov_eff := StatusEffectData.new()
		prov_eff.effect_id = "%s_provoke" % skill.skill_id
		prov_eff.display_name = "Provoked"
		prov_eff.effect_type = CombatEnums.StatusEffectType.PROVOKE
		prov_eff.duration = maxf(0.5, skill.provoke_duration)
		prov_eff.magnitude = 1.0
		prov_eff.stack_policy = CombatEnums.StackPolicy.REFRESH_DURATION
		for u in battle_manager.get_all_combat_units():
			if u == null or not is_instance_valid(u) or not u.is_alive() or u.faction == caster.faction:
				continue
			if not skill.provoke_affects_boss and u.unit_data != null and u.unit_data.enemy_tier == CombatEnums.EnemyTier.BOSS:
				continue
			if TargetingSystem.ground_dist(caster_pos, (u as Node2D).global_position, config) <= p_rad_px + config.unit_collision_radius:
				u.status_manager.apply_effect(prov_eff, caster)
				if "ai" in u and u.ai != null:
					u.ai.current_target = caster as Node2D

	# T03-05 MK10: Spawn Interactive Ground Supply Drop on Battlefield
	if skill.spawns_supply_drop and battle_manager != null and battle_manager.has_method("spawn_supply_drop"):
		battle_manager.spawn_supply_drop(caster, target_pos, skill)

	if skill.shield_max_hp_ratio > 0.0:
		var targets: Array = affected_units if not affected_units.is_empty() else ([target_unit] if target_unit != null else [caster])
		for t in targets:
			if t == null or not is_instance_valid(t) or not t.is_alive():
				continue
			var shield_amount: float = t.max_hp * skill.shield_max_hp_ratio
			t.shield_manager.apply_shield(skill.skill_id, caster, shield_amount, skill.shield_duration)

	if skill.heal_multiplier > 0.0:
		var heal_targets: Array = affected_units if not affected_units.is_empty() else ([target_unit] if target_unit != null else [])
		for t in heal_targets:
			if t == null or not is_instance_valid(t) or not t.is_alive():
				continue
			var heal_amount: float = caster_atk * skill.heal_multiplier
			t.apply_heal(caster, heal_amount)

	if skill.damage_multiplier > 0.0:
		for t in affected_units:
			if t == null or not is_instance_valid(t) or not t.is_alive():
				continue
			var dmg_mod: float = t.status_manager.get_incoming_damage_multiplier()
			var res := damage_calculator.calculate(caster_atk, skill.damage_multiplier, atk_type, t.unit_data.defense_type, dmg_mod)
			var hit_pos: Vector2 = (t as Node2D).global_position + Vector2(0.0, -34.0) if t is Node2D else target_pos
			CombatEvents.hit_landed.emit(caster, t, hit_pos, atk_type, true)
			t.apply_damage(caster, res.final_damage, res.type_multiplier, atk_type, true)

			for eff in skill.status_effects:
				if t.is_alive():
					t.status_manager.apply_effect(eff, caster)
	elif not skill.status_effects.is_empty():
		for t in affected_units:
			if t == null or not is_instance_valid(t) or not t.is_alive():
				continue
			for eff in skill.status_effects:
				t.status_manager.apply_effect(eff, caster)

func _resolve_impact_targets(caster: Node, skill: SkillData, target_unit: Node, target_pos: Vector2, direction: Vector2) -> Array:
	var result: Array = []
	var all_units: Array = battle_manager.get_all_combat_units() if battle_manager != null else []
	var u_px: float = config.battle_unit_pixels

	match skill.targeting_type:
		CombatEnums.TargetingType.SELF:
			if is_instance_valid(caster) and caster.is_alive():
				result.append(caster)
		CombatEnums.TargetingType.SINGLE_ENEMY, CombatEnums.TargetingType.SINGLE_ALLY:
			if target_unit != null and is_instance_valid(target_unit) and target_unit.is_alive():
				result.append(target_unit)
		CombatEnums.TargetingType.DIRECTIONAL_CONE:
			if caster is Node2D:
				var caster_pos: Vector2 = (caster as Node2D).global_position
				var reach_px: float = skill.skill_reach * u_px
				var half_angle_rad: float = deg_to_rad(skill.effect_angle_deg * 0.5)
				var dir: Vector2 = direction.normalized() if direction.length_squared() > 0.001 else Vector2.RIGHT
				for u in all_units:
					if u == null or not is_instance_valid(u) or not u.is_alive() or u.faction == caster.faction:
						continue
					var to_u: Vector2 = TargetingSystem.to_ground_vec((u as Node2D).global_position - caster_pos, config)
					var d: float = to_u.length()
					if d <= reach_px + config.unit_collision_radius:
						var angle: float = absf(dir.angle_to(to_u.normalized())) if d > 0.5 else 0.0
						if angle <= half_angle_rad:
							result.append(u)
		CombatEnums.TargetingType.CIRCULAR_GROUND:
			var rad_px: float = skill.effect_radius * u_px
			for u in all_units:
				if u == null or not is_instance_valid(u) or not u.is_alive() or u.faction == caster.faction:
					continue
				if TargetingSystem.ground_dist(target_pos, (u as Node2D).global_position, config) <= rad_px + config.unit_collision_radius:
					result.append(u)
	return result

func notify_trigger(unit: Node, trigger_type: CombatEnums.SkillTrigger, context: Dictionary = {}) -> void:
	if unit == null or unit.unit_data == null:
		return
	var skills: Array[SkillData] = [unit.unit_data.basic_skill, unit.unit_data.enhanced_skill, unit.unit_data.sub_skill]
	for sk in skills:
		if sk == null or sk.trigger != trigger_type:
			continue
		var cd_key := "%d:%s" % [unit.get_instance_id(), sk.skill_id]
		if _internal_cooldowns.has(cd_key):
			continue
		if sk.internal_cooldown > 0.0:
			_internal_cooldowns[cd_key] = sk.internal_cooldown
		_execute_triggered_skill(unit, sk, context)

func _execute_triggered_skill(unit: Node, skill: SkillData, _context: Dictionary) -> void:
	if skill.heal_multiplier > 0.0 and battle_manager != null:
		var lowest: Node = battle_manager.find_lowest_hp_ally(unit.faction)
		if lowest != null and lowest.current_hp < lowest.max_hp:
			var amount: float = unit.unit_data.atk * skill.heal_multiplier
			lowest.apply_heal(unit, amount)
