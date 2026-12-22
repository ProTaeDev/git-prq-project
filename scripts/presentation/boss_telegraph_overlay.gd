class_name BossTelegraphOverlay
extends Node2D
## 2.5D Perspective-Matched Boss Skill Telegraph Renderer (T03-01).
## Renders exact warning boundaries & animated fill-up Cast Progress for:
## Circle, Line, Multi Circle, and Full Battlefield.
## Telegraph Area matches BossSkillController.collect_targets_in_telegraph() 1:1.

var config: BattleConfig
var _active_telegraphs: Dictionary = {} ## boss_instance_id -> telegraph Dictionary

func setup(p_config: BattleConfig) -> void:
	config = p_config
	z_index = 25
	if not CombatEvents.boss_skill_telegraph_started.is_connected(_on_started):
		CombatEvents.boss_skill_telegraph_started.connect(_on_started)
	if not CombatEvents.boss_skill_telegraph_updated.is_connected(_on_updated):
		CombatEvents.boss_skill_telegraph_updated.connect(_on_updated)
	if not CombatEvents.boss_skill_executed.is_connected(_on_executed):
		CombatEvents.boss_skill_executed.connect(_on_executed)
	if not CombatEvents.boss_skill_cancelled.is_connected(_on_cancelled):
		CombatEvents.boss_skill_cancelled.connect(_on_cancelled)
	if not CombatEvents.battle_started.is_connected(_on_clear):
		CombatEvents.battle_started.connect(_on_clear)

func clear_all() -> void:
	_active_telegraphs.clear()
	queue_redraw()

func _on_clear(_stage: StageData) -> void:
	clear_all()

func _on_started(boss: Node, telegraph: Dictionary) -> void:
	if boss != null:
		_active_telegraphs[boss.get_instance_id()] = telegraph
		queue_redraw()

func _on_updated(boss: Node, telegraph: Dictionary) -> void:
	if boss != null:
		_active_telegraphs[boss.get_instance_id()] = telegraph
		queue_redraw()

func _on_executed(boss: Node, _sk: BossSkillData, _hits: Array, _dmg: float) -> void:
	if boss != null:
		_active_telegraphs.erase(boss.get_instance_id())
		queue_redraw()

func _on_cancelled(boss: Node, _sk: BossSkillData, _int: bool) -> void:
	if boss != null:
		_active_telegraphs.erase(boss.get_instance_id())
		queue_redraw()

func _draw() -> void:
	if _active_telegraphs.is_empty():
		return
	for key in _active_telegraphs.keys():
		var t: Dictionary = _active_telegraphs[key]
		var prog: float = clampf(float(t.get("progress", 0.0)), 0.0, 1.0)
		var area_type: CombatEnums.BossAreaType = int(t.get("area_type", 0)) as CombatEnums.BossAreaType
		var base_fill := Color(0.95, 0.22, 0.28, 0.16)
		var charge_fill := Color(1.0, 0.32, 0.22, 0.34)
		var border_col := Color(1.0, 0.45, 0.32, 0.92)

		match area_type:
			CombatEnums.BossAreaType.CIRCLE:
				var c: Vector2 = t.get("center", Vector2.ZERO)
				var r: float = float(t.get("radius_px", 180.0))
				_draw_ground_circle(c, r, base_fill, border_col)
				_draw_ground_circle(c, r * prog, charge_fill, Color(1.0, 0.85, 0.35, 0.9))

			CombatEnums.BossAreaType.LINE:
				var o: Vector2 = t.get("origin", Vector2.ZERO)
				var d: Vector2 = t.get("direction", Vector2.LEFT)
				var l: float = float(t.get("length_px", 400.0))
				var w: float = float(t.get("width_px", 100.0))
				_draw_ground_rect(o, d, l, w, base_fill, border_col)
				_draw_ground_rect(o, d, l * prog, w, charge_fill, Color(1.0, 0.85, 0.35, 0.9))

			CombatEnums.BossAreaType.MULTI_CIRCLE:
				var r_m: float = float(t.get("radius_px", 120.0))
				for cpt in t.get("circle_centers", []):
					var cv: Vector2 = cpt
					_draw_ground_circle(cv, r_m, base_fill, border_col)
					_draw_ground_circle(cv, r_m * prog, charge_fill, Color(1.0, 0.85, 0.35, 0.9))

			CombatEnums.BossAreaType.FULL_BATTLEFIELD:
				var ar: Rect2 = t.get("arena_rect", Rect2(-540, 260, 1080, 280))
				draw_rect(ar, Color(0.95, 0.16, 0.24, 0.12 + 0.26 * prog))
				draw_rect(ar, Color(1.0, 0.45, 0.28, 0.92), false, 3.5)

func _draw_ground_circle(center: Vector2, radius_px: float, fill_col: Color, edge_col: Color) -> void:
	if radius_px <= 1.0:
		return
	var pts := PackedVector2Array()
	for i in range(32):
		var a := float(i) / 32.0 * TAU
		pts.append(center + TargetingSystem.from_ground_vec(Vector2(cos(a), sin(a)) * radius_px, config))
	draw_colored_polygon(pts, fill_col)
	var b := pts.duplicate()
	b.append(pts[0])
	draw_polyline(b, edge_col, 2.4, true)

func _draw_ground_rect(origin: Vector2, dir: Vector2, length_px: float, width_px: float, fill_col: Color, edge_col: Color) -> void:
	if length_px <= 1.0:
		return
	var perp := Vector2(-dir.y, dir.x)
	var hw: float = width_px * 0.5
	var c0 := origin + TargetingSystem.from_ground_vec(perp * hw, config)
	var c1 := origin + TargetingSystem.from_ground_vec(dir * length_px + perp * hw, config)
	var c2 := origin + TargetingSystem.from_ground_vec(dir * length_px - perp * hw, config)
	var c3 := origin + TargetingSystem.from_ground_vec(-perp * hw, config)
	draw_colored_polygon(PackedVector2Array([c0, c1, c2, c3]), fill_col)
	draw_polyline(PackedVector2Array([c0, c1, c2, c3, c0]), edge_col, 2.4, true)
