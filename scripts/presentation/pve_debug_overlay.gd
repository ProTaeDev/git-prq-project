class_name PveDebugOverlay
extends Node2D
## Battle Test Debug Visualization Overlay (T02-12 Sec 7).
## - Show Spawn Positions: draws Enemy Spawn Zones & exact spawn markers for current Wave
## - Show Enemy Collision: draws exact per-unit collision radius circles around alive enemies
## - Show Enemy Stats: toggles detailed live stats readout on BattleUI / overlay

var battle_manager: BattleManager
var config: BattleConfig

var show_spawn_positions: bool = false
var show_enemy_collision: bool = false
var show_enemy_stats: bool = false

func setup(p_bm: BattleManager, p_config: BattleConfig) -> void:
	battle_manager = p_bm
	config = p_config
	z_index = 35

func _process(_delta: float) -> void:
	visible = show_spawn_positions or show_enemy_collision or show_enemy_stats
	if visible:
		queue_redraw()

func _draw() -> void:
	if battle_manager == null or config == null:
		return

	# 1) Show Spawn Positions, Battle Block Boundaries, Encounter Triggers & Battlefield Bounds
	if show_spawn_positions:
		var has_blocks: bool = (battle_manager.pve_controller != null and battle_manager.pve_controller.active and not battle_manager.pve_controller.layout_data.is_empty())
		if has_blocks:
			var layout: Dictionary = battle_manager.pve_controller.layout_data
			var wmin: float = float(layout.get("world_min_x", config.arena_min_x))
			var wmax: float = float(layout.get("world_max_x", config.arena_max_x))
			draw_rect(Rect2(wmin, config.arena_min_y, wmax - wmin, config.arena_max_y - config.arena_min_y), Color(0.55, 0.45, 0.85, 0.55), false, 2.5)
			for blk in layout.get("blocks", []):
				var bsx: float = float(blk["start_x"])
				var bex: float = float(blk["end_x"])
				var btx: float = float(blk["encounter_trigger_x"])
				draw_rect(Rect2(bsx, config.arena_min_y, bex - bsx, config.arena_max_y - config.arena_min_y), Color(0.25, 0.72, 0.58, 0.08))
				draw_rect(Rect2(bsx, config.arena_min_y, bex - bsx, config.arena_max_y - config.arena_min_y), Color(0.35, 0.90, 0.72, 0.65), false, 2.0)
				# Encounter Trigger vertical line (Amber)
				draw_line(Vector2(btx, config.arena_min_y - 16.0), Vector2(btx, config.arena_max_y + 16.0), Color("#F5C249"), 2.5)
				draw_circle(Vector2(btx, config.arena_min_y - 18.0), 6.0, Color("#F5C249"))
		else:
			var zones := ["FRONT", "MIDDLE", "BACK"]
			var z_cols := [Color(0.3, 0.85, 0.65, 0.14), Color(0.9, 0.72, 0.25, 0.12), Color(0.88, 0.38, 0.48, 0.12)]
			for i in range(zones.size()):
				var r: Rect2 = EnemySetManager.get_spawn_zone_rect(zones[i], config)
				draw_rect(r, z_cols[i])
				draw_rect(r, Color(z_cols[i].r, z_cols[i].g, z_cols[i].b, 0.55), false, 1.5)
		if battle_manager.pve_controller != null:
			for sp in battle_manager.pve_controller.last_spawn_positions:
				draw_circle(sp, 8.0, Color(0.35, 0.95, 0.75, 0.35))
				draw_arc(sp, 10.0, 0.0, TAU, 16, Color("#58F0C2"), 1.8, true)
				draw_line(sp + Vector2(-6, 0), sp + Vector2(6, 0), Color("#58F0C2"), 1.5)
				draw_line(sp + Vector2(0, -6), sp + Vector2(0, 6), Color("#58F0C2"), 1.5)

	# 2) Show Enemy Collision Radii
	if show_enemy_collision:
		for e in battle_manager.enemy_combat_units:
			if not is_instance_valid(e) or not e.is_alive():
				continue
			var r_px: float = e.get_collision_radius()
			var c: Color = CombatEnums.enemy_tier_color(e.unit_data.enemy_tier)
			draw_circle(e.global_position, r_px, Color(c.r, c.g, c.b, 0.16))
			draw_arc(e.global_position, r_px, 0.0, TAU, 24, Color(c.r, c.g, c.b, 0.90), 2.0, true)
