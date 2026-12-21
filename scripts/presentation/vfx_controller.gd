class_name VFXController
extends Node
## Presentation-only 2D VFX & Projectile Controller subscribed to CombatEvents.
## Includes sweeping crescent sword slash trails (Normal Attack & Shepherd's Arc EX Skill),
## swirling emerald leaf petals, floor-projected arcane bursts, and projectiles.

var vfx_container: Node2D
var battlefield: Battlefield2D
var config: BattleConfig

var _active_effects: Array[Dictionary] = []

func setup(p_battlefield: Battlefield2D, p_config: BattleConfig) -> void:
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
		var raw_node = fx.get("node", null)
		if not is_instance_valid(raw_node) or not (raw_node is Node2D):
			_active_effects.remove_at(i)
			continue
		var node: Node2D = raw_node

		fx["elapsed"] = float(fx["elapsed"]) + delta
		var t: float = clampf(float(fx["elapsed"]) / maxf(0.01, float(fx["duration"])), 0.0, 1.0)
		var kind: String = fx["kind"]

		if kind == "projectile":
			var start_p: Vector2 = fx["start"]
			var end_p: Vector2 = fx["end"]
			var raw_target = fx.get("target_unit", null)
			if is_instance_valid(raw_target) and raw_target is Node2D:
				end_p = (raw_target as Node2D).global_position + Vector2(0.0, -52.0)
				fx["end"] = end_p
			node.global_position = start_p.lerp(end_p, t)
			var diff: Vector2 = end_p - start_p
			if diff.length_squared() > 1.0:
				node.rotation = diff.angle()
		elif kind == "expand_fade":
			var s_from: float = float(fx["scale_from"])
			var s_to: float = float(fx["scale_to"])
			var s: float = lerpf(s_from, s_to, ease(t, 0.35))
			node.scale = Vector2(s, s)
			node.modulate.a = lerpf(float(fx["alpha_start"]), 0.0, t)
		elif kind == "slash_wave":
			if node.has_method("set_progress"):
				node.set_progress(t)
		elif kind == "leaf_particle":
			var vel: Vector2 = fx["vel"]
			node.global_position += vel * delta
			node.rotation += float(fx["spin"]) * delta
			node.modulate.a = clampf((1.0 - t) * 1.4, 0.0, 1.0)

		if t >= 1.0:
			node.queue_free()
			_active_effects.remove_at(i)

func _on_projectile_launched(_source: Node, target: Node, start_pos: Vector2, target_pos: Vector2, color: Color, speed: float, is_skill: bool) -> void:
	if vfx_container == null:
		return
	var proj := _ProjectileVisual2D.new()
	proj.color = color
	proj.length = 40.0 if is_skill else 24.0
	proj.thickness = 7.5 if is_skill else 4.2
	vfx_container.add_child(proj)
	proj.global_position = start_pos
	var diff: Vector2 = target_pos - start_pos
	if diff.length_squared() > 1.0:
		proj.rotation = diff.angle()

	var travel := clampf(start_pos.distance_to(target_pos) / maxf(80.0, speed), 0.08, 0.75)
	_active_effects.append({
		"kind": "projectile",
		"node": proj,
		"start": start_pos,
		"end": target_pos,
		"target_unit": target,
		"elapsed": 0.0,
		"duration": travel,
	})

func _on_skill_cast(caster: Node, skill: SkillData, target_pos: Vector2, _target_unit: Node) -> void:
	if vfx_container == null or skill == null:
		return
	var u_px: float = config.battle_unit_pixels
	var ys: float = config.ground_y_scale

	match skill.targeting_type:
		CombatEnums.TargetingType.DIRECTIONAL_CONE:
			if caster is Node2D:
				var cpos: Vector2 = (caster as Node2D).global_position
				var dir_g: Vector2 = TargetingSystem.to_ground_vec(target_pos - cpos, config)
				if dir_g.length_squared() < 1.0:
					dir_g = Vector2.RIGHT
				var reach_px: float = skill.skill_reach * u_px
				_spawn_shepherds_arc_wave(cpos, dir_g.angle(), skill.effect_angle_deg, reach_px, ys, skill.accent_color)
				_spawn_emerald_leaves(cpos + Vector2(0.0, -48.0), dir_g.normalized(), 12, skill.accent_color)
				battlefield.trigger_camera_shake(0.38, 0.22)
		CombatEnums.TargetingType.CIRCULAR_GROUND:
			_spawn_ring_burst(target_pos, skill.effect_radius * u_px, skill.accent_color, 0.90, 0.65, ys)
			battlefield.trigger_camera_shake(0.36, 0.22)
		CombatEnums.TargetingType.SINGLE_ENEMY:
			battlefield.trigger_camera_shake(0.24, 0.14)

func _on_hit_landed(source: Node, _target: Node, pos: Vector2, attack_type: CombatEnums.AttackType, is_skill: bool) -> void:
	var col := CombatEnums.attack_type_color(attack_type)
	if attack_type == CombatEnums.AttackType.SLASH:
		var slash_col := Color("#4BE0A0") if (source != null and source.unit_data != null and source.unit_data.get_asset_character_id() == "nazuna") else col
		var facing: float = source.get_facing_sign() if (source != null and source.has_method("get_facing_sign")) else 1.0
		_spawn_melee_slash_crescent(pos, facing, slash_col, 1.35 if is_skill else 0.95)
	_spawn_ring_burst(pos, 58.0 if is_skill else 26.0, col, 0.26 if is_skill else 0.16, 0.80, 1.0)
	if is_skill:
		battlefield.trigger_camera_shake(0.32, 0.18)

func _on_heal_applied(_source: Node, target: Node, _amount: float) -> void:
	if target is Node2D:
		_spawn_ring_burst((target as Node2D).global_position, 72.0, Color("#79BCE0"), 0.50, 0.68, config.ground_y_scale)

func _on_shield_applied(_source: Node, target: Node, _amount: float, _duration: float, _skill_id: String) -> void:
	if target is Node2D:
		_spawn_ring_burst((target as Node2D).global_position, 84.0, Color("#D979A5"), 0.48, 0.75, config.ground_y_scale)

func _spawn_melee_slash_crescent(pos: Vector2, facing_sign: float, color: Color, scale_mult: float) -> void:
	if vfx_container == null:
		return
	var slash := _MeleeSlashCrescent2D.new()
	slash.color = color
	slash.facing_sign = facing_sign
	slash.radius = 58.0 * scale_mult
	vfx_container.add_child(slash)
	slash.global_position = pos
	_active_effects.append({
		"kind": "slash_wave",
		"node": slash,
		"elapsed": 0.0,
		"duration": 0.24,
	})

func _spawn_shepherds_arc_wave(origin: Vector2, base_angle: float, angle_deg: float, reach_px: float, y_scale: float, color: Color) -> void:
	if vfx_container == null:
		return
	var wave := _ShepherdsArcWave2D.new()
	wave.base_angle = base_angle
	wave.half_angle = deg_to_rad(angle_deg * 0.5)
	wave.max_reach = reach_px
	wave.y_scale = y_scale
	wave.color = color
	vfx_container.add_child(wave)
	wave.global_position = origin
	_active_effects.append({
		"kind": "slash_wave",
		"node": wave,
		"elapsed": 0.0,
		"duration": 0.44,
	})

func _spawn_emerald_leaves(origin: Vector2, main_dir: Vector2, count: int, color: Color) -> void:
	if vfx_container == null:
		return
	for i in range(count):
		var leaf := _LeafPetal2D.new()
		leaf.color = color.lightened(randf_range(0.05, 0.42))
		leaf.leaf_size = randf_range(7.0, 13.0)
		vfx_container.add_child(leaf)
		leaf.global_position = origin + Vector2(randf_range(-30.0, 40.0), randf_range(-42.0, 22.0))
		leaf.rotation = randf_range(0.0, TAU)
		var spread := main_dir.rotated(randf_range(-0.95, 0.95))
		var speed := randf_range(130.0, 320.0)
		_active_effects.append({
			"kind": "leaf_particle",
			"node": leaf,
			"vel": Vector2(spread.x * speed, spread.y * speed * 0.55 - randf_range(15.0, 65.0)),
			"spin": randf_range(-7.0, 7.0),
			"elapsed": 0.0,
			"duration": randf_range(0.42, 0.72),
		})

func _spawn_ring_burst(pos: Vector2, radius: float, color: Color, duration: float, alpha: float, y_scale: float = 1.0) -> void:
	if vfx_container == null:
		return
	var ring := _BurstRing2D.new()
	ring.radius = radius
	ring.y_scale = y_scale
	ring.color = color
	vfx_container.add_child(ring)
	ring.global_position = pos
	ring.modulate.a = alpha

	_active_effects.append({
		"kind": "expand_fade",
		"node": ring,
		"scale_from": 0.25,
		"scale_to": 1.15,
		"alpha_start": alpha,
		"elapsed": 0.0,
		"duration": duration,
	})


class _ProjectileVisual2D extends Node2D:
	var color: Color = Color.WHITE
	var length: float = 24.0
	var thickness: float = 4.0

	func _draw() -> void:
		draw_line(Vector2(-length * 0.5, 0.0), Vector2(length * 0.5, 0.0), color, thickness, true)
		draw_circle(Vector2(length * 0.5, 0.0), thickness * 0.72, Color.WHITE)


class _BurstRing2D extends Node2D:
	var radius: float = 48.0
	var y_scale: float = 1.0
	var color: Color = Color("#7953B5")

	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in range(36):
			var a := float(i) / 36.0 * TAU
			pts.append(Vector2(cos(a) * radius, sin(a) * radius * y_scale))
		draw_colored_polygon(pts, Color(color.r, color.g, color.b, 0.30))
		pts.append(pts[0])
		draw_polyline(pts, color.lightened(0.25), 3.8, true)


class _MeleeSlashCrescent2D extends Node2D:
	var color: Color = Color("#4BE0A0")
	var facing_sign: float = 1.0
	var radius: float = 58.0
	var _t: float = 0.0

	func set_progress(t: float) -> void:
		_t = clampf(t, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var alpha: float = clampf(1.0 - _t * _t, 0.0, 1.0)
		var r_cur: float = radius * lerpf(0.75, 1.18, _t)
		var start_a: float = -1.15 if facing_sign >= 0.0 else (PI - 1.15)
		var end_a: float = 1.05 if facing_sign >= 0.0 else (PI + 1.05)
		var segs := 16
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for i in range(segs + 1):
			var u := float(i) / float(segs)
			var a := lerpf(start_a, end_a, u)
			var thickness := sin(u * PI) * 20.0 * (1.0 - _t * 0.45)
			outer.append(Vector2(cos(a) * r_cur, sin(a) * r_cur * 0.85))
			inner.append(Vector2(cos(a) * maxf(4.0, r_cur - thickness), sin(a) * maxf(4.0, r_cur - thickness) * 0.85))
		var poly := PackedVector2Array()
		for p in outer:
			poly.append(p)
		for i in range(inner.size() - 1, -1, -1):
			poly.append(inner[i])
		if poly.size() >= 3:
			draw_colored_polygon(poly, Color(color.r, color.g, color.b, 0.72 * alpha))
		draw_polyline(outer, Color(0.95, 1.0, 0.98, 0.95 * alpha), 4.0 * alpha, true)


class _ShepherdsArcWave2D extends Node2D:
	## Massive sweeping emerald crescent blade wave across the 2.5D floor cone (Shepherd's Arc EX Skill!)
	var base_angle: float = 0.0
	var half_angle: float = 1.05
	var max_reach: float = 210.0
	var y_scale: float = 0.46
	var color: Color = Color("#25966B")
	var _t: float = 0.0

	func set_progress(t: float) -> void:
		_t = clampf(t, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var ease_t: float = 1.0 - pow(1.0 - _t, 2.5)
		var alpha: float = clampf((1.0 - _t) * 1.45, 0.0, 1.0)
		var r_outer: float = lerpf(max_reach * 0.22, max_reach * 1.08, ease_t)
		var band: float = lerpf(46.0, 16.0, _t)
		var r_inner: float = maxf(6.0, r_outer - band)

		var segs := 24
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for i in range(segs + 1):
			var u := float(i) / float(segs)
			var a := base_angle - half_angle + (half_angle * 2.0 * u)
			var taper := sin(u * PI)
			var ro := r_outer
			var ri := lerpf(ro, r_inner, 0.35 + 0.65 * taper)
			outer.append(Vector2(cos(a) * ro, sin(a) * ro * y_scale))
			inner.append(Vector2(cos(a) * ri, sin(a) * ri * y_scale))

		var poly := PackedVector2Array()
		for p in outer:
			poly.append(p)
		for i in range(inner.size() - 1, -1, -1):
			poly.append(inner[i])

		var glow_col := color.lightened(0.28)
		if poly.size() >= 3:
			draw_colored_polygon(poly, Color(glow_col.r, glow_col.g, glow_col.b, 0.65 * alpha))
		draw_polyline(outer, Color(0.92, 1.0, 0.96, 0.95 * alpha), 6.0 * alpha, true)


class _LeafPetal2D extends Node2D:
	var color: Color = Color("#4FE39B")
	var leaf_size: float = 10.0

	func _draw() -> void:
		var s := leaf_size
		var pts := PackedVector2Array([
			Vector2(-s, 0.0),
			Vector2(-s * 0.2, -s * 0.48),
			Vector2(s, 0.0),
			Vector2(-s * 0.2, s * 0.48),
		])
		draw_colored_polygon(pts, color)
