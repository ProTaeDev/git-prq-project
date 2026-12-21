class_name PartySetupManager
extends RefCounted
## Manages Ordered Party Slots (Blue Archive style — NO 3x3 Formation Grid):
## - Combat Members: Ordered Slot 1 -> Slot 2 -> Slot 3 -> Slot 4 (left to right)
## - Support Members: Up to 2 off-field supports
## - Skill Order: Starting Hand + Card Queue order synced with selected members
## - Enemy Squad: Reference-based EnemySpawnEntry & EnemySupportEntry with explicit overrides (T02-06)

enum SpawnLane {
	AUTO,
	TOP,
	MID,
	BOT,
}

class EnemySpawnEntry:
	var character_id: String = ""
	var unit_data: UnitData
	var spawn_lane: SpawnLane = SpawnLane.AUTO
	## Explicit user overrides (-1 / empty = inherit latest canonical Character Data)
	var class_override: int = -1
	var attack_type_override: int = -1
	var defense_type_override: int = -1
	var ex_skill_enabled: bool = true
	var stat_overrides: Dictionary = {} ## Optional: {"max_hp": float, "atk": float, "attack_range": float}

	func _init(p_unit: UnitData, p_lane: SpawnLane = SpawnLane.AUTO) -> void:
		unit_data = p_unit
		character_id = p_unit.unit_id if p_unit != null else ""
		spawn_lane = p_lane

class EnemySupportEntry:
	var character_id: String = ""
	var unit_data: UnitData
	var ex_skill_enabled: bool = true

	func _init(p_unit: UnitData, p_ex_enabled: bool = true) -> void:
		unit_data = p_unit
		character_id = p_unit.unit_id if p_unit != null else ""
		ex_skill_enabled = p_ex_enabled

const MAX_ENEMY_UNITS: int = 6

var config: BattleConfig
## Ordered Combat Members: index 0 = Slot 1 (leads entry), index 3 = Slot 4
var combat_slots: Array[UnitData] = []
var support_slots: Array[UnitData] = []

var enemy_entries: Array[EnemySpawnEntry] = []
var enemy_support_entries: Array[EnemySupportEntry] = []
## Convenience arrays synchronized with enemy_entries / enemy_support_entries
var enemy_units: Array[UnitData] = []
var enemy_support_slots: Array[UnitData] = []

## Configured EX Skill Card order (unit_ids of currently selected party members)
var skill_order_ids: Array[String] = []
var pvp_mode: bool = false
## Enemy AI Profile: "UNIVERSAL" (normal attacks only) or "COMPETITIVE" (Shared Cost + EX Cards)
var enemy_ai_profile: String = "UNIVERSAL"
var active_enemy_preset_id: String = ""
var active_enemy_preset_name: String = ""

## PvE Slime Swarm Encounter Mode (T02-09 Scope Amendment — kept separate from PvP / Competitive AI 6-slot rules!)
var swarm_enabled: bool = false
var swarm_preset_id: String = ""
var swarm_preset_name: String = ""
var swarm_count: int = 15
var swarm_formation: CombatEnums.SwarmFormation = CombatEnums.SwarmFormation.CLUSTERED
var swarm_enemy_template: UnitData = null
var swarm_seed: int = 202609

func _init(battle_config: BattleConfig) -> void:
	config = battle_config

func clear_player() -> void:
	combat_slots.clear()
	support_slots.clear()
	skill_order_ids.clear()

func clear_enemies() -> void:
	enemy_entries.clear()
	enemy_support_entries.clear()
	enemy_support_slots.clear()
	enemy_units.clear()

func add_player_unit(unit: UnitData) -> bool:
	if unit == null:
		return false
	if has_player_unit(unit.unit_id):
		return true
	if unit.unit_type == CombatEnums.UnitType.SUPPORT:
		if support_slots.size() >= config.max_support_units:
			return false
		support_slots.append(unit)
		_sync_skill_order()
		return true
	else:
		if combat_slots.size() >= config.max_combat_units:
			return false
		combat_slots.append(unit)
		_sync_skill_order()
		return true

func remove_player_unit(unit_id: String) -> void:
	for i in range(combat_slots.size() - 1, -1, -1):
		if combat_slots[i].unit_id == unit_id:
			combat_slots.remove_at(i)
	for i in range(support_slots.size() - 1, -1, -1):
		if support_slots[i].unit_id == unit_id:
			support_slots.remove_at(i)
	_sync_skill_order()

func remove_combat_slot(slot_index: int) -> void:
	if slot_index >= 0 and slot_index < combat_slots.size():
		combat_slots.remove_at(slot_index)
		_sync_skill_order()

func swap_combat_slots(idx_a: int, idx_b: int) -> void:
	if idx_a < 0 or idx_a >= combat_slots.size() or idx_b < 0 or idx_b >= combat_slots.size():
		return
	var tmp: UnitData = combat_slots[idx_a]
	combat_slots[idx_a] = combat_slots[idx_b]
	combat_slots[idx_b] = tmp

## Syncs live edits of a Custom Character into any active Player or Enemy slots referencing its ID.
func sync_updated_unit(updated: UnitData, registry: GameDataRegistry) -> void:
	if updated == null:
		return
	for i in range(combat_slots.size()):
		if combat_slots[i].unit_id == updated.unit_id:
			combat_slots[i] = updated
	for i in range(support_slots.size()):
		if support_slots[i].unit_id == updated.unit_id:
			support_slots[i] = updated
	if registry != null:
		for entry in enemy_entries:
			if entry.character_id == updated.unit_id:
				apply_entry_overrides(entry, updated, registry)
		for sentry in enemy_support_entries:
			if sentry.character_id == updated.unit_id:
				var clone := registry.clone_as_enemy(updated)
				if not sentry.ex_skill_enabled:
					clone.ex_skill = null
				sentry.unit_data = clone
		_sync_enemy_units()

## Removes a deleted Custom Character from active Player & Enemy slots.
func remove_deleted_unit(config_id: String) -> void:
	remove_player_unit(config_id)
	for i in range(enemy_entries.size() - 1, -1, -1):
		if enemy_entries[i].character_id == config_id:
			enemy_entries.remove_at(i)
	for i in range(enemy_support_entries.size() - 1, -1, -1):
		if enemy_support_entries[i].character_id == config_id:
			enemy_support_entries.remove_at(i)
	_sync_enemy_units()

func has_player_unit(unit_id: String) -> bool:
	for u in combat_slots:
		if u.unit_id == unit_id:
			return true
	for s in support_slots:
		if s.unit_id == unit_id:
			return true
	return false

func get_combat_slot_index(unit_id: String) -> int:
	for i in range(combat_slots.size()):
		if combat_slots[i].unit_id == unit_id:
			return i
	return -1

func get_player_combat_count() -> int:
	return combat_slots.size()

func get_player_support_count() -> int:
	return support_slots.size()

func set_enemies(units: Array[UnitData], supports: Array[UnitData] = []) -> void:
	clear_enemies()
	for u in units:
		add_enemy_entry(u, SpawnLane.AUTO)
	for s in supports:
		add_enemy_support(s)

func add_enemy_support(unit: UnitData, ex_enabled: bool = true) -> bool:
	if unit == null or enemy_support_entries.size() >= config.max_support_units:
		return false
	for existing in enemy_support_entries:
		if existing.character_id == unit.unit_id:
			return true
	enemy_support_entries.append(EnemySupportEntry.new(unit, ex_enabled))
	_sync_enemy_units()
	return true

func remove_enemy_support(index: int) -> void:
	if index >= 0 and index < enemy_support_entries.size():
		enemy_support_entries.remove_at(index)
		_sync_enemy_units()

func add_enemy_entry(unit: UnitData, lane: SpawnLane = SpawnLane.AUTO) -> bool:
	if unit == null:
		return false
	if unit.unit_type == CombatEnums.UnitType.SUPPORT:
		return add_enemy_support(unit)
	if enemy_entries.size() >= MAX_ENEMY_UNITS:
		return false
	enemy_entries.append(EnemySpawnEntry.new(unit, lane))
	_sync_enemy_units()
	return true

func remove_enemy_entry(index: int) -> void:
	if index >= 0 and index < enemy_entries.size():
		enemy_entries.remove_at(index)
		_sync_enemy_units()

func swap_enemy_entries(idx_a: int, idx_b: int) -> void:
	if idx_a < 0 or idx_a >= enemy_entries.size() or idx_b < 0 or idx_b >= enemy_entries.size():
		return
	var tmp: EnemySpawnEntry = enemy_entries[idx_a]
	enemy_entries[idx_a] = enemy_entries[idx_b]
	enemy_entries[idx_b] = tmp
	_sync_enemy_units()

func _sync_enemy_units() -> void:
	enemy_units.clear()
	for e in enemy_entries:
		enemy_units.append(e.unit_data)
	enemy_support_slots.clear()
	for s in enemy_support_entries:
		enemy_support_slots.append(s.unit_data)

## Updates an enemy entry's class override and applies sensible melee/ranged defaults.
static func apply_class_to_enemy(u: UnitData, new_class: CombatEnums.UnitClass) -> void:
	if u == null:
		return
	u.unit_class = new_class
	match new_class:
		CombatEnums.UnitClass.ARCHER:
			u.attack_range = 4.6
			u.is_ranged_projectile = true
		CombatEnums.UnitClass.MAGE:
			u.attack_range = 4.2
			u.is_ranged_projectile = true
		CombatEnums.UnitClass.FIGHTER:
			u.attack_range = 1.15
			u.is_ranged_projectile = false
		CombatEnums.UnitClass.GUARDIAN:
			u.attack_range = 1.15
			u.is_ranged_projectile = false
		CombatEnums.UnitClass.ASSASSIN:
			u.attack_range = 1.25
			u.is_ranged_projectile = false
		_:
			u.attack_range = 1.4
			u.is_ranged_projectile = false

## Rebuilds an EnemySpawnEntry's UnitData fresh from the canonical template + explicit overrides only.
static func apply_entry_overrides(entry: EnemySpawnEntry, base_template: UnitData, registry: GameDataRegistry) -> void:
	if entry == null or base_template == null or registry == null:
		return
	var fresh: UnitData = registry.clone_as_enemy(base_template)
	var keep_pos: CombatEnums.CombatPosition = entry.unit_data.combat_position if entry.unit_data != null else base_template.combat_position
	fresh.combat_position = keep_pos

	if entry.class_override >= 0:
		apply_class_to_enemy(fresh, entry.class_override as CombatEnums.UnitClass)
	if entry.attack_type_override >= 0:
		fresh.attack_type = entry.attack_type_override as CombatEnums.AttackType
	if entry.defense_type_override >= 0:
		fresh.defense_type = entry.defense_type_override as CombatEnums.DefenseType
	if not entry.ex_skill_enabled:
		fresh.ex_skill = null

	if entry.stat_overrides.has("max_hp") and float(entry.stat_overrides["max_hp"]) > 0.0:
		fresh.max_hp = float(entry.stat_overrides["max_hp"])
	if entry.stat_overrides.has("atk") and float(entry.stat_overrides["atk"]) > 0.0:
		fresh.atk = float(entry.stat_overrides["atk"])
	if entry.stat_overrides.has("attack_range") and float(entry.stat_overrides["attack_range"]) > 0.0:
		fresh.attack_range = float(entry.stat_overrides["attack_range"])

	entry.unit_data = fresh

static func spawn_lane_name(lane: SpawnLane) -> String:
	match lane:
		SpawnLane.TOP: return "TOP"
		SpawnLane.MID: return "MID"
		SpawnLane.BOT: return "BOT"
		_: return "AUTO"

static func parse_spawn_lane(raw: String) -> SpawnLane:
	match raw.to_upper():
		"TOP": return SpawnLane.TOP
		"MID": return SpawnLane.MID
		"BOT": return SpawnLane.BOT
		_: return SpawnLane.AUTO

static func parse_combat_position(raw: String) -> CombatEnums.CombatPosition:
	match raw.to_upper():
		"FRONT": return CombatEnums.CombatPosition.FRONT
		"BACK": return CombatEnums.CombatPosition.BACK
		_: return CombatEnums.CombatPosition.MIDDLE

func _sync_skill_order() -> void:
	var current_ids: Dictionary = {}
	for u in combat_slots:
		current_ids[u.unit_id] = true
	for s in support_slots:
		current_ids[s.unit_id] = true

	for i in range(skill_order_ids.size() - 1, -1, -1):
		if not current_ids.has(skill_order_ids[i]):
			skill_order_ids.remove_at(i)

	for u in combat_slots:
		if not skill_order_ids.has(u.unit_id):
			skill_order_ids.append(u.unit_id)
	for s in support_slots:
		if not skill_order_ids.has(s.unit_id):
			skill_order_ids.append(s.unit_id)

func get_skill_order_units() -> Array[UnitData]:
	_sync_skill_order()
	var by_id: Dictionary = {}
	for u in combat_slots:
		by_id[u.unit_id] = u
	for s in support_slots:
		by_id[s.unit_id] = s
	var ordered: Array[UnitData] = []
	for uid in skill_order_ids:
		if by_id.has(uid):
			ordered.append(by_id[uid])
	return ordered

func swap_skill_order(idx_a: int, idx_b: int) -> void:
	_sync_skill_order()
	if idx_a < 0 or idx_a >= skill_order_ids.size() or idx_b < 0 or idx_b >= skill_order_ids.size():
		return
	var tmp: String = skill_order_ids[idx_a]
	skill_order_ids[idx_a] = skill_order_ids[idx_b]
	skill_order_ids[idx_b] = tmp

## Computes 2D starting position using Ordered Slot Index + CombatPosition + optional SpawnLane.
func get_spawn_position_2d(
	faction: CombatEnums.Faction,
	slot_index: int,
	total_count: int,
	combat_pos: CombatEnums.CombatPosition,
	lane: SpawnLane = SpawnLane.AUTO
) -> Vector2:
	var dir_sign: float = -1.0 if faction == CombatEnums.Faction.PLAYER else 1.0
	var x: float = 0.0

	if faction == CombatEnums.Faction.PLAYER:
		var slot_x_offset: float = 335.0 + float(slot_index) * 56.0
		var pos_bias: float = 0.0
		match combat_pos:
			CombatEnums.CombatPosition.FRONT: pos_bias = -16.0
			CombatEnums.CombatPosition.MIDDLE: pos_bias = 0.0
			CombatEnums.CombatPosition.BACK: pos_bias = 16.0
		x = dir_sign * (slot_x_offset + pos_bias)
	else:
		var depth_x: float = 360.0
		match combat_pos:
			CombatEnums.CombatPosition.FRONT: depth_x = 240.0
			CombatEnums.CombatPosition.MIDDLE: depth_x = 365.0
			CombatEnums.CombatPosition.BACK: depth_x = 480.0
		x = dir_sign * (depth_x + float(slot_index % 3) * 18.0)

	x = clampf(x, config.arena_min_x + 24.0, config.arena_max_x - 24.0)

	var y_min: float = config.arena_min_y + 44.0
	var y_max: float = config.arena_max_y - 44.0
	var y: float = (y_min + y_max) * 0.5

	match lane:
		SpawnLane.TOP:
			y = y_min
		SpawnLane.MID:
			y = (y_min + y_max) * 0.5
		SpawnLane.BOT:
			y = y_max
		_:
			if total_count > 1:
				var t: float = float(slot_index) / float(total_count - 1)
				y = lerpf(y_min, y_max, t)

	return Vector2(x, y)

## Configures a PvE Slime Swarm Encounter without altering Player Party or Competitive AI Slot limits.
func configure_swarm(
	count: int,
	formation: CombatEnums.SwarmFormation,
	enemy_template: UnitData,
	preset_name: String = "",
	preset_id: String = ""
) -> void:
	swarm_enabled = true
	swarm_count = clampi(count, 1, 50)
	swarm_formation = formation
	swarm_enemy_template = enemy_template
	swarm_preset_id = preset_id
	swarm_preset_name = preset_name if not preset_name.is_empty() else ("Custom Swarm (%d • %s)" % [swarm_count, CombatEnums.swarm_formation_name(formation)])
	pvp_mode = false
	enemy_ai_profile = "UNIVERSAL"

func disable_swarm() -> void:
	swarm_enabled = false
	swarm_preset_id = ""
	swarm_preset_name = ""

## Returns metadata for the 4 built-in T02-09 Slime Swarm Test Presets.
static func get_swarm_presets() -> Array[Dictionary]:
	return [
		{
			"id": "swarm_01_small",
			"name": "Slime Swarm 01 — Small Group",
			"count": 5,
			"formation": CombatEnums.SwarmFormation.CLUSTERED,
			"desc": "5 Test Slimes • Clustered Formation",
		},
		{
			"id": "swarm_02_dense",
			"name": "Slime Swarm 02 — Dense Group",
			"count": 15,
			"formation": CombatEnums.SwarmFormation.CLUSTERED,
			"desc": "15 Test Slimes • Clustered Formation (Arc / Splash showcase)",
		},
		{
			"id": "swarm_03_linear",
			"name": "Slime Swarm 03 — Linear Rush",
			"count": 15,
			"formation": CombatEnums.SwarmFormation.LINEAR,
			"desc": "15 Test Slimes • Linear Formation (Spear Line showcase)",
		},
		{
			"id": "swarm_04_mass",
			"name": "Slime Swarm 04 — Mass Invasion",
			"count": 30,
			"formation": CombatEnums.SwarmFormation.SPREAD,
			"desc": "30 Test Slimes • Multi-direction Invasion approaching Player",
		},
	]

func apply_swarm_preset(preset_id: String, registry: GameDataRegistry) -> bool:
	if registry == null or not registry.enemies_by_id.has("test_slime"):
		return false
	var slime_tpl: UnitData = registry.enemies_by_id["test_slime"]
	for p in get_swarm_presets():
		if str(p["id"]) == preset_id:
			configure_swarm(
				int(p["count"]),
				int(p["formation"]) as CombatEnums.SwarmFormation,
				slime_tpl,
				str(p["name"]),
				preset_id
			)
			return true
	return false

## Generates deterministic, non-overlapping 2D spawn coordinates for PvE Slime Swarm Formations.
func get_swarm_spawn_positions_2d(count: int, formation: CombatEnums.SwarmFormation, seed_val: int = 202609) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	var n: int = clampi(count, 1, 50)
	var min_x: float = 95.0
	var max_x: float = config.arena_max_x - 26.0
	var min_y: float = config.arena_min_y + 24.0
	var max_y: float = config.arena_max_y - 24.0
	var mid_y: float = (min_y + max_y) * 0.5

	match formation:
		CombatEnums.SwarmFormation.CLUSTERED:
			# Compact hex-like cluster centered around x=230, y=mid_y (tight spacing for Arc / Splash tests)
			var rows: int = clampi(int(ceil(sqrt(float(n)))), 2, 6)
			var cols: int = int(ceil(float(n) / float(rows)))
			var step_x: float = 42.0
			var step_y: float = 28.0
			var start_x: float = clampf(210.0 - float(cols - 1) * step_x * 0.35, min_x, max_x - float(cols) * step_x)
			var start_y: float = mid_y - float(rows - 1) * step_y * 0.5
			for i in range(n):
				var r: int = i % rows
				var c: int = i / rows
				var stagger_x: float = 16.0 if (r % 2 == 1) else 0.0
				var px: float = clampf(start_x + float(c) * step_x + stagger_x, min_x, max_x)
				var py: float = clampf(start_y + float(r) * step_y, min_y, max_y)
				positions.append(Vector2(px, py))

		CombatEnums.SwarmFormation.LINEAR:
			# Aligned along the Player->Enemy attack vector (ideal for Spear Line piercing tests!)
			var per_file: int = mini(n, 10)
			var files: int = int(ceil(float(n) / float(per_file)))
			var span_x: float = max_x - 135.0
			var step_x: float = minf(42.0, span_x / maxf(1.0, float(per_file - 1)))
			for i in range(n):
				var f_idx: int = i / per_file
				var c_idx: int = i % per_file
				var y_off: float = (float(f_idx) - float(files - 1) * 0.5) * 26.0
				var px: float = clampf(135.0 + float(c_idx) * step_x + float(f_idx) * 14.0, min_x, max_x)
				var py: float = clampf(mid_y + y_off, min_y, max_y)
				positions.append(Vector2(px, py))

		CombatEnums.SwarmFormation.SPREAD:
			# Wide multi-direction formation spanning top/mid/bot lanes & depth waves
			var lanes: int = clampi(int(ceil(sqrt(float(n) * 1.4))), 3, 7)
			var cols: int = int(ceil(float(n) / float(lanes)))
			for i in range(n):
				var lane: int = i % lanes
				var col: int = i / lanes
				var t_y: float = float(lane) / maxf(1.0, float(lanes - 1))
				var t_x: float = float(col) / maxf(1.0, float(cols - 1)) if cols > 1 else 0.25
				var px: float = clampf(lerpf(115.0, max_x, t_x) + (18.0 if lane % 2 == 1 else 0.0), min_x, max_x)
				var py: float = clampf(lerpf(min_y, max_y, t_y), min_y, max_y)
				positions.append(Vector2(px, py))

		CombatEnums.SwarmFormation.RANDOM:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_val
			for i in range(n):
				var best_p := Vector2(rng.randf_range(120.0, max_x), rng.randf_range(min_y, max_y))
				for _attempt in range(8):
					var cand := Vector2(rng.randf_range(120.0, max_x), rng.randf_range(min_y, max_y))
					var too_close := false
					for prev in positions:
						if prev.distance_to(cand) < 34.0:
							too_close = true
							break
					if not too_close:
						best_p = cand
						break
				positions.append(best_p)

	return positions
