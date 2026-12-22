class_name Battlefield2D
extends Node2D
## 2D Modern Fantasy Battlefield (M2D-01 — Priconne / Azur Lane / Blue Archive wide view).
## - Free X/Y depth arena (NO 3x3 Formation Grid, NO 3D Orbit Camera).
## - units_container has y_sort_enabled = true for clean 2D depth ordering.
## - Wide Camera2D centered on the battlefield with smooth M03D EX Skill zoom-in & screen shake.

var config: BattleConfig
var camera: Camera2D
var units_container: Node2D
var vfx_container: Node2D
var _backdrop: Node2D

var _base_cam_pos: Vector2 = Vector2(0.0, 340.0)
var _base_cam_zoom: Vector2 = Vector2.ONE
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0

# T03-02 Continuous Battlefield & Horizontal Camera Scroll
var world_min_x: float = -540.0
var world_max_x: float = 540.0
var _camera_follow_enabled: bool = false
var _follow_units: Array = []
var _cam_half_view_w: float = 576.0
var _cam_lookahead_x: float = 120.0

# M03D Short EX Skill Scene zoom state
var _skill_scene_active: bool = false
var _skill_scene_focus_pos: Vector2 = Vector2.ZERO
var _aiming_skill: bool = false

func setup(p_config: BattleConfig) -> void:
	config = p_config
	_build_backdrop()
	_build_layers()
	_build_camera()
	_connect_events()

func _connect_events() -> void:
	if not CombatEvents.skill_scene_started.is_connected(_on_skill_scene_started):
		CombatEvents.skill_scene_started.connect(_on_skill_scene_started)
	if not CombatEvents.skill_scene_ended.is_connected(_on_skill_scene_ended):
		CombatEvents.skill_scene_ended.connect(_on_skill_scene_ended)

func _build_backdrop() -> void:
	_backdrop = _ModernFantasyArena2D.new()
	_backdrop.name = "ArenaBackdrop"
	_backdrop.config = config
	_backdrop.z_index = -10
	add_child(_backdrop)

func _build_layers() -> void:
	units_container = Node2D.new()
	units_container.name = "Units"
	units_container.y_sort_enabled = true
	units_container.z_index = 0
	add_child(units_container)

	vfx_container = Node2D.new()
	vfx_container.name = "VFX"
	vfx_container.z_index = 15
	add_child(vfx_container)

func _build_camera() -> void:
	camera = Camera2D.new()
	camera.name = "BattleCamera2D"
	camera.enabled = true
	camera.position = _base_cam_pos
	camera.zoom = _base_cam_zoom
	add_child(camera)

func _on_skill_scene_started(caster: Node, _skill: SkillData, _duration: float) -> void:
	# Support units (Hitomi) stay off-field -> show cut-in without zooming camera to a unit
	if caster is CombatUnit and is_instance_valid(caster):
		_skill_scene_active = true
		_skill_scene_focus_pos = (caster as CombatUnit).global_position + Vector2(0.0, -34.0)
	else:
		_skill_scene_active = false

func _on_skill_scene_ended(_caster: Node, _skill: SkillData) -> void:
	_skill_scene_active = false

func set_aiming_skill(aiming: bool) -> void:
	_aiming_skill = aiming

func set_battle_phase(_state: CombatEnums.BattleState) -> void:
	pass

func trigger_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_timer = maxf(_shake_timer, duration)

## Expands or resets the single 2D Battlefield Scene bounds for Continuous Multi-Block Stages (T03-02).
func set_continuous_world_bounds(p_min_x: float, p_max_x: float, follow_units: Array = [], snap_x: float = NAN) -> void:
	world_min_x = p_min_x
	world_max_x = maxf(p_min_x + 1080.0, p_max_x)
	_follow_units = follow_units
	_camera_follow_enabled = (world_max_x - world_min_x) > 1120.0
	if _backdrop != null:
		(_backdrop as _ModernFantasyArena2D).world_min_x = world_min_x
		(_backdrop as _ModernFantasyArena2D).world_max_x = world_max_x
		_backdrop.queue_redraw()
	if not is_nan(snap_x) and camera != null:
		var clamped_x := _clamp_camera_x(snap_x)
		_base_cam_pos = Vector2(clamped_x, 340.0)
		camera.position = _base_cam_pos

func reset_world_bounds() -> void:
	world_min_x = config.arena_min_x if config != null else -540.0
	world_max_x = config.arena_max_x if config != null else 540.0
	_camera_follow_enabled = false
	_follow_units.clear()
	_base_cam_pos = Vector2((world_min_x + world_max_x) * 0.5, 340.0)
	if camera != null:
		camera.position = _base_cam_pos
	if _backdrop != null:
		(_backdrop as _ModernFantasyArena2D).world_min_x = world_min_x
		(_backdrop as _ModernFantasyArena2D).world_max_x = world_max_x
		_backdrop.queue_redraw()

func _clamp_camera_x(desired_x: float) -> float:
	var vp := get_viewport()
	var half_w: float = (vp.get_visible_rect().size.x * 0.5) if vp != null else _cam_half_view_w
	var span: float = world_max_x - world_min_x
	if span <= half_w * 2.0:
		return (world_min_x + world_max_x) * 0.5
	return clampf(desired_x, world_min_x + half_w - 40.0, world_max_x - half_w + 40.0)

func _compute_party_camera_x() -> float:
	if not _camera_follow_enabled or _follow_units.is_empty():
		return _base_cam_pos.x
	var sum_x: float = 0.0
	var cnt: int = 0
	for u in _follow_units:
		if u is Node2D and is_instance_valid(u) and u.is_alive():
			sum_x += (u as Node2D).global_position.x
			cnt += 1
	if cnt <= 0:
		return _base_cam_pos.x
	var avg_x: float = sum_x / float(cnt)
	return _clamp_camera_x(avg_x + _cam_lookahead_x)

func _process(delta: float) -> void:
	if camera == null:
		return

	if _camera_follow_enabled and not _aiming_skill and not _skill_scene_active:
		var follow_x := _compute_party_camera_x()
		_base_cam_pos.x = lerpf(_base_cam_pos.x, follow_x, clampf(delta * 5.2, 0.0, 1.0))

	var target_pos: Vector2 = _base_cam_pos
	var target_zoom: Vector2 = _base_cam_zoom
	var lerp_rate: float = 8.0

	if _skill_scene_active:
		target_pos = _skill_scene_focus_pos
		target_zoom = Vector2(1.42, 1.42)
		lerp_rate = 14.0
	elif _aiming_skill:
		target_pos = _base_cam_pos
		target_zoom = _base_cam_zoom
		lerp_rate = 6.0

	var t: float = clampf(delta * lerp_rate, 0.0, 1.0)
	camera.position = camera.position.lerp(target_pos, t)
	camera.zoom = camera.zoom.lerp(target_zoom, t)

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var mag: float = _shake_strength * 14.0
		camera.offset = Vector2(randf_range(-mag, mag), randf_range(-mag, mag))
		if _shake_timer <= 0.0:
			_shake_strength = 0.0
			camera.offset = Vector2.ZERO
	elif camera.offset != Vector2.ZERO:
		camera.offset = Vector2.ZERO

## Converts viewport/screen pixel coordinates into 2D battlefield world coordinates.
func screen_to_world(screen_pos: Vector2) -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return screen_pos
	var inv: Transform2D = vp.get_canvas_transform().affine_inverse()
	return inv * screen_pos

## Converts 2D battlefield world coordinates into viewport/screen pixel coordinates for HUD overlays.
func world_to_screen(world_pos: Vector2) -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return world_pos
	return vp.get_canvas_transform() * world_pos

## Picks the closest alive CombatUnit under a screen point (checks sprite body hitbox).
func pick_unit_at_screen(screen_pos: Vector2, all_units: Array) -> CombatUnit:
	var world_pos := screen_to_world(screen_pos)
	var best: CombatUnit = null
	var best_dist: float = 78.0
	for u in all_units:
		if not (u is CombatUnit) or not is_instance_valid(u) or not u.is_alive():
			continue
		var cu: CombatUnit = u
		var body_center: Vector2 = cu.global_position + Vector2(0.0, -54.0 * cu.unit_data.visual_scale)
		var d: float = world_pos.distance_to(body_center)
		if d < best_dist:
			best_dist = d
			best = cu
	return best


class _ModernFantasyArena2D extends Node2D:
	## Clean Stylized Modern Fantasy 2D Battlefield Backdrop (Supports Extended Continuous Multi-Block Widths)
	var config: BattleConfig
	var world_min_x: float = -540.0
	var world_max_x: float = 540.0

	func _draw() -> void:
		if config == null:
			return
		var min_x: float = world_min_x - 320.0
		var max_x: float = world_max_x + 320.0
		var width: float = max_x - min_x

		# Upper Modern Fantasy Sky / City Plaza Horizon
		draw_rect(Rect2(min_x, -260.0, width, 450.0), Color("#262235"))
		draw_rect(Rect2(min_x, 40.0, width, 150.0), Color("#322C46"))

		# Tiled stylized modern city silhouette spires spanning the full continuous stage width
		var bld_col := Color("#1E1A2B")
		var pattern_heights: Array[float] = [200.0, 160.0, 225.0, 170.0, 215.0, 175.0, 230.0, 165.0]
		var pattern_widths: Array[float] = [95.0, 80.0, 110.0, 120.0, 130.0, 105.0, 120.0, 95.0]
		var bx: float = floorf(min_x / 140.0) * 140.0
		var pidx: int = 0
		while bx < max_x:
			var tw: float = pattern_widths[pidx % pattern_widths.size()]
			var th: float = pattern_heights[pidx % pattern_heights.size()]
			var rect := Rect2(bx, 190.0 - th, tw, th)
			draw_rect(rect, bld_col)
			draw_rect(Rect2(rect.position.x + 14, rect.position.y + 22, 10, 14), Color(0.47, 0.33, 0.71, 0.38))
			draw_rect(Rect2(rect.position.x + 34, rect.position.y + 42, 10, 14), Color(0.15, 0.59, 0.42, 0.36))
			bx += tw + 35.0
			pidx += 1

		# Low plaza balustrade / parapet separating sky from walkable street
		var curb_y: float = config.arena_min_y - 42.0
		draw_rect(Rect2(min_x, curb_y - 36.0, width, 36.0), Color("#3F3952"))
		draw_line(Vector2(min_x, curb_y - 36.0), Vector2(max_x, curb_y - 36.0), Color("#7953B5"), 2.5)
		draw_line(Vector2(min_x, curb_y), Vector2(max_x, curb_y), Color("#25966B"), 2.0)

		# Walkable 2D Arena Ground Plane (with soft depth gradient bands, NO grid!)
		var ground_top: float = curb_y
		var ground_h: float = (config.arena_max_y + 220.0) - ground_top
		draw_rect(Rect2(min_x, ground_top, width, ground_h), Color("#464059"))
		draw_rect(Rect2(min_x, config.arena_min_y - 12.0, width, (config.arena_max_y - config.arena_min_y) + 32.0), Color("#504966"))

		# Subtle depth perspective horizontal lane guidelines across full stage
		var lane_1: float = lerpf(config.arena_min_y, config.arena_max_y, 0.33)
		var lane_2: float = lerpf(config.arena_min_y, config.arena_max_y, 0.67)
		draw_line(Vector2(world_min_x, config.arena_min_y), Vector2(world_max_x, config.arena_min_y), Color(1.0, 1.0, 1.0, 0.08), 1.5)
		draw_line(Vector2(world_min_x, lane_1), Vector2(world_max_x, lane_1), Color(1.0, 1.0, 1.0, 0.05), 1.0)
		draw_line(Vector2(world_min_x, lane_2), Vector2(world_max_x, lane_2), Color(1.0, 1.0, 1.0, 0.05), 1.0)
		draw_line(Vector2(world_min_x, config.arena_max_y), Vector2(world_max_x, config.arena_max_y), Color(1.0, 1.0, 1.0, 0.08), 1.5)

		# Subtle distance paving markers every 500 px so scrolling motion reads clearly!
		var px: float = ceilf(world_min_x / 500.0) * 500.0
		while px <= world_max_x:
			draw_line(Vector2(px, config.arena_min_y - 10.0), Vector2(px, config.arena_max_y + 16.0), Color(0.47, 0.33, 0.71, 0.28), 2.0)
			px += 500.0
