class_name CombatUnit
extends Node3D
## Runtime 3D Combat Unit (used by both Player and Enemy factions).
## Contains simulation state, StatusEffectManager, ShieldManager, CombatAIController,
## and Stylized Placeholder 3D visuals.

var unit_data: UnitData
var faction: CombatEnums.Faction = CombatEnums.Faction.PLAYER
var start_slot: Vector2i = Vector2i.ZERO

var max_hp: float = 1000.0
var current_hp: float = 1000.0
var _alive: bool = true

var status_manager: StatusEffectManager
var shield_manager: ShieldManager
var ai: CombatAIController
var battle_manager: Node

# Visual nodes
var _visual_root: Node3D
var _body_pivot: Node3D
var _weapon_pivot: Node3D
var _body_mesh: MeshInstance3D
var _body_mat: StandardMaterial3D
var _flash_materials: Array[StandardMaterial3D] = []
var _shield_mesh: MeshInstance3D
var _slow_ring: MeshInstance3D
var _highlight_ring: MeshInstance3D
var _focus_ring: MeshInstance3D
var _pick_area: Area3D

var _hit_flash_timer: float = 0.0
var _facing_dir: Vector3 = Vector3.RIGHT
var _normal_proj_pending: Array[Dictionary] = []

# Normal Attack Animation Timing Pipeline (M03C)
var anim_state: CombatEnums.UnitAnimState = CombatEnums.UnitAnimState.IDLE
var animator: UnitAnimator
var _attack_target: Node3D = null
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
var _cast_ring: MeshInstance3D

func initialize(p_data: UnitData, p_faction: CombatEnums.Faction, p_slot: Vector2i, p_battle_manager: Node) -> void:
	unit_data = p_data
	faction = p_faction
	start_slot = p_slot
	battle_manager = p_battle_manager

	status_manager = StatusEffectManager.new(self)
	shield_manager = ShieldManager.new(self)
	ai = CombatAIController.new(self)

	var hp_bonus := 0.0
	if unit_data.enhanced_skill != null:
		hp_bonus += unit_data.enhanced_skill.passive_stat_bonus_hp_ratio
	max_hp = unit_data.max_hp * (1.0 + hp_bonus)
	current_hp = max_hp
	_alive = true

	_facing_dir = Vector3.RIGHT if faction == CombatEnums.Faction.PLAYER else Vector3.LEFT
	_build_visuals()
	face_direction(_facing_dir)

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

func get_hud_anchor_world_pos() -> Vector3:
	return global_position + Vector3(0.0, 2.25 * unit_data.visual_scale, 0.0)

func step_simulation(battle_delta: float, all_units: Array, focus_target: Node3D, config: BattleConfig) -> void:
	if not _alive:
		return

	status_manager.step(battle_delta)
	shield_manager.step(battle_delta)
	_step_normal_attack_pipeline(battle_delta)
	ai.step(battle_delta, all_units, focus_target, config)

	# Process pending ranged normal attack projectiles
	for i in range(_normal_proj_pending.size() - 1, -1, -1):
		var proj: Dictionary = _normal_proj_pending[i]
		proj["timer"] = float(proj["timer"]) - battle_delta
		if float(proj["timer"]) <= 0.0:
			var raw_target = proj["target"]
			_normal_proj_pending.remove_at(i)
			if is_instance_valid(raw_target) and raw_target is Node3D and raw_target.is_alive():
				var target: Node3D = raw_target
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
		ai.protect_threat = null
		if ai.state == CombatEnums.AIState.PROTECT:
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
func perform_normal_attack(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target) or not target.is_alive() or battle_manager == null:
		return false
	if is_casting_skill or is_performing_normal_attack():
		return false

	var timings := get_scaled_attack_timings()
	_cur_windup_dur = float(timings["windup"])
	_cur_exec_dur = float(timings["execution"])
	_cur_recov_dur = float(timings["recovery"])

	_attack_target = target
	_attack_phase_elapsed = 0.0
	_attack_phase_duration = _cur_windup_dur
	anim_state = CombatEnums.UnitAnimState.ATTACK_WINDUP
	face_position(target.global_position)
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
			face_position(_attack_target.global_position)
			if _attack_phase_elapsed >= _cur_windup_dur:
				# Transition to ATTACK_EXECUTION -> Fire Impact Event!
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

func _trigger_normal_attack_impact(target: Node3D) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive() or battle_manager == null:
		return
	CombatEvents.attack_impact.emit(self, target)

	var profile: BehaviorProfileData = unit_data.behavior_profile
	var is_ranged: bool = profile != null and profile.is_ranged
	if is_ranged:
		var start_pos: Vector3 = global_position + Vector3(0.0, 1.1, 0.0)
		var end_pos: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
		var speed_world: float = maxf(6.0, unit_data.projectile_speed * battle_manager.config.battle_unit_size)
		var travel: float = clampf(start_pos.distance_to(end_pos) / speed_world, 0.08, 0.65)
		CombatEvents.projectile_launched.emit(self, target, start_pos, end_pos, unit_data.primary_color, speed_world, false)
		_normal_proj_pending.append({ "target": target, "timer": travel })
	else:
		_deliver_normal_attack_damage(target)

func _deliver_normal_attack_damage(target: Node3D) -> void:
	if target == null or not target.is_alive() or battle_manager == null:
		return
	var dmg_mod: float = target.status_manager.get_incoming_damage_multiplier()
	var res: DamageCalculator.DamageResult = battle_manager.damage_calculator.calculate(
		get_effective_atk(),
		1.0, # Normal Attack uses 100% Skill Multiplier
		unit_data.attack_type,
		target.unit_data.defense_type,
		dmg_mod
	)
	CombatEvents.hit_landed.emit(self, target, target.global_position + Vector3(0, 1.0, 0), unit_data.attack_type, false)
	target.apply_damage(self, res.final_damage, res.type_multiplier, unit_data.attack_type, false)

func apply_damage(source: Node, raw_damage: float, type_multiplier: float, attack_type: CombatEnums.AttackType, is_skill: bool) -> void:
	if not _alive:
		return

	var shield_res := shield_manager.absorb_damage(raw_damage)
	var absorbed: float = float(shield_res["absorbed"])
	var hp_damage: float = float(shield_res["remaining_damage"])

	if hp_damage > 0.0:
		current_hp = maxf(0.0, current_hp - hp_damage)
		_hit_flash_timer = 0.14

	CombatEvents.damage_applied.emit(source, self, hp_damage, absorbed, type_multiplier, attack_type, is_skill)

	if current_hp <= 0.0:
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
	is_casting_skill = false
	is_in_skill_recovery = false
	cast_progress = 0.0
	casting_skill_name = ""
	anim_state = CombatEnums.UnitAnimState.DEFEATED
	ai.state = CombatEnums.AIState.DEFEATED
	if _pick_area != null:
		_pick_area.monitoring = false
		_pick_area.monitorable = false
	visible = false
	CombatEvents.unit_defeated.emit(self, killer)

func face_direction(dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	_facing_dir = flat.normalized()
	if _visual_root != null:
		_visual_root.rotation.y = atan2(_facing_dir.x, _facing_dir.z)

func face_position(world_pos: Vector3) -> void:
	face_direction(world_pos - global_position)

func set_target_highlight(active: bool, valid: bool = true) -> void:
	if _highlight_ring == null:
		return
	_highlight_ring.visible = active
	if active:
		var mat := _highlight_ring.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = Color("#25966B") if valid else Color("#E05A5A")
			mat.emission = mat.albedo_color

func set_focus_highlight(active: bool) -> void:
	if _focus_ring != null:
		_focus_ring.visible = active

func _update_visual_states(battle_delta: float) -> void:
	if _visual_root == null:
		return

	# Shield bubble visibility
	if _shield_mesh != null:
		_shield_mesh.visible = shield_manager.get_total_shield() > 0.01

	# Slow ring visibility
	if _slow_ring != null:
		_slow_ring.visible = status_manager.has_effect(CombatEnums.StatusEffectType.SLOW)

	# 3D Casting Indicator ring (Placeholder aura during Preparation)
	if _cast_ring != null:
		_cast_ring.visible = is_casting_skill and not is_in_skill_recovery
		if _cast_ring.visible:
			var pulse := 0.85 + 0.30 * cast_progress
			_cast_ring.scale = Vector3(pulse, 1.0, pulse)
			var cmat := _cast_ring.material_override as StandardMaterial3D
			if cmat != null:
				cmat.albedo_color = casting_accent_color
				cmat.emission = casting_accent_color

	# Hit flash
	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= battle_delta
		var active_flash := _hit_flash_timer > 0.0
		for fm in _flash_materials:
			fm.emission_enabled = active_flash
			fm.emission = Color.WHITE
			fm.emission_energy_multiplier = 1.2
	elif not _flash_materials.is_empty() and _flash_materials[0].emission_enabled:
		for fm in _flash_materials:
			fm.emission_enabled = false

	# Drive procedural Functional Combat Animation (M03C)
	if animator != null:
		var phase_prog: float = 0.0
		if is_casting_skill:
			phase_prog = cast_progress
		elif is_performing_normal_attack() and _attack_phase_duration > 0.001:
			phase_prog = clampf(_attack_phase_elapsed / _attack_phase_duration, 0.0, 1.0)
		animator.step(battle_delta, anim_state, phase_prog)

func _build_visuals() -> void:
	if _visual_root != null:
		_visual_root.queue_free()

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_flash_materials.clear()
	var s: float = unit_data.visual_scale

	# Base faction ring (stays grounded on VisualRoot)
	var base_ring := MeshInstance3D.new()
	var base_cyl := CylinderMesh.new()
	base_cyl.top_radius = 0.56 * s
	base_cyl.bottom_radius = 0.60 * s
	base_cyl.height = 0.05
	base_ring.mesh = base_cyl
	base_ring.position = Vector3(0.0, 0.025, 0.0)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color("#25966B") if faction == CombatEnums.Faction.PLAYER else Color("#C84B5A")
	base_mat.roughness = 0.6
	base_ring.material_override = base_mat
	_visual_root.add_child(base_ring)

	var loaded_glb := false
	if not unit_data.custom_model_scene_path.is_empty() and ResourceLoader.exists(unit_data.custom_model_scene_path):
		var packed := load(unit_data.custom_model_scene_path) as PackedScene
		if packed != null:
			_body_pivot = Node3D.new()
			_body_pivot.name = "BodyPivot"
			_visual_root.add_child(_body_pivot)
			var inst := packed.instantiate() as Node3D
			if inst != null:
				inst.name = "ImportedGLB"
				_body_pivot.add_child(inst)
				_normalize_imported_model(inst, 2.05 * s)
				_apply_toon_style_to_imported_model(inst)
				animator = UnitAnimator.new()
				animator.setup(_body_pivot, null, unit_data.unit_class)
				loaded_glb = true

	if loaded_glb:
		pass
	elif unit_data.custom_model_script != null:
		var model_node: Node3D = unit_data.custom_model_script.new()
		model_node.name = "CustomModel"
		_visual_root.add_child(model_node)
		var rig: Dictionary = model_node.build(s)
		_body_pivot = rig.get("body_pivot", model_node)
		_weapon_pivot = rig.get("weapon_pivot", null)
		var custom_flashes: Array = rig.get("flash_materials", [])
		for fm in custom_flashes:
			if fm is StandardMaterial3D:
				_flash_materials.append(fm)
		animator = UnitAnimator.new()
		animator.setup(_body_pivot, _weapon_pivot, unit_data.unit_class, rig)
	else:
		_body_pivot = Node3D.new()
		_body_pivot.name = "BodyPivot"
		_visual_root.add_child(_body_pivot)

		# Stylized Anime-proportioned placeholder: torso/cloak + head + accent + class weapon
		_body_mesh = MeshInstance3D.new()
		var body_cap := CapsuleMesh.new()
		body_cap.radius = 0.34 * s
		body_cap.height = 1.18 * s
		_body_mesh.mesh = body_cap
		_body_mesh.position = Vector3(0.0, 0.72 * s, 0.0)
		_body_mat = StandardMaterial3D.new()
		_body_mat.albedo_color = unit_data.primary_color
		_body_mat.roughness = 0.45
		_body_mesh.material_override = _body_mat
		_body_pivot.add_child(_body_mesh)
		_flash_materials.append(_body_mat)

		# Head sphere
		var head := MeshInstance3D.new()
		var head_sphere := SphereMesh.new()
		head_sphere.radius = 0.27 * s
		head_sphere.height = 0.54 * s
		head.mesh = head_sphere
		head.position = Vector3(0.0, 1.48 * s, 0.0)
		var head_mat := StandardMaterial3D.new()
		head_mat.albedo_color = unit_data.secondary_color
		head_mat.roughness = 0.35
		head.material_override = head_mat
		_body_pivot.add_child(head)

		# Hair/hood crest (Primary Color)
		var crest := MeshInstance3D.new()
		var crest_box := BoxMesh.new()
		crest_box.size = Vector3(0.42 * s, 0.22 * s, 0.44 * s)
		crest.mesh = crest_box
		crest.position = Vector3(0.0, 1.66 * s, -0.04 * s)
		var crest_mat := StandardMaterial3D.new()
		crest_mat.albedo_color = unit_data.primary_color.darkened(0.12)
		crest.material_override = crest_mat
		_body_pivot.add_child(crest)

		# Class weapon silhouette (attached to WeaponPivot under BodyPivot for crisp swing animations)
		_build_weapon_prop(s)
		animator = UnitAnimator.new()
		animator.setup(_body_pivot, _weapon_pivot, unit_data.unit_class)

	# Shield energy dome (hidden until shielded)
	_shield_mesh = MeshInstance3D.new()
	var shield_sphere := SphereMesh.new()
	shield_sphere.radius = 0.88 * s
	shield_sphere.height = 1.76 * s
	_shield_mesh.mesh = shield_sphere
	_shield_mesh.position = Vector3(0.0, 0.92 * s, 0.0)
	var shield_mat := StandardMaterial3D.new()
	shield_mat.albedo_color = Color(0.92, 0.52, 0.72, 0.32)
	shield_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shield_mat.emission_enabled = true
	shield_mat.emission = Color("#D979A5")
	shield_mat.emission_energy_multiplier = 0.8
	shield_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shield_mesh.material_override = shield_mat
	_shield_mesh.visible = false
	add_child(_shield_mesh)

	# Slow debuff ring (Violet Mist indicator)
	_slow_ring = MeshInstance3D.new()
	var slow_torus := TorusMesh.new()
	slow_torus.inner_radius = 0.58 * s
	slow_torus.outer_radius = 0.72 * s
	_slow_ring.mesh = slow_torus
	_slow_ring.position = Vector3(0.0, 0.08, 0.0)
	var slow_mat := StandardMaterial3D.new()
	slow_mat.albedo_color = Color("#7953B5")
	slow_mat.emission_enabled = true
	slow_mat.emission = Color("#9B6FE3")
	slow_mat.emission_energy_multiplier = 1.2
	_slow_ring.material_override = slow_mat
	_slow_ring.visible = false
	add_child(_slow_ring)

	# Skill targeting highlight ring
	_highlight_ring = MeshInstance3D.new()
	var hl_torus := TorusMesh.new()
	hl_torus.inner_radius = 0.66 * s
	hl_torus.outer_radius = 0.82 * s
	_highlight_ring.mesh = hl_torus
	_highlight_ring.position = Vector3(0.0, 0.12, 0.0)
	var hl_mat := StandardMaterial3D.new()
	hl_mat.albedo_color = Color("#25966B")
	hl_mat.emission_enabled = true
	hl_mat.emission = Color("#25966B")
	hl_mat.emission_energy_multiplier = 1.6
	_highlight_ring.material_override = hl_mat
	_highlight_ring.visible = false
	add_child(_highlight_ring)

	# Focus Target ring (amber)
	_focus_ring = MeshInstance3D.new()
	var foc_torus := TorusMesh.new()
	foc_torus.inner_radius = 0.78 * s
	foc_torus.outer_radius = 0.90 * s
	_focus_ring.mesh = foc_torus
	_focus_ring.position = Vector3(0.0, 0.10, 0.0)
	var foc_mat := StandardMaterial3D.new()
	foc_mat.albedo_color = Color("#ED9250")
	foc_mat.emission_enabled = true
	foc_mat.emission = Color("#ED9250")
	foc_mat.emission_energy_multiplier = 1.4
	_focus_ring.material_override = foc_mat
	_focus_ring.visible = false
	add_child(_focus_ring)

	# 3D Casting Indicator ring (visible while preparing an EX Skill)
	_cast_ring = MeshInstance3D.new()
	var cast_torus := TorusMesh.new()
	cast_torus.inner_radius = 0.70 * s
	cast_torus.outer_radius = 0.94 * s
	_cast_ring.mesh = cast_torus
	_cast_ring.position = Vector3(0.0, 0.18, 0.0)
	var cast_mat := StandardMaterial3D.new()
	cast_mat.albedo_color = Color("#7953B5")
	cast_mat.emission_enabled = true
	cast_mat.emission = Color("#7953B5")
	cast_mat.emission_energy_multiplier = 2.0
	_cast_ring.material_override = cast_mat
	_cast_ring.visible = false
	add_child(_cast_ring)

	# Raycast pick collider for mouse targeting & Focus Target
	_pick_area = Area3D.new()
	_pick_area.name = "PickArea"
	_pick_area.collision_layer = 2
	_pick_area.collision_mask = 0
	var col_shape := CollisionShape3D.new()
	var cap_shape := CapsuleShape3D.new()
	cap_shape.radius = 0.65 * s
	cap_shape.height = 1.9 * s
	col_shape.shape = cap_shape
	col_shape.position = Vector3(0.0, 0.95 * s, 0.0)
	_pick_area.add_child(col_shape)
	_pick_area.set_meta("combat_unit", self)
	add_child(_pick_area)

func _build_weapon_prop(s: float) -> void:
	_weapon_pivot = Node3D.new()
	_weapon_pivot.name = "WeaponPivot"
	_weapon_pivot.position = Vector3(0.36 * s, 0.90 * s, 0.15 * s)
	_body_pivot.add_child(_weapon_pivot)

	var weapon := MeshInstance3D.new()
	var w_mat := StandardMaterial3D.new()
	w_mat.albedo_color = unit_data.secondary_color
	w_mat.metallic = 0.35
	w_mat.roughness = 0.25

	match unit_data.unit_class:
		CombatEnums.UnitClass.FIGHTER:
			var blade := BoxMesh.new()
			blade.size = Vector3(0.09 * s, 0.14 * s, 1.05 * s)
			weapon.mesh = blade
			weapon.position = Vector3(0.0, 0.0, 0.42 * s)
		CombatEnums.UnitClass.ARCHER:
			var bow := BoxMesh.new()
			bow.size = Vector3(0.10 * s, 0.95 * s, 0.14 * s)
			weapon.mesh = bow
			weapon.position = Vector3(0.0, 0.08 * s, 0.32 * s)
		CombatEnums.UnitClass.MAGE:
			var staff := CylinderMesh.new()
			staff.top_radius = 0.06 * s
			staff.bottom_radius = 0.04 * s
			staff.height = 1.55 * s
			weapon.mesh = staff
			weapon.position = Vector3(0.04 * s, 0.08 * s, 0.16 * s)
			w_mat.albedo_color = Color("#7953B5")
			w_mat.emission_enabled = true
			w_mat.emission = Color("#7953B5")
			w_mat.emission_energy_multiplier = 0.7
		CombatEnums.UnitClass.TANK, CombatEnums.UnitClass.GUARDIAN:
			_weapon_pivot.position = Vector3(0.0, 0.88 * s, 0.48 * s)
			var shield := BoxMesh.new()
			shield.size = Vector3(0.65 * s, 0.95 * s, 0.14 * s)
			weapon.mesh = shield
			weapon.position = Vector3.ZERO
			w_mat.albedo_color = unit_data.primary_color.lightened(0.2)
		_:
			var dagger := BoxMesh.new()
			dagger.size = Vector3(0.08 * s, 0.08 * s, 0.65 * s)
			weapon.mesh = dagger
			weapon.position = Vector3(0.0, -0.05 * s, 0.25 * s)

	weapon.material_override = w_mat
	_weapon_pivot.add_child(weapon)

## Applies clean Anime Toon shading to imported .glb materials (preserving their embedded baseColorTexture)
## and registers them for hit-flash feedback.
func _apply_toon_style_to_imported_model(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mesh := mi.mesh
		if mesh != null:
			for surf_idx in range(mesh.get_surface_count()):
				var mat := mi.get_active_material(surf_idx)
				if mat is StandardMaterial3D:
					var dup := mat.duplicate() as StandardMaterial3D
					dup.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
					dup.specular_mode = BaseMaterial3D.SPECULAR_TOON
					dup.roughness = 0.78
					dup.metallic = 0.0
					mi.set_surface_override_material(surf_idx, dup)
					_flash_materials.append(dup)
	for child in node.get_children():
		_apply_toon_style_to_imported_model(child)

## Auto-scales and grounds any imported .glb/.tscn character model so its feet sit at y=0
## and its height matches our ~1.95m Semi-Chibi battlefield scale.
func _normalize_imported_model(model_root: Node3D, target_height: float) -> void:
	var aabb := _compute_combined_aabb(model_root)
	if aabb.size.y > 0.001:
		var scale_factor := target_height / aabb.size.y
		model_root.scale = Vector3.ONE * scale_factor
		# Ground bottom of model to y = 0.04 (above faction base ring)
		model_root.position = Vector3(
			-aabb.get_center().x * scale_factor,
			-aabb.position.y * scale_factor + 0.04,
			-aabb.get_center().z * scale_factor
		)

func _compute_combined_aabb(node: Node) -> AABB:
	var result := AABB()
	var has_aabb := false
	if node is VisualInstance3D:
		var local_aabb: AABB = (node as VisualInstance3D).get_aabb()
		if local_aabb.size.length_squared() > 0.0001:
			result = (node as Node3D).transform * local_aabb
			has_aabb = true
	for child in node.get_children():
		var child_aabb := _compute_combined_aabb(child)
		if child_aabb.size.length_squared() > 0.0001:
			if child is Node3D:
				child_aabb = (child as Node3D).transform * child_aabb
			if has_aabb:
				result = result.merge(child_aabb)
			else:
				result = child_aabb
				has_aabb = true
	return result
