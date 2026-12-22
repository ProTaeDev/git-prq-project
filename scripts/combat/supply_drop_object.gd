class_name SupplyDropObject
extends Node2D
## Interactive Battlefield Supply Drop Object (T03-05 Prototype Character MK10 — Priest Off-field Support).
## - Placed on the 2D battlefield at player-chosen ground coordinates.
## - Assigns an injured (or nearest) friendly CombatUnit to temporarily move to pickup position.
## - On pickup: heals the ally, disappears cleanly, and ally immediately returns to Auto Combat AI.

var faction: CombatEnums.Faction = CombatEnums.Faction.PLAYER
var source_unit: Node = null
var heal_amount: float = 420.0
var max_duration: float = 14.0
var remaining_duration: float = 14.0
var pickup_radius: float = 54.0
var require_missing_hp: bool = false

var assigned_unit: Node2D = null
var picked_up: bool = false
var expired: bool = false
var _pulse_time: float = 0.0

func initialize(
	p_faction: CombatEnums.Faction,
	p_source: Node,
	p_pos: Vector2,
	p_heal_amount: float,
	p_duration: float,
	p_pickup_radius: float,
	p_require_missing_hp: bool = false
) -> void:
	faction = p_faction
	source_unit = p_source
	global_position = p_pos
	heal_amount = maxf(1.0, p_heal_amount)
	max_duration = maxf(1.0, p_duration)
	remaining_duration = max_duration
	pickup_radius = maxf(24.0, p_pickup_radius)
	require_missing_hp = p_require_missing_hp
	picked_up = false
	expired = false
	z_index = 2
	queue_redraw()

func is_active() -> bool:
	return not picked_up and not expired

func step_supply(battle_delta: float, friendly_units: Array) -> void:
	if not is_active():
		return
	_pulse_time += battle_delta
	remaining_duration -= battle_delta
	if remaining_duration <= 0.0:
		expired = true
		assigned_unit = null
		CombatEvents.supply_drop_expired.emit(self)
		queue_free()
		return

	# Validate existing assigned ally or select best alive friendly CombatUnit
	if assigned_unit == null or not is_instance_valid(assigned_unit) or not assigned_unit.is_alive():
		assigned_unit = _select_best_ally(friendly_units)

	# Check immediate pickup by assigned unit OR any nearby friendly unit stepping over the crate
	for u in friendly_units:
		if u == null or not is_instance_valid(u) or not u.is_alive():
			continue
		var u2d: Node2D = u
		if global_position.distance_to(u2d.global_position) <= pickup_radius:
			if require_missing_hp and u2d.current_hp >= u2d.max_hp - 0.5:
				continue
			_complete_pickup(u2d)
			return
	queue_redraw()

func _select_best_ally(friendly_units: Array) -> Node2D:
	var best_injured: Node2D = null
	var lowest_ratio: float = 0.995
	var nearest_any: Node2D = null
	var best_dist: float = INF
	for u in friendly_units:
		if u == null or not is_instance_valid(u) or not u.is_alive():
			continue
		var u2d: Node2D = u
		var r: float = u2d.current_hp / maxf(1.0, u2d.max_hp)
		if r < lowest_ratio:
			lowest_ratio = r
			best_injured = u2d
		var d: float = global_position.distance_to(u2d.global_position)
		if d < best_dist:
			best_dist = d
			nearest_any = u2d
	if best_injured != null:
		return best_injured
	return null if require_missing_hp else nearest_any

func _complete_pickup(picker: Node2D) -> void:
	if not is_active():
		return
	picked_up = true
	assigned_unit = null
	if picker.has_method("apply_heal"):
		picker.apply_heal(source_unit, heal_amount)
	CombatEvents.supply_drop_picked_up.emit(self, picker, heal_amount)
	queue_free()

func _draw() -> void:
	var pulse: float = 0.85 + 0.15 * sin(_pulse_time * 5.0)
	# Perspective ground glow ring
	var pts := PackedVector2Array()
	for i in range(25):
		var a := float(i) / 24.0 * TAU
		pts.append(Vector2(cos(a) * pickup_radius * 0.72, sin(a) * pickup_radius * 0.34))
	draw_colored_polygon(pts, Color(0.32, 0.92, 0.68, 0.20 * pulse))
	draw_polyline(pts, Color(0.96, 0.82, 0.36, 0.88), 2.0, true)

	# Supply crate body
	var crate_rect := Rect2(Vector2(-16, -26), Vector2(32, 24))
	draw_rect(crate_rect, Color("#F4B942"), true)
	draw_rect(crate_rect, Color("#34303E"), false, 2.0)
	# Medical cross (+)
	draw_rect(Rect2(Vector2(-3, -22), Vector2(6, 16)), Color("#25966B"), true)
	draw_rect(Rect2(Vector2(-8, -17), Vector2(16, 6)), Color("#25966B"), true)

	# Duration bar
	var ratio := clampf(remaining_duration / maxf(0.1, max_duration), 0.0, 1.0)
	draw_rect(Rect2(Vector2(-16, -34), Vector2(32, 4)), Color(0.1, 0.1, 0.15, 0.8), true)
	draw_rect(Rect2(Vector2(-16, -34), Vector2(32.0 * ratio, 4)), Color("#58D1A3"), true)
