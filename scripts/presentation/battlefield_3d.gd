class_name Battlefield3D
extends Node3D
## 3D Modern Fantasy Stylized Arena with Dynamic Dragon Traveler Oblique Battle Camera,
## 3x3 Dual Formation Grid Markers, and Raycast Picking helpers.

var config: BattleConfig
var camera_config: CameraConfig
var formation_manager: FormationManager

var camera: Camera3D
var units_container: Node3D
var vfx_container: Node3D
var _grid_markers_root: Node3D
var _player_markers: Dictionary = {}
var _enemy_markers: Dictionary = {}

# Dynamic Battle Camera state
var _tracked_center: Vector3 = Vector3.ZERO
var _current_focus: Vector3 = Vector3.ZERO
var _desired_distance: float = 20.5
var _current_distance: float = 20.5
var _shake_intensity: float = 0.0
var _shake_decay: float = 12.0

var _battle_state: CombatEnums.BattleState = CombatEnums.BattleState.PRE_BATTLE
var _is_aiming_skill: bool = false
var _skill_scene_focus_unit: Node3D = null
var _tracked_units_provider: Callable = Callable()

func setup(p_config: BattleConfig, p_formation: FormationManager, p_camera_config: CameraConfig = null) -> void:
	config = p_config
	formation_manager = p_formation
	camera_config = p_camera_config if p_camera_config != null else CameraConfig.new()
	_build_environment()
	_build_arena_floor()
	_build_camera()

	units_container = Node3D.new()
	units_container.name = "UnitsContainer"
	add_child(units_container)

	vfx_container = Node3D.new()
	vfx_container.name = "VFXContainer"
	add_child(vfx_container)

	_build_formation_grid_markers()
	snap_camera_to_formation()

	if not CombatEvents.skill_scene_started.is_connected(_on_skill_scene_started):
		CombatEvents.skill_scene_started.connect(_on_skill_scene_started)
	if not CombatEvents.skill_scene_ended.is_connected(_on_skill_scene_ended):
		CombatEvents.skill_scene_ended.connect(_on_skill_scene_ended)

func _on_skill_scene_started(caster: Node, _skill: SkillData, _duration: float) -> void:
	# Only zoom to on-field CombatUnits; off-field SupportUnits keep the battlefield camera steady
	if caster is CombatUnit and is_instance_valid(caster):
		_skill_scene_focus_unit = caster as Node3D
	else:
		_skill_scene_focus_unit = null

func _on_skill_scene_ended(_caster: Node, _skill: SkillData) -> void:
	_skill_scene_focus_unit = null

func set_tracked_units_provider(provider: Callable) -> void:
	_tracked_units_provider = provider

func set_battle_phase(state: CombatEnums.BattleState) -> void:
	_battle_state = state
	if state == CombatEnums.BattleState.PRE_BATTLE:
		_tracked_center = Vector3.ZERO
		_desired_distance = camera_config.formation_distance

func set_aiming_skill(aiming: bool) -> void:
	_is_aiming_skill = aiming

func snap_camera_to_formation() -> void:
	_tracked_center = Vector3.ZERO
	_current_focus = camera_config.target_offset
	_desired_distance = camera_config.formation_distance
	_current_distance = camera_config.formation_distance
	_apply_camera_transform()

func reset_camera_to_defaults() -> void:
	camera_config.reset_to_defaults()
	if _battle_state == CombatEnums.BattleState.PRE_BATTLE:
		snap_camera_to_formation()
	else:
		_desired_distance = camera_config.manual_distance
		_apply_camera_transform()

func get_current_distance() -> float:
	return _current_distance

func add_camera_shake(amount: float) -> void:
	_shake_intensity = minf(0.55, _shake_intensity + amount)

func _process(delta: float) -> void:
	if camera == null or camera_config == null:
		return

	_update_dynamic_camera(delta)

	if _shake_intensity > 0.01:
		_shake_intensity = maxf(0.0, _shake_intensity - _shake_decay * delta)
	else:
		_shake_intensity = 0.0

	_apply_camera_transform()

func _update_dynamic_camera(delta: float) -> void:
	# M03D: Short EX Skill Scene close-up zoom on on-field CombatUnit caster
	if _skill_scene_focus_unit != null and is_instance_valid(_skill_scene_focus_unit):
		var focus_target: Vector3 = _skill_scene_focus_unit.global_position + Vector3(0.0, 1.15, 0.0)
		var zoom_in_dist: float = 6.2
		var t_in := 1.0 - exp(-11.0 * delta)
		_current_focus = _current_focus.lerp(focus_target, t_in)
		_current_distance = lerpf(_current_distance, zoom_in_dist, t_in)
		return

	# Phase 4: Target Selection — keep camera rock-steady while aiming an EX Skill
	if _is_aiming_skill:
		return

	# Phase 5: Battle End — stop tracking and hold Result View
	if _battle_state == CombatEnums.BattleState.VICTORY or _battle_state == CombatEnums.BattleState.DEFEAT:
		return

	var target_focus: Vector3 = camera_config.target_offset
	var target_dist: float = camera_config.formation_distance

	if _battle_state == CombatEnums.BattleState.PRE_BATTLE:
		# Phase 1: Formation Phase — show entire battlefield & both formations
		_tracked_center = Vector3.ZERO
		target_focus = camera_config.target_offset
		target_dist = camera_config.formation_distance if camera_config.auto_zoom else camera_config.manual_distance
	else:
		# Phase 2 & 3: Battle Start & During Battle — track alive Combat Units ONLY
		# (Explicitly ignores Projectiles and off-field Support Units)
		var combat_units: Array = _tracked_units_provider.call() if _tracked_units_provider.is_valid() else []
		var alive_positions: Array[Vector3] = []
		for u in combat_units:
			if u is CombatUnit and is_instance_valid(u) and u.is_alive():
				alive_positions.append(u.global_position)

		if not alive_positions.is_empty():
			var min_p: Vector3 = alive_positions[0]
			var max_p: Vector3 = alive_positions[0]
			for p in alive_positions:
				min_p.x = minf(min_p.x, p.x)
				min_p.z = minf(min_p.z, p.z)
				max_p.x = maxf(max_p.x, p.x)
				max_p.z = maxf(max_p.z, p.z)

			var raw_center := Vector3((min_p.x + max_p.x) * 0.5, 0.0, (min_p.z + max_p.z) * 0.5)
			raw_center.x = clampf(raw_center.x, camera_config.bounds_x.x, camera_config.bounds_x.y)
			raw_center.z = clampf(raw_center.z, camera_config.bounds_z.x, camera_config.bounds_z.y)

			# Auto Tracking with Dead Zone & Hysteresis
			if camera_config.auto_tracking:
				var diff := Vector3(raw_center.x - _tracked_center.x, 0.0, raw_center.z - _tracked_center.z)
				var d := diff.length()
				if d > camera_config.dead_zone:
					# Move tracked center just enough to keep raw_center inside the dead zone edge
					_tracked_center += diff.normalized() * (d - camera_config.dead_zone)
					_tracked_center.x = clampf(_tracked_center.x, camera_config.bounds_x.x, camera_config.bounds_x.y)
					_tracked_center.z = clampf(_tracked_center.z, camera_config.bounds_z.x, camera_config.bounds_z.y)
			else:
				_tracked_center = Vector3.ZERO

			target_focus = _tracked_center + camera_config.target_offset

			# Auto Zoom based on projected spread of alive Combat Units + Screen Safe Area
			if camera_config.auto_zoom:
				var computed_dist := _compute_fit_distance(alive_positions, _tracked_center)
				if absf(computed_dist - _desired_distance) > camera_config.zoom_dead_zone:
					_desired_distance = computed_dist
				target_dist = clampf(_desired_distance, camera_config.min_zoom, camera_config.max_zoom)
			else:
				_desired_distance = camera_config.manual_distance
				target_dist = clampf(camera_config.manual_distance, camera_config.min_zoom, camera_config.max_zoom)
		else:
			target_focus = _tracked_center + camera_config.target_offset
			target_dist = clampf(_desired_distance, camera_config.min_zoom, camera_config.max_zoom)

	# Smooth exponential damping for Position and Zoom
	var pos_t := 1.0 - exp(-maxf(0.1, camera_config.tracking_speed) * delta)
	var zoom_t := 1.0 - exp(-maxf(0.1, camera_config.zoom_speed) * delta)
	_current_focus = _current_focus.lerp(target_focus, pos_t)
	_current_distance = lerpf(_current_distance, target_dist, zoom_t)

## Computes required camera distance so all alive combat units fit comfortably inside the
## Screen Safe Area (accounting for Top Bar and Bottom-Right Skill Cards).
func _compute_fit_distance(positions: Array[Vector3], center: Vector3) -> float:
	var yaw := deg_to_rad(camera_config.yaw_deg)
	var pitch := deg_to_rad(camera_config.pitch_deg)
	var offset_dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)).normalized()
	var forward := -offset_dir
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward).normalized()

	var max_right_extent: float = 2.6
	var max_up_extent: float = 2.0
	for p in positions:
		var rel := Vector3(p.x - center.x, 1.0, p.z - center.z)
		max_right_extent = maxf(max_right_extent, absf(rel.dot(right)) + 1.4)
		max_up_extent = maxf(max_up_extent, absf(rel.dot(up)) + 1.6)

	var vp_size := get_viewport().get_visible_rect().size
	var aspect := vp_size.x / maxf(1.0, vp_size.y)
	var v_fov_rad := deg_to_rad(clampf(camera_config.fov_deg, 18.0, 75.0))
	var tan_half_v := tan(v_fov_rad * 0.5)
	var tan_half_h := tan_half_v * aspect

	# Safe Area factors: reserve space for Bottom-Right Skill Cards & Top Bar
	var safe_h_ratio: float = 0.80
	var safe_v_ratio: float = 0.68

	var dist_h := (max_right_extent * camera_config.screen_padding) / maxf(0.1, tan_half_h * safe_h_ratio)
	var dist_v := (max_up_extent * camera_config.screen_padding) / maxf(0.1, tan_half_v * safe_v_ratio)
	return clampf(maxf(dist_h, dist_v), camera_config.min_zoom, camera_config.max_zoom)

func _apply_camera_transform() -> void:
	if camera == null or camera_config == null:
		return
	camera.fov = clampf(camera_config.fov_deg, 18.0, 75.0)
	var yaw := deg_to_rad(camera_config.yaw_deg)
	var pitch := deg_to_rad(clampf(camera_config.pitch_deg, 12.0, 80.0))
	var offset_dir := Vector3(
		sin(yaw) * cos(pitch),
		sin(pitch),
		cos(yaw) * cos(pitch)
	).normalized()

	var shake_vec := Vector3.ZERO
	if _shake_intensity > 0.01:
		shake_vec = Vector3(
			randf_range(-_shake_intensity, _shake_intensity),
			randf_range(-_shake_intensity * 0.5, _shake_intensity * 0.5),
			0.0
		)

	camera.position = _current_focus + offset_dir * _current_distance + shake_vec
	camera.look_at(_current_focus, Vector3.UP)

func set_formation_grid_visible(show_player: bool, show_enemy: bool) -> void:
	for m in _player_markers.values():
		m.visible = show_player
	for m in _enemy_markers.values():
		m.visible = show_enemy

func raycast_ground(screen_pos: Vector2) -> Dictionary:
	if camera == null:
		return { "hit": false, "position": Vector3.ZERO }
	var ray_origin := camera.project_ray_origin(screen_pos)
	var ray_dir := camera.project_ray_normal(screen_pos)
	if absf(ray_dir.y) < 0.0001:
		return { "hit": false, "position": Vector3.ZERO }
	var t := -ray_origin.y / ray_dir.y
	if t < 0.0:
		return { "hit": false, "position": Vector3.ZERO }
	var pos := ray_origin + ray_dir * t
	pos.y = 0.0
	return { "hit": true, "position": pos }

func raycast_unit(screen_pos: Vector2) -> CombatUnit:
	if camera == null:
		return null
	var space := get_world_3d().direct_space_state
	var origin := camera.project_ray_origin(screen_pos)
	var end := origin + camera.project_ray_normal(screen_pos) * 160.0
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = 2
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var col: Object = hit.get("collider", null)
		if col != null and col.has_meta("combat_unit"):
			var unit = col.get_meta("combat_unit")
			if unit is CombatUnit and is_instance_valid(unit) and unit.is_alive():
				return unit
	return null

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#24202D")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#EAE6F5")
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "KeyLight"
	sun.light_energy = 1.25
	sun.light_color = Color("#FFF9F0")
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.light_energy = 0.45
	fill.light_color = Color("#B8A4E6")
	fill.rotation_degrees = Vector3(-35.0, -145.0, 0.0)
	add_child(fill)

func _build_arena_floor() -> void:
	# Main stylized courtyard floor (Modern Fantasy Charcoal + Soft White trim)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "ArenaFloor"
	var box := BoxMesh.new()
	box.size = Vector3(56.0, 0.4, 24.0)
	floor_mesh.mesh = box
	floor_mesh.position = Vector3(0.0, -0.2, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#34303E")
	mat.roughness = 0.78
	floor_mesh.material_override = mat
	add_child(floor_mesh)

	# Inner bright stone court
	var inner := MeshInstance3D.new()
	var inner_box := BoxMesh.new()
	inner_box.size = Vector3(50.0, 0.04, 19.6)
	inner.mesh = inner_box
	inner.position = Vector3(0.0, 0.01, 0.0)
	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = Color("#423D50")
	inner_mat.roughness = 0.72
	inner.material_override = inner_mat
	add_child(inner)

	# Center divider line (Violet brand accent)
	var divider := MeshInstance3D.new()
	var div_box := BoxMesh.new()
	div_box.size = Vector3(0.20, 0.06, 19.6)
	divider.mesh = div_box
	divider.position = Vector3(0.0, 0.02, 0.0)
	var div_mat := StandardMaterial3D.new()
	div_mat.albedo_color = Color("#7953B5")
	div_mat.emission_enabled = true
	div_mat.emission = Color("#7953B5")
	div_mat.emission_energy_multiplier = 0.5
	divider.material_override = div_mat
	add_child(divider)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "BattleCamera"
	add_child(camera)
	camera.current = true
	_apply_camera_transform()

func _build_formation_grid_markers() -> void:
	_grid_markers_root = Node3D.new()
	_grid_markers_root.name = "FormationGridMarkers"
	add_child(_grid_markers_root)

	# Separate spaced pads (tile_size = 70% of battle_unit_size -> ~1.08m clear gap between every tile!)
	var tile_size: float = config.battle_unit_size * 0.70
	var p_line_col := Color(0.22, 0.78, 0.56, 0.78)
	var e_line_col := Color(0.88, 0.36, 0.44, 0.76)

	for col in range(FormationManager.COLS):
		for row in range(FormationManager.ROWS):
			var slot := Vector2i(col, row)
			var p_pos := formation_manager.get_slot_world_position(CombatEnums.Faction.PLAYER, slot)
			var e_pos := formation_manager.get_slot_world_position(CombatEnums.Faction.ENEMY, slot)
			_player_markers[slot] = _create_spaced_slot_pad(p_pos, tile_size, Color(0.145, 0.588, 0.420, 0.16), p_line_col)
			_enemy_markers[slot] = _create_spaced_slot_pad(e_pos, tile_size, Color(0.784, 0.294, 0.353, 0.16), e_line_col)

## Creates an individual framed square pad with clear spacing from adjacent slots.
func _create_spaced_slot_pad(pos: Vector3, tile_size: float, fill_color: Color, border_color: Color) -> Node3D:
	var pad_root := Node3D.new()
	pad_root.position = Vector3(pos.x, 0.0, pos.z)
	_grid_markers_root.add_child(pad_root)

	# Subtle translucent inner tile fill
	var fill := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(tile_size, tile_size)
	fill.mesh = plane
	fill.position = Vector3(0.0, 0.045, 0.0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = fill_color
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.roughness = 0.5
	fill.material_override = fmat
	pad_root.add_child(fill)

	# Crisp glowing 4-sided border frame around this individual slot
	var thickness: float = 0.085
	var half: float = tile_size * 0.5
	var line_y: float = 0.055
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = border_color
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.emission_enabled = true
	bmat.emission = Color(border_color.r, border_color.g, border_color.b, 1.0)
	bmat.emission_energy_multiplier = 0.65
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Left & Right edges
	for sx in [-half, half]:
		var edge := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(thickness, 0.02, tile_size + thickness)
		edge.mesh = box
		edge.position = Vector3(sx, line_y, 0.0)
		edge.material_override = bmat
		pad_root.add_child(edge)

	# Top & Bottom edges
	for sz in [-half, half]:
		var edge := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(tile_size + thickness, 0.02, thickness)
		edge.mesh = box
		edge.position = Vector3(0.0, line_y, sz)
		edge.material_override = bmat
		pad_root.add_child(edge)

	return pad_root
