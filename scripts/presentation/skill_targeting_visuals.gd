class_name SkillTargetingVisuals
extends Node3D
## 3D Visual Indicators for all 5 EX Skill Targeting Types:
## - Cast Range ring around caster
## - Directional Cone AoE (Shepherd's Arc)
## - Circular Ground AoE (Violet Mist)
## - Single Target Reticle (Thorn Shot / Dewdrop Balm)
## - Self Ring (Pink Warden)

var config: BattleConfig

var _cast_range_mesh: MeshInstance3D
var _area_mesh: MeshInstance3D
var _reticle_mesh: MeshInstance3D

var _range_mat: StandardMaterial3D
var _area_mat: StandardMaterial3D
var _reticle_mat: StandardMaterial3D

func setup(p_config: BattleConfig) -> void:
	config = p_config
	_range_mat = _make_mat(Color(0.97, 0.97, 0.96, 0.28))
	_area_mat = _make_mat(Color(0.145, 0.588, 0.420, 0.42))
	_reticle_mat = _make_mat(Color(0.145, 0.588, 0.420, 0.65))

	_cast_range_mesh = MeshInstance3D.new()
	_cast_range_mesh.material_override = _range_mat
	_cast_range_mesh.visible = false
	add_child(_cast_range_mesh)

	_area_mesh = MeshInstance3D.new()
	_area_mesh.material_override = _area_mat
	_area_mesh.visible = false
	add_child(_area_mesh)

	_reticle_mesh = MeshInstance3D.new()
	_reticle_mesh.material_override = _reticle_mat
	_reticle_mesh.visible = false
	add_child(_reticle_mesh)

func hide_all() -> void:
	if _cast_range_mesh: _cast_range_mesh.visible = false
	if _area_mesh: _area_mesh.visible = false
	if _reticle_mesh: _reticle_mesh.visible = false

func update_preview(caster: Node, skill: SkillData, validation: Dictionary) -> void:
	if caster == null or skill == null or validation.is_empty():
		hide_all()
		return

	var u_size: float = config.battle_unit_size
	var valid: bool = validation.get("valid", false)
	var base_color: Color = skill.accent_color if valid else Color("#E05A5A")
	_area_mat.albedo_color = Color(base_color.r, base_color.g, base_color.b, 0.42)
	_area_mat.emission = base_color
	_reticle_mat.albedo_color = Color(base_color.r, base_color.g, base_color.b, 0.72)
	_reticle_mat.emission = base_color

	var caster_pos: Vector3 = caster.global_position if caster is Node3D else Vector3.ZERO
	caster_pos.y = 0.08

	# Cast Range ring (for non-global, non-self, non-cone skills)
	if not skill.is_global_range and skill.cast_range > 0.0 and skill.targeting_type in [
		CombatEnums.TargetingType.SINGLE_ENEMY,
		CombatEnums.TargetingType.SINGLE_ALLY,
		CombatEnums.TargetingType.CIRCULAR_GROUND,
	]:
		var r_world: float = skill.cast_range * u_size
		_cast_range_mesh.mesh = _build_ring_mesh(maxf(0.2, r_world - 0.14), r_world, 48)
		_cast_range_mesh.global_position = caster_pos
		_cast_range_mesh.visible = true
	else:
		_cast_range_mesh.visible = false

	_area_mesh.visible = false
	_reticle_mesh.visible = false

	match skill.targeting_type:
		CombatEnums.TargetingType.DIRECTIONAL_CONE:
			var reach_world: float = skill.skill_reach * u_size
			var dir: Vector3 = validation.get("direction", Vector3.RIGHT)
			_area_mesh.mesh = _build_cone_mesh(reach_world, skill.effect_angle_deg, 24)
			_area_mesh.global_position = caster_pos + Vector3(0.0, 0.02, 0.0)
			_area_mesh.rotation = Vector3(0.0, atan2(dir.x, dir.z), 0.0)
			_area_mesh.visible = true

		CombatEnums.TargetingType.CIRCULAR_GROUND:
			var rad_world: float = skill.effect_radius * u_size
			var pos: Vector3 = validation.get("resolved_pos", caster_pos)
			_area_mesh.mesh = _build_disc_mesh(rad_world, 36)
			_area_mesh.global_position = Vector3(pos.x, 0.10, pos.z)
			_area_mesh.rotation = Vector3.ZERO
			_area_mesh.visible = true

		CombatEnums.TargetingType.SINGLE_ENEMY, CombatEnums.TargetingType.SINGLE_ALLY:
			var pos: Vector3 = validation.get("resolved_pos", caster_pos)
			_reticle_mesh.mesh = _build_ring_mesh(0.65, 0.95, 28)
			_reticle_mesh.global_position = Vector3(pos.x, 0.12, pos.z)
			_reticle_mesh.visible = true

		CombatEnums.TargetingType.SELF:
			_reticle_mesh.mesh = _build_ring_mesh(0.8, 1.25, 32)
			_reticle_mesh.global_position = caster_pos + Vector3(0.0, 0.04, 0.0)
			_reticle_mesh.visible = true

func _make_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(col.r, col.g, col.b, 1.0)
	m.emission_energy_multiplier = 0.85
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _build_ring_mesh(inner_r: float, outer_r: float, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var p0 := Vector3(sin(a0) * inner_r, 0.0, cos(a0) * inner_r)
		var p1 := Vector3(sin(a0) * outer_r, 0.0, cos(a0) * outer_r)
		var p2 := Vector3(sin(a1) * outer_r, 0.0, cos(a1) * outer_r)
		var p3 := Vector3(sin(a1) * inner_r, 0.0, cos(a1) * inner_r)
		st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(p2)
		st.add_vertex(p0); st.add_vertex(p2); st.add_vertex(p3)
	return st.commit()

func _build_disc_mesh(radius: float, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3.ZERO
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		st.add_vertex(center)
		st.add_vertex(Vector3(sin(a0) * radius, 0.0, cos(a0) * radius))
		st.add_vertex(Vector3(sin(a1) * radius, 0.0, cos(a1) * radius))
	return st.commit()

func _build_cone_mesh(reach: float, angle_deg: float, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_rad := deg_to_rad(angle_deg * 0.5)
	var origin := Vector3.ZERO
	for i in range(segments):
		var t0 := float(i) / float(segments)
		var t1 := float(i + 1) / float(segments)
		var a0 := lerpf(-half_rad, half_rad, t0)
		var a1 := lerpf(-half_rad, half_rad, t1)
		st.add_vertex(origin)
		st.add_vertex(Vector3(sin(a0) * reach, 0.0, cos(a0) * reach))
		st.add_vertex(Vector3(sin(a1) * reach, 0.0, cos(a1) * reach))
	return st.commit()
