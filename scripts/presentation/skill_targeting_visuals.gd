class_name SkillTargetingVisuals
extends Node2D
## Renders 2.5D Floor-Projected Skill Telegraph overlays (lying flat on the battlefield ground under feet):
## - Cast Range ellipse
## - Directional Cone wedge (Shepherd's Arc) projected onto the floor plane
## - Circular Ground AoE ellipse (Violet Mist)
## - Single Enemy / Single Ally floor marker + aiming line
## - Self aura ellipse
## Drawn at z_index = -2 (above arena floor, below character feet) for natural 2D RPG depth.

var config: BattleConfig

var _active: bool = false
var _caster_pos: Vector2 = Vector2.ZERO
var _has_caster_pos: bool = false
var _skill: SkillData = null
var _validation: Dictionary = {}

func setup(p_config: BattleConfig) -> void:
	config = p_config
	z_index = -2
	visible = false

func hide_all() -> void:
	_active = false
	_skill = null
	_validation = {}
	visible = false
	queue_redraw()

func update_preview(caster: Node, skill: SkillData, validation: Dictionary) -> void:
	if caster == null or skill == null:
		hide_all()
		return
	_active = true
	_skill = skill
	_validation = validation
	_has_caster_pos = (caster is Node2D)
	_caster_pos = (caster as Node2D).global_position if _has_caster_pos else Vector2.ZERO
	visible = true
	queue_redraw()

func _draw() -> void:
	if not _active or _skill == null or config == null:
		return

	var valid: bool = _validation.get("valid", false)
	var accent: Color = _skill.accent_color if valid else Color("#E05A5A")
	var fill_col := Color(accent.r, accent.g, accent.b, 0.28)
	var line_col := Color(accent.r, accent.g, accent.b, 0.92)
	var u_px: float = config.battle_unit_pixels
	var ys: float = maxf(0.15, config.ground_y_scale)

	# 1) Cast Range Floor Ellipse (for ranged non-global skills)
	if _has_caster_pos and not _skill.is_global_range and _skill.cast_range > 0.0:
		var range_r: float = _skill.cast_range * u_px
		_draw_floor_ellipse_outline(_caster_pos, range_r, range_r * ys, Color(0.95, 0.95, 1.0, 0.34), 2.2)

	var resolved_pos: Vector2 = _validation.get("resolved_pos", Vector2.ZERO)

	# 2) Floor-Projected Skill Telegraph
	match _skill.targeting_type:
		CombatEnums.TargetingType.DIRECTIONAL_CONE:
			if _has_caster_pos:
				var reach_px: float = _skill.skill_reach * u_px
				var dir: Vector2 = _validation.get("direction", Vector2.RIGHT)
				var base_angle: float = dir.angle()
				var half_angle: float = deg_to_rad(_skill.effect_angle_deg * 0.5)
				var segs := 28
				var pts := PackedVector2Array([_caster_pos])
				var outer_arc := PackedVector2Array()
				var inner_arc := PackedVector2Array()
				for i in range(segs + 1):
					var a: float = base_angle - half_angle + (half_angle * 2.0 * float(i) / float(segs))
					var p := _caster_pos + Vector2(cos(a) * reach_px, sin(a) * reach_px * ys)
					pts.append(p)
					outer_arc.append(p)
					inner_arc.append(_caster_pos + Vector2(cos(a) * (reach_px * 0.78), sin(a) * (reach_px * 0.78) * ys))
				draw_colored_polygon(pts, fill_col)
				# Crisp wedge edges + bright glowing mint-emerald outer slash rim
				pts.append(_caster_pos)
				draw_polyline(pts, Color(line_col.r, line_col.g, line_col.b, 0.72), 2.8, true)
				draw_polyline(inner_arc, Color(1.0, 1.0, 1.0, 0.28), 2.0, true)
				draw_polyline(outer_arc, line_col.lightened(0.35), 5.0, true)
				# Aiming reticle on the floor (matching reference video Shepherd's Arc crosshair)
				var mid_pt := _caster_pos + Vector2(cos(base_angle) * (reach_px * 0.72), sin(base_angle) * (reach_px * 0.72) * ys)
				draw_dashed_line(_caster_pos, mid_pt, Color(1.0, 1.0, 1.0, 0.45), 2.0, 8.0)
				_draw_floor_ellipse_outline(mid_pt, 28.0, 28.0 * ys, line_col.lightened(0.45), 2.8)
				_draw_floor_ellipse_outline(mid_pt, 16.0, 16.0 * ys, Color(1.0, 1.0, 1.0, 0.75), 2.0)

		CombatEnums.TargetingType.CIRCULAR_GROUND:
			var rad_px: float = _skill.effect_radius * u_px
			_draw_floor_ellipse_filled(resolved_pos, rad_px, rad_px * ys, fill_col)
			_draw_floor_ellipse_outline(resolved_pos, rad_px, rad_px * ys, line_col.lightened(0.25), 3.6)
			_draw_floor_ellipse_outline(resolved_pos, rad_px * 0.84, rad_px * 0.84 * ys, Color(1.0, 1.0, 1.0, 0.35), 1.8)
			_draw_floor_ellipse_outline(resolved_pos, rad_px * 0.45, rad_px * 0.45 * ys, Color(line_col.r, line_col.g, line_col.b, 0.55), 2.0)
			# Arcane magic circle radial spokes
			for k in range(6):
				var ra := float(k) / 6.0 * TAU
				var p1 := resolved_pos + Vector2(cos(ra) * rad_px * 0.45, sin(ra) * rad_px * 0.45 * ys)
				var p2 := resolved_pos + Vector2(cos(ra) * rad_px * 0.84, sin(ra) * rad_px * 0.84 * ys)
				draw_line(p1, p2, Color(line_col.r, line_col.g, line_col.b, 0.45), 1.8)

		CombatEnums.TargetingType.SINGLE_ENEMY, CombatEnums.TargetingType.SINGLE_ALLY:
			if _has_caster_pos and _skill.targeting_type == CombatEnums.TargetingType.SINGLE_ENEMY:
				draw_dashed_line(_caster_pos, resolved_pos, line_col, 2.6, 10.0)
			_draw_floor_ellipse_filled(resolved_pos, 42.0, 42.0 * ys, fill_col)
			_draw_floor_ellipse_outline(resolved_pos, 42.0, 42.0 * ys, line_col, 3.2)
			_draw_floor_ellipse_outline(resolved_pos, 52.0, 52.0 * ys, Color(line_col.r, line_col.g, line_col.b, 0.55), 1.8)

		CombatEnums.TargetingType.SELF:
			if _has_caster_pos:
				_draw_floor_ellipse_filled(_caster_pos, 56.0, 56.0 * ys, fill_col)
				_draw_floor_ellipse_outline(_caster_pos, 56.0, 56.0 * ys, line_col, 3.4)

func _draw_floor_ellipse_filled(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(44):
		var a := float(i) / 44.0 * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)

func _draw_floor_ellipse_outline(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in range(45):
		var a := float(i) / 44.0 * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, width, true)
