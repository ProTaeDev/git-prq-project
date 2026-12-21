class_name AttackPatternDebugOverlay
extends Node2D
## Development-only Debug Visualization Overlay for Normal Attack Patterns (T02-09 Sec 10).
## - OFF by default; toggled via "Show Attack Pattern" button in BattleUI.
## - Draws perspective-matched 2.5D shapes at exact Normal Attack impact moment:
##   Single (Target Reticle), Arc (Sector/Cone), Line (Rectangle), Splash (Circle).
## - Clearly distinguishes Primary Target (Gold/Red) vs Secondary Targets (Cyan).

const PULSE_DURATION: float = 0.55

var config: BattleConfig
var enabled: bool = false
var _pulses: Array[Dictionary] = []

func setup(p_config: BattleConfig) -> void:
	config = p_config
	z_index = 40
	visible = false
	if not CombatEvents.normal_attack_resolved.is_connected(_on_normal_attack_resolved):
		CombatEvents.normal_attack_resolved.connect(_on_normal_attack_resolved)
	if not CombatEvents.battle_started.is_connected(_on_battle_started):
		CombatEvents.battle_started.connect(_on_battle_started)

func set_enabled(on: bool) -> void:
	enabled = on
	visible = on
	if not on:
		_pulses.clear()
	queue_redraw()

func clear_all() -> void:
	_pulses.clear()
	queue_redraw()

func _on_battle_started(_stage: StageData) -> void:
	clear_all()

func _on_normal_attack_resolved(report: Dictionary) -> void:
	if not enabled:
		return
	var entry := report.duplicate(false)
	entry["elapsed"] = 0.0
	entry["duration"] = PULSE_DURATION
	_pulses.append(entry)
	if _pulses.size() > 28:
		_pulses.pop_front()
	queue_redraw()

func _process(delta: float) -> void:
	if not enabled or _pulses.is_empty():
		return
	for i in range(_pulses.size() - 1, -1, -1):
		var p: Dictionary = _pulses[i]
		p["elapsed"] = float(p["elapsed"]) + delta
		if float(p["elapsed"]) >= float(p["duration"]):
			_pulses.remove_at(i)
	queue_redraw()

func _draw() -> void:
	if not enabled or _pulses.is_empty():
		return

	for p in _pulses:
		var t: float = clampf(float(p["elapsed"]) / maxf(0.05, float(p["duration"])), 0.0, 1.0)
		var alpha: float = clampf(1.0 - t * t, 0.0, 1.0)
		var pattern: CombatEnums.AttackPattern = int(p["pattern"]) as CombatEnums.AttackPattern
		var is_player: bool = int(p.get("attacker_faction", int(CombatEnums.Faction.PLAYER))) == int(CombatEnums.Faction.PLAYER)
		var base_col: Color = Color("#4FE0A8") if is_player else Color("#F2667A")
		var fill_col := Color(base_col.r, base_col.g, base_col.b, 0.18 * alpha)
		var edge_col := Color(base_col.r, base_col.g, base_col.b, 0.88 * alpha)

		var a_pos: Vector2 = p.get("attacker_pos", Vector2.ZERO)
		var p_pos: Vector2 = p.get("primary_pos", Vector2.ZERO)
		var dir: Vector2 = p.get("direction", Vector2.RIGHT)

		match pattern:
			CombatEnums.AttackPattern.SINGLE:
				draw_line(a_pos, p_pos, Color(edge_col.r, edge_col.g, edge_col.b, 0.45 * alpha), 2.0, true)

			CombatEnums.AttackPattern.ARC:
				var angle_deg: float = float(p.get("arc_angle_deg", 110.0))
				var reach_px: float = float(p.get("arc_range_px", 190.0))
				_draw_ground_arc(a_pos, dir, deg_to_rad(angle_deg * 0.5), reach_px, fill_col, edge_col)

			CombatEnums.AttackPattern.LINE:
				var length_px: float = float(p.get("line_length_px", 300.0))
				var width_px: float = float(p.get("line_width_px", 85.0))
				_draw_ground_line_rect(a_pos, dir, length_px, width_px, fill_col, edge_col)

			CombatEnums.AttackPattern.SPLASH:
				var radius_px: float = float(p.get("splash_radius_px", 150.0))
				_draw_ground_circle(p_pos, radius_px, fill_col, edge_col)

		# Primary Target Indicator (Bright Gold/Red double ring + crosshair)
		var pri_col := Color(1.0, 0.84, 0.24, 0.95 * alpha)
		var pri_fill := Color(1.0, 0.38, 0.24, 0.28 * alpha)
		_draw_ground_circle(p_pos, 32.0, pri_fill, pri_col)
		draw_line(p_pos + Vector2(-10, -4), p_pos + Vector2(10, 4), pri_col, 2.2, true)
		draw_line(p_pos + Vector2(10, -4), p_pos + Vector2(-10, 4), pri_col, 2.2, true)

		# Secondary Target Indicators (Distinct Cyan rings)
		var sec_col := Color(0.32, 0.88, 1.0, 0.92 * alpha)
		var sec_fill := Color(0.32, 0.88, 1.0, 0.22 * alpha)
		var sec_arr: Array = p.get("secondary_targets", [])
		for s in sec_arr:
			var s_pos: Vector2 = s.get("pos", Vector2.ZERO)
			_draw_ground_circle(s_pos, 24.0, sec_fill, sec_col)

func _draw_ground_arc(origin: Vector2, dir: Vector2, half_rad: float, radius_px: float, fill_col: Color, edge_col: Color) -> void:
	var base_ang: float = dir.angle()
	var steps: int = 24
	var poly := PackedVector2Array()
	poly.append(origin)
	for i in range(steps + 1):
		var a: float = base_ang - half_rad + (2.0 * half_rad) * (float(i) / float(steps))
		var g_pt := Vector2(cos(a), sin(a)) * radius_px
		poly.append(origin + TargetingSystem.from_ground_vec(g_pt, config))
	draw_colored_polygon(poly, fill_col)
	var border := poly.duplicate()
	border.append(origin)
	draw_polyline(border, edge_col, 2.4, true)

func _draw_ground_line_rect(origin: Vector2, dir: Vector2, length_px: float, width_px: float, fill_col: Color, edge_col: Color) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var hw: float = width_px * 0.5
	var c0 := origin + TargetingSystem.from_ground_vec(perp * hw, config)
	var c1 := origin + TargetingSystem.from_ground_vec(dir * length_px + perp * hw, config)
	var c2 := origin + TargetingSystem.from_ground_vec(dir * length_px - perp * hw, config)
	var c3 := origin + TargetingSystem.from_ground_vec(-perp * hw, config)
	var poly := PackedVector2Array([c0, c1, c2, c3])
	draw_colored_polygon(poly, fill_col)
	draw_polyline(PackedVector2Array([c0, c1, c2, c3, c0]), edge_col, 2.4, true)

func _draw_ground_circle(center: Vector2, radius_px: float, fill_col: Color, edge_col: Color) -> void:
	var steps: int = 28
	var poly := PackedVector2Array()
	for i in range(steps):
		var a: float = float(i) / float(steps) * TAU
		var g_pt := Vector2(cos(a), sin(a)) * radius_px
		poly.append(center + TargetingSystem.from_ground_vec(g_pt, config))
	draw_colored_polygon(poly, fill_col)
	var border := poly.duplicate()
	border.append(poly[0])
	draw_polyline(border, edge_col, 2.2, true)
