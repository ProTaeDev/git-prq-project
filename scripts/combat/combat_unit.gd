class_name CombatUnit
extends Node2D
## Runtime 2D Combat Unit (shared by both Player and Enemy factions).
## - Single-direction 2D Anime Chibi (~2.2 heads): Player faces Right (+X), Enemy faces Left (-X).
## - Moving on Y does NOT flip sprite direction.
## - Separate ground Shadow node controlled by the engine.
## - Decoupled Combat Logic (Universal AI, Normal Attack Timing, Skill Casting) from Visual Animation.

var unit_data: UnitData
var faction: CombatEnums.Faction = CombatEnums.Faction.PLAYER
var party_slot_index: int = 0

var max_hp: float = 1000.0
var current_hp: float = 1000.0
var _alive: bool = true

var status_manager: StatusEffectManager
var shield_manager: ShieldManager
var ai: CombatAIController
var boss_skill_controller: BossSkillController = null
var battle_manager: Node

# 2D Visual nodes
var _visual_root: Node2D
var _shadow_node: Node2D
var _ring_layer: Node2D
var _body_pivot: Node2D
var _weapon_pivot: Node2D
var _chibi_drawer: Node2D
var _animated_sprite: AnimatedSprite2D

var _facing_sign: float = 1.0 # +1.0 Right (Player), -1.0 Left (Enemy)
var _hit_flash_timer: float = 0.0
var _hit_recoil_timer: float = 0.0
var _normal_proj_pending: Array[Dictionary] = []

# Targeting / Status visual flags drawn cleanly in 2D
var _highlight_active: bool = false
var _highlight_valid: bool = true
var _focus_active: bool = false

# Normal Attack Animation Timing Pipeline (M03C)
var anim_state: CombatEnums.UnitAnimState = CombatEnums.UnitAnimState.IDLE
var animator: SpriteAnimator2D
var _attack_target: Node2D = null
var _attack_phase_elapsed: float = 0.0
var _attack_phase_duration: float = 0.0
var _cur_windup_dur: float = 0.28
var _cur_exec_dur: float = 0.10
var _cur_recov_dur: float = 0.26

# Skill Casting state (M03B)
var is_casting_skill: bool = false
var is_in_skill_recovery: bool = false
var cast_progress: float = 0.0
var casting_skill_name: String = ""
var casting_accent_color: Color = Color("#7953B5")

# Runtime Enemy Behavior Override (T03-04 Money Farm / Target Dummy — uses shared Combat Runtime!)
var behavior_movement_enabled: bool = true
var behavior_normal_attack_enabled: bool = true
var behavior_skill_enabled: bool = true
var behavior_targetable: bool = true
var behavior_damageable: bool = true
var behavior_hp_mode: String = "NORMAL" ## "NORMAL" | "INFINITE"

func initialize(p_data: UnitData, p_faction: CombatEnums.Faction, p_slot_index: int, p_battle_manager: Node, p_entry_delay: float = 0.0) -> void:
	unit_data = p_data
	faction = p_faction
	party_slot_index = p_slot_index
	battle_manager = p_battle_manager

	status_manager = StatusEffectManager.new(self)
	shield_manager = ShieldManager.new(self)
	ai = CombatAIController.new(self)
	ai.reset(p_entry_delay)
	if unit_data != null and not unit_data.boss_skills.is_empty():
		boss_skill_controller = BossSkillController.new()
		boss_skill_controller.setup(self, battle_manager as BattleManager)
	else:
		boss_skill_controller = null

	var hp_bonus := 0.0
	if unit_data.enhanced_skill != null:
		hp_bonus += unit_data.enhanced_skill.passive_stat_bonus_hp_ratio
	max_hp = unit_data.max_hp * (1.0 + hp_bonus)
	current_hp = max_hp
	_alive = true

	# Single-direction rule: Player faces Right (+1), Enemy faces Left (-1)
	_facing_sign = 1.0 if faction == CombatEnums.Faction.PLAYER else -1.0
	_build_visuals()

func apply_behavior_override(ovr: Dictionary) -> void:
	if ovr.is_empty():
		return
	behavior_movement_enabled = bool(ovr.get("movement_enabled", true))
	behavior_normal_attack_enabled = bool(ovr.get("normal_attack_enabled", true))
	behavior_skill_enabled = bool(ovr.get("skill_enabled", true))
	behavior_targetable = bool(ovr.get("targetable", true))
	behavior_damageable = bool(ovr.get("damageable", true))
	behavior_hp_mode = str(ovr.get("hp_mode", "NORMAL")).to_upper()
	if boss_skill_controller != null:
		boss_skill_controller.enabled = behavior_skill_enabled

func is_alive() -> bool:
	return _alive and current_hp > 0.0

func get_current_target() -> Node:
	return ai.current_target if ai != null else null

func get_effective_atk() -> float:
	var passive_bonus := 0.0
	if unit_data.enhanced_skill != null:
		passive_bonus += unit_data.enhanced_skill.passive_stat_bonus_atk_ratio
	return unit_data.atk * (1.0 + passive_bonus) * status_manager.get_atk_multiplier()

func get_effective_move_speed() -> float:
	return unit_data.move_speed * status_manager.get_move_speed_multiplier()
 
func get_effective_attack_range() -> float:
	var bonus := 0.0
	if unit_data.enhanced_skill != null:
		bonus += unit_data.enhanced_skill.passive_stat_bonus_range
	return unit_data.attack_range + bonus

func get_hud_anchor_world_pos() -> Vector2:
	var h: float = 186.0 if (animator != null and animator.has_sprite_frames()) else 144.0
	return global_position + Vector2(0.0, -h * unit_data.visual_scale)

func get_facing_sign() -> float:
	return _facing_sign

## Flips the character horizontally using the SAME single-direction sprite (no new sprites required).
func set_facing_sign(new_sign: float) -> void:
	var s: float = 1.0 if new_sign >= 0.0 else -1.0
	if is_equal_approx(_facing_sign, s):
		return
	_facing_sign = s
	if _animated_sprite != null:
		_animated_sprite.flip_h = (_facing_sign < 0.0)
		_animated_sprite.offset.x = -8.0 * _facing_sign
	if _chibi_drawer != null:
		_chibi_drawer.facing_sign = _facing_sign
		_chibi_drawer.queue_redraw()
	if _weapon_pivot != null:
		_weapon_pivot.facing_sign = _facing_sign
		var sc: float = unit_data.visual_scale if unit_data != null else 1.0
		_weapon_pivot.position.x = 24.0 * _facing_sign * sc
		_weapon_pivot.queue_redraw()
	if animator != null:
		animator.set_facing_sign(_facing_sign)

## Faces horizontally toward target_x with a deadzone so pure vertical Y movement NEVER flips or jitters.
func set_facing_toward_x(target_x: float, deadzone_px: float = 12.0) -> void:
	var dx: float = target_x - global_position.x
	if absf(dx) <= deadzone_px:
		return
	set_facing_sign(1.0 if dx > 0.0 else -1.0)

func step_simulation(battle_delta: float, all_units: Array, focus_target: Node2D, config: BattleConfig) -> void:
	if not _alive:
		return

	status_manager.step(battle_delta)
	shield_manager.step(battle_delta)
	_step_normal_attack_pipeline(battle_delta)
	if boss_skill_controller != null:
		boss_skill_controller.step(battle_delta, all_units, config)
	ai.step(battle_delta, all_units, focus_target, config)

	# Process pending ranged normal attack projectiles
	for i in range(_normal_proj_pending.size() - 1, -1, -1):
		var proj: Dictionary = _normal_proj_pending[i]
		proj["timer"] = float(proj["timer"]) - battle_delta
		if float(proj["timer"]) <= 0.0:
			var raw_target = proj["target"]
			_normal_proj_pending.remove_at(i)
			if is_instance_valid(raw_target) and raw_target is Node2D and raw_target.is_alive():
				var target: Node2D = raw_target
				_deliver_normal_attack_damage(target)

	_update_visual_states(battle_delta)

func get_scaled_attack_timings() -> Dictionary:
	var cycle: float = 1.0 / maxf(0.1, unit_data.attack_speed)
	var w: float = maxf(0.05, unit_data.attack_windup_time)
	var e: float = maxf(0.04, unit_data.attack_execution_time)
	var r: float = maxf(0.05, unit_data.attack_recovery_time)
	var raw_total: float = w + e + r
	var scale: float = minf(1.0, (cycle * 0.92) / raw_total)
	return {
		"windup": w * scale,
		"execution": e * scale,
		"recovery": r * scale,
		"cycle": cycle,
	}

func is_performing_boss_skill() -> bool:
	return boss_skill_controller != null and boss_skill_controller.is_busy()

func is_performing_normal_attack() -> bool:
	return anim_state in [
		CombatEnums.UnitAnimState.ATTACK_WINDUP,
		CombatEnums.UnitAnimState.ATTACK_EXECUTION,
		CombatEnums.UnitAnimState.ATTACK_RECOVERY,
	]

func cancel_normal_attack() -> void:
	_attack_target = null
	_attack_phase_elapsed = 0.0
	_attack_phase_duration = 0.0
	if is_performing_normal_attack():
		anim_state = CombatEnums.UnitAnimState.IDLE

func clear_pending_targets() -> void:
	_normal_proj_pending.clear()
	cancel_normal_attack()
	if ai != null:
		ai.current_target = null
		ai.state = CombatEnums.AIState.ACQUIRE_TARGET

func begin_skill_cast(skill: SkillData, _prep_time: float) -> void:
	cancel_normal_attack()
	is_casting_skill = true
	is_in_skill_recovery = false
	cast_progress = 0.0
	casting_skill_name = skill.display_name if skill else "EX Skill"
	casting_accent_color = skill.accent_color if skill else Color("#7953B5")
	anim_state = CombatEnums.UnitAnimState.SKILL_CAST
	if ai != null:
		ai.state = CombatEnums.AIState.CAST_SKILL

func update_skill_cast_progress(progress: float, in_recovery: bool) -> void:
	cast_progress = clampf(progress, 0.0, 1.0)
	is_in_skill_recovery = in_recovery
	if is_casting_skill:
		anim_state = CombatEnums.UnitAnimState.SKILL_RECOVERY if in_recovery else CombatEnums.UnitAnimState.SKILL_CAST

func end_skill_cast() -> void:
	is_casting_skill = false
	is_in_skill_recovery = false
	cast_progress = 0.0
	casting_skill_name = ""
	if _alive:
		anim_state = CombatEnums.UnitAnimState.IDLE
		if ai != null and ai.state == CombatEnums.AIState.CAST_SKILL:
			ai.state = CombatEnums.AIState.ACQUIRE_TARGET

## Starts Normal Attack Wind-up. Damage or Projectile launch fires ONLY at the Impact Event.
func perform_normal_attack(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target) or not target.is_alive() or battle_manager == null:
		return false
	if is_casting_skill or is_performing_normal_attack():
		return false

	var timings := get_scaled_attack_timings()
	_cur_windup_dur = float(timings["windup"])
	_cur_exec_dur = float(timings["execution"])
	_cur_recov_dur = float(timings["recovery"])

	_attack_target = target
	set_facing_toward_x(target.global_position.x, 8.0)
	_attack_phase_elapsed = 0.0
	_attack_phase_duration = _cur_windup_dur
	anim_state = CombatEnums.UnitAnimState.ATTACK_WINDUP
	CombatEvents.attack_started.emit(self, target)
	return true

func _step_normal_attack_pipeline(battle_delta: float) -> void:
	if battle_delta <= 0.0 or not is_performing_normal_attack():
		return
	if is_casting_skill:
		cancel_normal_attack()
		return

	_attack_phase_elapsed += battle_delta
	match anim_state:
		CombatEnums.UnitAnimState.ATTACK_WINDUP:
			if not is_instance_valid(_attack_target) or not _attack_target.is_alive():
				cancel_normal_attack()
				return
			if _attack_phase_elapsed >= _cur_windup_dur:
				anim_state = CombatEnums.UnitAnimState.ATTACK_EXECUTION
				_attack_phase_elapsed = 0.0
				_attack_phase_duration = _cur_exec_dur
				_trigger_normal_attack_impact(_attack_target)

		CombatEnums.UnitAnimState.ATTACK_EXECUTION:
			if _attack_phase_elapsed >= _cur_exec_dur:
				anim_state = CombatEnums.UnitAnimState.ATTACK_RECOVERY
				_attack_phase_elapsed = 0.0
				_attack_phase_duration = _cur_recov_dur

		CombatEnums.UnitAnimState.ATTACK_RECOVERY:
			if _attack_phase_elapsed >= _cur_recov_dur:
				_attack_target = null
				_attack_phase_elapsed = 0.0
				_attack_phase_duration = 0.0
				anim_state = CombatEnums.UnitAnimState.IDLE
				if boss_skill_controller != null:
					boss_skill_controller.notify_normal_attack_completed()

func _trigger_normal_attack_impact(target: Node2D) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive() or battle_manager == null:
		return
	CombatEvents.attack_impact.emit(self, target)

	if unit_data.is_ranged_projectile:
		var start_pos: Vector2 = global_position + Vector2(28.0 * _facing_sign, -54.0)
		var end_pos: Vector2 = target.global_position + Vector2(0.0, -52.0)
		var speed_px: float = maxf(240.0, unit_data.projectile_speed * battle_manager.config.battle_unit_pixels)
		var travel: float = clampf(start_pos.distance_to(end_pos) / speed_px, 0.08, 0.65)
		CombatEvents.projectile_launched.emit(self, target, start_pos, end_pos, unit_data.primary_color, speed_px, false)
		_normal_proj_pending.append({ "target": target, "timer": travel })
	else:
		_deliver_normal_attack_damage(target)

func get_collision_radius() -> float:
	if unit_data != null:
		return unit_data.get_collision_radius(battle_manager.config if battle_manager != null else null)
	return battle_manager.config.unit_collision_radius if (battle_manager != null and battle_manager.config != null) else 38.0

func _deliver_normal_attack_damage(target: Node2D) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive() or battle_manager == null:
		return
	var dmg_mod: float = target.status_manager.get_incoming_damage_multiplier()
	var res: DamageCalculator.DamageResult = battle_manager.damage_calculator.calculate(
		get_effective_atk(),
		1.0, # Normal Attack = 100% Skill Multiplier
		unit_data.attack_type,
		target.unit_data.defense_type,
		dmg_mod
	)
	CombatEvents.hit_landed.emit(self, target, target.global_position + Vector2(0.0, -54.0), unit_data.attack_type, false)
	target.apply_damage(self, res.final_damage, res.type_multiplier, unit_data.attack_type, false)

func apply_damage(source: Node, raw_damage: float, type_multiplier: float, attack_type: CombatEnums.AttackType, is_skill: bool) -> void:
	if not _alive or not behavior_damageable:
		return
	# T03-07: Do NOT deal extra damage to players after final Boss defeat has decided the wave/stage!
	if faction == CombatEnums.Faction.PLAYER and battle_manager != null and battle_manager.is_boss_slowmo_active():
		if battle_manager._count_alive_combat_units(CombatEnums.Faction.ENEMY) <= 0:
			return

	var shield_res := shield_manager.absorb_damage(raw_damage)
	var absorbed: float = float(shield_res["absorbed"])
	var hp_damage: float = float(shield_res["remaining_damage"])

	if hp_damage > 0.0:
		if behavior_hp_mode == "INFINITE":
			# T03-04: Infinite HP still accepts real damage, VFX, and Status Effects without dying or resetting!
			current_hp = max_hp
		else:
			current_hp = maxf(0.0, current_hp - hp_damage)
		_hit_flash_timer = 0.14
		_hit_recoil_timer = 0.12
		# Feed ONLY real post-shield HP damage into Damage-Weighted Retreat AI (shielded 0-HP hits NEVER trigger retreat!)
		if ai != null and battle_manager != null and battle_manager.config != null:
			ai.record_hp_damage_taken(hp_damage, max_hp, battle_manager.config)

	CombatEvents.damage_applied.emit(source, self, hp_damage, absorbed, type_multiplier, attack_type, is_skill)

	if behavior_hp_mode != "INFINITE" and current_hp <= 0.0:
		_die(source)

func apply_heal(source: Node, heal_amount: float) -> void:
	if not _alive or heal_amount <= 0.0:
		return
	var prev := current_hp
	current_hp = minf(max_hp, current_hp + heal_amount)
	var actual := current_hp - prev
	CombatEvents.heal_applied.emit(source, self, actual if actual > 0.0 else heal_amount)

func _die(killer: Node) -> void:
	if not _alive:
		return
	_alive = false
	current_hp = 0.0
	status_manager.clear_all()
	shield_manager.clear_all()
	_normal_proj_pending.clear()
	cancel_normal_attack()
	if boss_skill_controller != null:
		boss_skill_controller.cancel_active(false)
	is_casting_skill = false
	is_in_skill_recovery = false
	cast_progress = 0.0
	casting_skill_name = ""
	anim_state = CombatEnums.UnitAnimState.DEFEATED
	ai.state = CombatEnums.AIState.DEFEATED
	visible = false
	CombatEvents.unit_defeated.emit(self, killer)

func revive_unit(hp_ratio: float = 1.0) -> void:
	if _alive:
		return
	_alive = true
	current_hp = maxf(1.0, max_hp * clampf(hp_ratio, 0.1, 1.0))
	status_manager.clear_all()
	shield_manager.clear_all()
	_normal_proj_pending.clear()
	cancel_normal_attack()
	if boss_skill_controller != null:
		boss_skill_controller.cancel_active(false)
	is_casting_skill = false
	is_in_skill_recovery = false
	anim_state = CombatEnums.UnitAnimState.IDLE
	if ai != null:
		ai.current_target = null
		ai.state = CombatEnums.AIState.ACQUIRE_TARGET
	visible = true

func set_target_highlight(active: bool, valid: bool = true) -> void:
	_highlight_active = active
	_highlight_valid = valid
	if _ring_layer != null:
		_ring_layer.queue_redraw()

func set_focus_highlight(active: bool) -> void:
	_focus_active = active
	if _ring_layer != null:
		_ring_layer.queue_redraw()

func _update_visual_states(battle_delta: float) -> void:
	if _visual_root == null:
		return

	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - battle_delta)
		_body_pivot.modulate = Color(1.65, 1.65, 1.65, 1.0) if _hit_flash_timer > 0.0 else Color.WHITE
	elif _body_pivot.modulate != Color.WHITE:
		_body_pivot.modulate = Color.WHITE

	if _hit_recoil_timer > 0.0:
		_hit_recoil_timer = maxf(0.0, _hit_recoil_timer - battle_delta)

	if _ring_layer != null:
		_ring_layer.queue_redraw()

	if animator != null:
		var visual_state: CombatEnums.UnitAnimState = anim_state
		var phase_prog: float = 0.0
		if is_casting_skill:
			phase_prog = cast_progress
		elif is_performing_normal_attack() and _attack_phase_duration > 0.001:
			phase_prog = clampf(_attack_phase_elapsed / _attack_phase_duration, 0.0, 1.0)
		elif _hit_recoil_timer > 0.0 and anim_state == CombatEnums.UnitAnimState.IDLE:
			visual_state = CombatEnums.UnitAnimState.HIT
			phase_prog = 1.0 - (_hit_recoil_timer / 0.12)
		animator.step(battle_delta, visual_state, phase_prog)

func _build_visuals() -> void:
	if _visual_root != null:
		_visual_root.queue_free()

	_visual_root = Node2D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var s: float = unit_data.visual_scale

	# 1) Separate Ground Shadow (engine-controlled, sized for +50% character scale)
	_shadow_node = _GroundShadow2D.new()
	_shadow_node.name = "Shadow"
	_shadow_node.radius_x = 39.0 * s
	_shadow_node.radius_y = 15.0 * s
	_visual_root.add_child(_shadow_node)

	# 2) Ground Rings Layer (Faction base ring, Slow aura, Focus ring, Target highlight, Cast ring, Shield bubble)
	_ring_layer = _UnitStatusRings2D.new()
	_ring_layer.name = "Rings"
	_ring_layer.owner_unit = self
	_visual_root.add_child(_ring_layer)

	# 3) Body Pivot (for animation bob/stride/lunge)
	_body_pivot = Node2D.new()
	_body_pivot.name = "BodyPivot"
	_visual_root.add_child(_body_pivot)

	# 4) AnimatedSprite2D slot (+50% hero scale: 0.48 -> 0.72 on 280x280 normalized canvas, foot pivot at y=266, cx=148)
	_animated_sprite = AnimatedSprite2D.new()
	_animated_sprite.name = "AnimatedSprite2D"
	_animated_sprite.centered = true
	_animated_sprite.flip_h = (_facing_sign < 0.0)
	_animated_sprite.offset = Vector2(-8.0 * _facing_sign, -126.0)
	_animated_sprite.scale = Vector2.ONE * (0.72 * s)
	_animated_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_animated_sprite.visible = false
	_body_pivot.add_child(_animated_sprite)

	# 5) Stylized 2D Anime Chibi Placeholder (+50% scale to match real sprites!)
	_chibi_drawer = _ChibiPlaceholder2D.new()
	_chibi_drawer.name = "ChibiPlaceholder"
	_chibi_drawer.unit_data = unit_data
	_chibi_drawer.facing_sign = _facing_sign
	_chibi_drawer.scale = Vector2.ONE * (1.50 * s)
	_body_pivot.add_child(_chibi_drawer)

	# 6) Separate Weapon Pivot (for placeholder units, +50% scale)
	_weapon_pivot = _ChibiWeapon2D.new()
	_weapon_pivot.name = "WeaponPivot"
	_weapon_pivot.unit_data = unit_data
	_weapon_pivot.facing_sign = _facing_sign
	_weapon_pivot.position = Vector2(24.0 * _facing_sign * s, -39.0 * s)
	_weapon_pivot.scale = Vector2.ONE * (1.50 * s)
	var hide_weapon: bool = unit_data.visual_shape_id in ["slime_green", "slime_blue", "slime_boss"]
	_weapon_pivot.visible = not hide_weapon
	_body_pivot.add_child(_weapon_pivot)

	animator = SpriteAnimator2D.new()
	animator.setup(_body_pivot, _weapon_pivot, unit_data.unit_class, _facing_sign, _animated_sprite, unit_data.run_anim_fps)

	# Load real PNG SpriteFrames if configured on UnitData (e.g. Nazuna in M2D-04)
	if not unit_data.sprite_frames_dir.is_empty():
		var loaded_frames := SpriteAnimator2D.build_sprite_frames_from_dir(unit_data.sprite_frames_dir, unit_data.run_anim_fps, 6.0)
		if loaded_frames != null:
			animator.set_sprite_frames(loaded_frames)
			_chibi_drawer.visible = false
			_weapon_pivot.visible = false


class _GroundShadow2D extends Node2D:
	var radius_x: float = 26.0
	var radius_y: float = 10.0

	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in range(20):
			var a := float(i) / 20.0 * TAU
			pts.append(Vector2(cos(a) * radius_x, sin(a) * radius_y))
		draw_colored_polygon(pts, Color(0.06, 0.05, 0.10, 0.42))


class _UnitStatusRings2D extends Node2D:
	var owner_unit: CombatUnit

	func _draw() -> void:
		if owner_unit == null or owner_unit.unit_data == null:
			return
		var s: float = owner_unit.unit_data.visual_scale
		var rx: float = 44.0 * s
		var ry: float = 17.5 * s

		# Subtle Faction Ground Ring
		var base_col := Color("#25966B") if owner_unit.faction == CombatEnums.Faction.PLAYER else Color("#D64B5E")
		_draw_ellipse_outline(Vector2.ZERO, rx, ry, Color(base_col.r, base_col.g, base_col.b, 0.62), 2.5)

		# Slow Debuff Ring (Violet)
		if owner_unit.status_manager != null and owner_unit.status_manager.has_effect(CombatEnums.StatusEffectType.SLOW):
			_draw_ellipse_outline(Vector2.ZERO, rx * 1.22, ry * 1.22, Color("#9B6FE3"), 3.2)

		# Focus Target Ring (Amber)
		if owner_unit._focus_active:
			_draw_ellipse_outline(Vector2.ZERO, rx * 1.38, ry * 1.38, Color("#ED9250"), 3.5)

		# EX Skill Target Highlight Ring (Emerald = valid / Crimson = invalid)
		if owner_unit._highlight_active:
			var hl_col := Color("#25966B") if owner_unit._highlight_valid else Color("#E05A5A")
			_draw_ellipse_outline(Vector2.ZERO, rx * 1.46, ry * 1.46, hl_col, 4.0)

		# EX Skill Casting Charge Aura
		if owner_unit.is_casting_skill and not owner_unit.is_in_skill_recovery:
			var pulse := 1.10 + 0.32 * owner_unit.cast_progress
			_draw_ellipse_outline(Vector2.ZERO, rx * pulse, ry * pulse, owner_unit.casting_accent_color, 4.0)

		# Pink Warden Shield Energy Dome
		if owner_unit.shield_manager != null and owner_unit.shield_manager.get_total_shield() > 0.01:
			var center := Vector2(0.0, -56.0 * s)
			draw_circle(center, 64.0 * s, Color(0.92, 0.50, 0.72, 0.22))
			draw_arc(center, 64.0 * s, 0.0, TAU, 28, Color("#F288BA"), 3.2, true)

	func _draw_ellipse_outline(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
		var pts := PackedVector2Array()
		for i in range(29):
			var a := float(i) / 28.0 * TAU
			pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
		draw_polyline(pts, col, width, true)


class _ChibiPlaceholder2D extends Node2D:
	## 2.2-head Anime Chibi side/three-quarter silhouette (non-pixel art, smooth anti-aliased vector)
	var unit_data: UnitData
	var facing_sign: float = 1.0

	func _draw() -> void:
		if unit_data == null:
			return
		var shape_id := unit_data.visual_shape_id
		if shape_id == "slime_green" or shape_id == "slime_blue" or shape_id == "slime_boss":
			var jelly := unit_data.primary_color
			var rim := unit_data.secondary_color
			var body_pts := PackedVector2Array([
				Vector2(-20, 0), Vector2(-22, -10), Vector2(-17, -23),
				Vector2(-8, -30), Vector2(0, -32), Vector2(8, -30),
				Vector2(17, -23), Vector2(22, -10), Vector2(20, 0)
			])
			draw_colored_polygon(body_pts, Color(jelly.r, jelly.g, jelly.b, 0.88))
			var outline_pts := body_pts.duplicate()
			outline_pts.append(body_pts[0])
			draw_polyline(outline_pts, rim, 2.2, true)
			draw_circle(Vector2(-7.0 * facing_sign, -22.0), 4.0, Color(1, 1, 1, 0.45))
			var ex := 6.0 * facing_sign
			draw_circle(Vector2(ex - 4.5, -14.0), 2.6, Color("#1D1928"))
			draw_circle(Vector2(ex + 4.5, -14.0), 2.6, Color("#1D1928"))
			draw_circle(Vector2(ex - 5.2, -14.8), 0.9, Color.WHITE)
			draw_circle(Vector2(ex + 3.8, -14.8), 0.9, Color.WHITE)
			# Boss Crown on Giant Slime
			if shape_id == "slime_boss" or unit_data.enemy_tier == CombatEnums.EnemyTier.BOSS:
				var crown := PackedVector2Array([
					Vector2(-10, -31), Vector2(-12, -41), Vector2(-4, -36),
					Vector2(0, -44), Vector2(4, -36), Vector2(12, -41), Vector2(10, -31)
				])
				draw_colored_polygon(crown, Color("#F2C94C"))
				var c_out := crown.duplicate()
				c_out.append(crown[0])
				draw_polyline(c_out, Color("#8C5E14"), 1.6, true)
			return
		elif shape_id == "orc":
			var f_o := facing_sign
			var skin := unit_data.primary_color
			var armor := unit_data.secondary_color
			# Legs & boots
			draw_rect(Rect2(-12, -16, 8, 16), Color("#2D2520"))
			draw_rect(Rect2(4, -16, 8, 16), Color("#2D2520"))
			# Broad muscular torso + shoulder pads
			draw_rect(Rect2(-16, -42, 32, 28), armor)
			draw_circle(Vector2(-15, -36), 8.0, Color("#5A4B42"))
			draw_circle(Vector2(15, -36), 8.0, Color("#5A4B42"))
			# Head + tusks
			draw_circle(Vector2(0, -52), 13.0, skin)
			draw_circle(Vector2(5.0 * f_o, -54), 2.2, Color("#FF4A4A"))
			draw_polygon(PackedVector2Array([Vector2(6.0 * f_o, -44), Vector2(9.0 * f_o, -49), Vector2(10.5 * f_o, -44)]), PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE]))
			return
		var f := facing_sign
		var primary := unit_data.primary_color
		var secondary := unit_data.secondary_color
		var outline := Color("#231F2D")
		var skin := Color("#FDE4D2") if unit_data.faction == CombatEnums.Faction.PLAYER else Color("#E6C8B8")

		# Legs / Boots
		var boot_col := primary.darkened(0.32)
		draw_rect(Rect2(-11.0, -14.0, 9.0, 14.0), boot_col)
		draw_rect(Rect2(2.0, -14.0, 9.0, 14.0), boot_col)

		# Torso / Skirt / Jacket (Compact ~1 head tall)
		var cloak_pts := PackedVector2Array([
			Vector2(-15.0, -12.0),
			Vector2(15.0, -12.0),
			Vector2(12.0, -38.0),
			Vector2(-12.0, -38.0),
		])
		draw_colored_polygon(cloak_pts, primary)
		draw_polyline(cloak_pts + PackedVector2Array([cloak_pts[0]]), outline, 2.0, true)

		# Secondary collar / shirt stripe
		draw_rect(Rect2(-7.0, -35.0, 14.0, 11.0), secondary)

		# Back Hair / Cape Silhouette
		var head_center := Vector2(1.0 * f, -58.0)
		var hair_col := _resolve_hair_color()
		draw_circle(head_center + Vector2(-4.0 * f, 4.0), 23.0, hair_col.darkened(0.10))

		# Side Ribbon / Ponytail for Nazuna or Hair Accent
		if unit_data.get_asset_character_id() == "nazuna":
			var bow_pos := head_center + Vector2(-17.0 * f, -12.0)
			draw_circle(bow_pos, 7.5, Color("#25966B"))
			draw_circle(bow_pos + Vector2(-5.0 * f, 6.0), 5.0, Color("#1D7A56"))

		# Face (Large expressive Anime Chibi head — ~1.2 heads ratio)
		draw_circle(head_center, 20.5, skin)
		draw_arc(head_center, 20.5, 0.0, TAU, 24, outline, 2.0, true)

		# Bangs / Hair Crown (consistent non-self-intersecting winding for both facing directions)
		var crown := PackedVector2Array([
			head_center + Vector2(-21.0, -2.0),
			head_center + Vector2(-18.0, -17.0),
			head_center + Vector2(0.0, -24.0),
			head_center + Vector2(18.0, -17.0),
			head_center + Vector2(21.0, -2.0),
			head_center + Vector2(10.0, -10.0),
			head_center + Vector2(0.0, -6.0),
			head_center + Vector2(-10.0, -10.0),
		])
		draw_colored_polygon(crown, hair_col)
		draw_polyline(crown, outline, 1.8, true)

		# Three-quarter Anime Eyes (shifted subtly toward facing_sign so single-direction reads cleanly!)
		var eye_col := primary.darkened(0.15) if unit_data.faction == CombatEnums.Faction.PLAYER else Color("#C83E4D")
		var eye_front := head_center + Vector2(9.5 * f, 1.0)
		var eye_near := head_center + Vector2(-1.5 * f, 1.0)
		for ep in [eye_front, eye_near]:
			draw_circle(ep, 4.0, eye_col)
			draw_circle(ep + Vector2(1.2 * f, -1.2), 1.4, Color.WHITE)

		# Cheek blush for allies
		if unit_data.faction == CombatEnums.Faction.PLAYER:
			draw_circle(head_center + Vector2(13.0 * f, 6.5), 2.8, Color(0.96, 0.56, 0.62, 0.45))
			draw_circle(head_center + Vector2(-4.5 * f, 6.5), 2.8, Color(0.96, 0.56, 0.62, 0.45))

		# Small smile / fierce brow
		if unit_data.faction == CombatEnums.Faction.PLAYER:
			draw_arc(head_center + Vector2(4.0 * f, 7.5), 3.2, 0.15, PI - 0.15, 8, Color("#8A4A4A"), 1.6, true)
		else:
			draw_line(head_center + Vector2(1.0 * f, 9.0), head_center + Vector2(7.0 * f, 9.0), outline, 2.0, true)

	func _resolve_hair_color() -> Color:
		match unit_data.get_asset_character_id():
			"nazuna":
				return Color("#E5EAF0") # Silver-white hair per Nazuna concept sheet
			"kanna":
				return Color("#ED9250")
			"sumire":
				return Color("#7953B5")
			"nadeshiko":
				return Color("#D979A5")
			"hitomi":
				return Color("#79BCE0")
			_:
				return unit_data.primary_color.darkened(0.18)


class _ChibiWeapon2D extends Node2D:
	## Class-identifiable 2D weapon (kept visible on Nazuna & all classes during Run / Attack / EX)
	var unit_data: UnitData
	var facing_sign: float = 1.0

	func _draw() -> void:
		if unit_data == null:
			return
		var f := facing_sign
		var outline := Color("#231F2D")
		match unit_data.unit_class:
			CombatEnums.UnitClass.FIGHTER, CombatEnums.UnitClass.ASSASSIN:
				# Magitech Arming Sword (Nazuna's emerald-accented blade)
				var blade := PackedVector2Array([
					Vector2(2.0 * f, -3.5),
					Vector2(34.0 * f, -2.5),
					Vector2(42.0 * f, 0.0),
					Vector2(34.0 * f, 2.5),
					Vector2(2.0 * f, 3.5),
				])
				draw_colored_polygon(blade, Color("#E7EDF2"))
				draw_polyline(blade + PackedVector2Array([blade[0]]), outline, 1.8, true)
				draw_line(Vector2(6.0 * f, 0.0), Vector2(30.0 * f, 0.0), unit_data.primary_color, 2.2, true)
				# Crossguard & grip
				draw_line(Vector2(2.0 * f, -8.0), Vector2(2.0 * f, 8.0), Color("#D2B678"), 3.4, true)
				draw_line(Vector2(-7.0 * f, 0.0), Vector2(2.0 * f, 0.0), Color("#264A3B"), 3.6, true)

			CombatEnums.UnitClass.ARCHER:
				# Curved modern bow
				var bow_pts := PackedVector2Array([
					Vector2(4.0 * f, -22.0),
					Vector2(16.0 * f, -10.0),
					Vector2(18.0 * f, 0.0),
					Vector2(16.0 * f, 10.0),
					Vector2(4.0 * f, 22.0),
				])
				draw_polyline(bow_pts, unit_data.primary_color.darkened(0.15), 3.8, true)
				draw_line(Vector2(4.0 * f, -21.0), Vector2(4.0 * f, 21.0), Color("#F5E2C3"), 1.5, true)

			CombatEnums.UnitClass.MAGE:
				# Violet crystal staff
				draw_line(Vector2(4.0 * f, 16.0), Vector2(10.0 * f, -28.0), Color("#463A59"), 3.8, true)
				draw_circle(Vector2(10.5 * f, -31.0), 7.5, unit_data.primary_color)
				draw_circle(Vector2(10.5 * f, -31.0), 3.6, Color("#E7D6FF"))

			CombatEnums.UnitClass.GUARDIAN:
				# Large front shield
				var sh := PackedVector2Array([
					Vector2(4.0 * f, -18.0),
					Vector2(19.0 * f, -14.0),
					Vector2(19.0 * f, 12.0),
					Vector2(11.0 * f, 20.0),
					Vector2(4.0 * f, 14.0),
				])
				draw_colored_polygon(sh, unit_data.primary_color.lightened(0.15))
				draw_polyline(sh + PackedVector2Array([sh[0]]), outline, 2.2, true)
				draw_circle(Vector2(11.5 * f, 0.0), 4.5, unit_data.secondary_color)

			_:
				draw_line(Vector2(0.0, 0.0), Vector2(20.0 * f, -6.0), unit_data.secondary_color, 3.2, true)
