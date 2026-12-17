class_name VFXController
extends Node
## Presentation-only VFX & Projectile Controller subscribed to CombatEvents.
## Zero simulation coupling — swapping or upgrading VFX never touches damage logic.

var vfx_container: Node3D
var battlefield: Battlefield3D
var config: BattleConfig

var _active_effects: Array[Dictionary] = []

func setup(p_battlefield: Battlefield3D, p_config: BattleConfig) -> void:
	battlefield = p_battlefield
	vfx_container = p_battlefield.vfx_container
	config = p_config

	if not CombatEvents.projectile_launched.is_connected(_on_projectile_launched):
		CombatEvents.projectile_launched.connect(_on_projectile_launched)
	if not CombatEvents.skill_cast.is_connected(_on_skill_cast):
		CombatEvents.skill_cast.connect(_on_skill_cast)
	if not CombatEvents.hit_landed.is_connected(_on_hit_landed):
		CombatEvents.hit_landed.connect(_on_hit_landed)
	if not CombatEvents.heal_applied.is_connected(_on_heal_applied):
		CombatEvents.heal_applied.connect(_on_heal_applied)
	if not CombatEvents.shield_applied.is_connected(_on_shield_applied):
		CombatEvents.shield_applied.connect(_on_shield_applied)

func clear_all() -> void:
	for fx in _active_effects:
		var node: Node = fx.get("node", null)
		if is_instance_valid(node):
			node.queue_free()
	_active_effects.clear()

func _process(delta: float) -> void:
	for i in range(_active_effects.size() - 1, -1, -1):
		var fx: Dictionary = _active_effects[i]
		var node: Node3D = fx["node"]
		if not is_instance_valid(node):
			_active_effects.remove_at(i)
			continue
		fx["elapsed"] = float(fx["elapsed"]) + delta
		var t: float = clampf(float(fx["elapsed"]) / maxf(0.01, float(fx["duration"])), 0.0, 1.0)
		var kind: String = fx["kind"]

		if kind == "projectile":
			var start_p: Vector3 = fx["start"]
			var end_p: Vector3 = fx["end"]
			var raw_target = fx.get("target_unit", null)
			if is_instance_valid(raw_target) and raw_target is Node3D:
				end_p = (raw_target as Node3D).global_position + Vector3(0, 1.0, 0)
				fx["end"] = end_p
			node.global_position = start_p.lerp(end_p, t)
			if node.global_position.distance_squared_to(end_p) > 0.01:
				var up_vec := Vector3.UP
				var dir_to_end := (end_p - node.global_position).normalized()
				if absf(dir_to_end.dot(up_vec)) > 0.99:
					up_vec = Vector3.FORWARD
				node.look_at(end_p, up_vec)
		elif kind == "expand_fade":
			var s_from: float = float(fx["scale_from"])
			var s_to: float = float(fx["scale_to"])
			var s := lerpf(s_from, s_to, ease(t, 0.35))
			node.scale = Vector3(s, 1.0, s)
			var mat: StandardMaterial3D = fx.get("mat", null)
			if mat != null:
				mat.albedo_color.a = lerpf(float(fx["alpha_start"]), 0.0, t)

		if t >= 1.0:
			node.queue_free()
			_active_effects.remove_at(i)

func _on_projectile_launched(_source: Node, target: Node, start_pos: Vector3, target_pos: Vector3, color: Color, speed: float, is_skill: bool) -> void:
	if vfx_container == null:
		return
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.14, 0.14, 1.05) if is_skill else Vector3(0.08, 0.08, 0.55)
	mesh_inst.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0 if is_skill else 1.2
	mesh_inst.material_override = mat
	vfx_container.add_child(mesh_inst)
	mesh_inst.global_position = start_pos

	var travel := clampf(start_pos.distance_to(target_pos) / maxf(1.0, speed), 0.08, 0.75)
	_active_effects.append({
		"kind": "projectile",
		"node": mesh_inst,
		"start": start_pos,
		"end": target_pos,
		"target_unit": target,
		"elapsed": 0.0,
		"duration": travel,
	})

func _on_skill_cast(caster: Node, skill: SkillData, target_pos: Vector3, _target_unit: Node) -> void:
	if vfx_container == null or skill == null:
		return
	var u_size: float = config.battle_unit_size

	match skill.targeting_type:
		CombatEnums.TargetingType.DIRECTIONAL_CONE:
			if caster is Node3D:
				_spawn_ring_burst(caster.global_position + Vector3(0, 0.35, 0), skill.skill_reach * u_size, skill.accent_color, 0.38, 0.65)
				battlefield.add_camera_shake(0.16)
		CombatEnums.TargetingType.CIRCULAR_GROUND:
			_spawn_ring_burst(Vector3(target_pos.x, 0.2, target_pos.z), skill.effect_radius * u_size, skill.accent_color, 0.85, 0.60)
			battlefield.add_camera_shake(0.22)
		CombatEnums.TargetingType.SINGLE_ENEMY:
			battlefield.add_camera_shake(0.14)

func _on_hit_landed(_source: Node, _target: Node, pos: Vector3, attack_type: CombatEnums.AttackType, is_skill: bool) -> void:
	var col := CombatEnums.attack_type_color(attack_type)
	_spawn_ring_burst(pos, 1.35 if is_skill else 0.55, col, 0.28 if is_skill else 0.16, 0.75)
	if is_skill:
		battlefield.add_camera_shake(0.18)

func _on_heal_applied(_source: Node, target: Node, _amount: float) -> void:
	if target is Node3D:
		_spawn_ring_burst(target.global_position + Vector3(0, 0.25, 0), 1.4, Color("#79BCE0"), 0.55, 0.65)

func _on_shield_applied(_source: Node, target: Node, _amount: float, _duration: float, _skill_id: String) -> void:
	if target is Node3D:
		_spawn_ring_burst(target.global_position + Vector3(0, 0.3, 0), 1.8, Color("#D979A5"), 0.50, 0.72)

func _spawn_ring_burst(pos: Vector3, radius: float, color: Color, duration: float, alpha: float) -> void:
	if vfx_container == null:
		return
	var mesh_inst := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.08
	mesh_inst.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.4
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh_inst.material_override = mat
	vfx_container.add_child(mesh_inst)
	mesh_inst.global_position = pos

	_active_effects.append({
		"kind": "expand_fade",
		"node": mesh_inst,
		"mat": mat,
		"scale_from": 0.25,
		"scale_to": 1.15,
		"alpha_start": alpha,
		"elapsed": 0.0,
		"duration": duration,
	})
