class_name FormationManager
extends RefCounted
## Manages Dual 3x3 Formation Grids (Player Left, Enemy Right) and world-space coordinates.
##
## Player Grid: col 0 = BACK, col 1 = MID, col 2 = FRONT; row 0 = top(1), 1 = mid(2), 2 = bot(3)
## Enemy Grid:  col 0 = FRONT, col 1 = MID, col 2 = BACK; row 0 = top(1), 1 = mid(2), 2 = bot(3)

const COLS: int = 3
const ROWS: int = 3

var config: BattleConfig
## slot Vector2i(col, row) -> UnitData
var player_grid: Dictionary = {}
var enemy_grid: Dictionary = {}
## Support units do not occupy formation slots
var player_supports: Array[UnitData] = []
var enemy_supports: Array[UnitData] = []
## Configured EX Skill Card order (unit_ids of currently selected party members)
var skill_order_ids: Array[String] = []

func _init(battle_config: BattleConfig) -> void:
	config = battle_config

func clear_player() -> void:
	player_grid.clear()
	player_supports.clear()
	skill_order_ids.clear()

func clear_enemy() -> void:
	enemy_grid.clear()
	enemy_supports.clear()

static func is_valid_slot(slot: Vector2i) -> bool:
	return slot.x >= 0 and slot.x < COLS and slot.y >= 0 and slot.y < ROWS

static func slot_label(faction: CombatEnums.Faction, slot: Vector2i) -> String:
	var row_num: int = slot.y + 1
	if faction == CombatEnums.Faction.PLAYER:
		match slot.x:
			0: return "B%d" % row_num
			1: return "M%d" % row_num
			2: return "F%d" % row_num
	else:
		match slot.x:
			0: return "F%d" % row_num
			1: return "M%d" % row_num
			2: return "B%d" % row_num
	return "?"

func place_player_combat(unit: UnitData, slot: Vector2i) -> bool:
	if unit == null or unit.unit_type != CombatEnums.UnitType.COMBAT:
		return false
	if not is_valid_slot(slot):
		return false
	var existing_slot := find_player_unit_slot(unit.unit_id)
	if existing_slot != Vector2i(-1, -1):
		if existing_slot == slot:
			return true
		# Swap if target slot is occupied
		if player_grid.has(slot):
			var other: UnitData = player_grid[slot]
			player_grid[existing_slot] = other
			player_grid[slot] = unit
		else:
			player_grid.erase(existing_slot)
			player_grid[slot] = unit
		return true
	# New placement: check capacity unless replacing an existing slot
	if not player_grid.has(slot) and player_grid.size() >= config.max_combat_units:
		return false
	player_grid[slot] = unit
	_sync_skill_order()
	return true

func auto_place_player_combat(unit: UnitData) -> bool:
	if unit == null or unit.unit_type != CombatEnums.UnitType.COMBAT:
		return false
	if find_player_unit_slot(unit.unit_id) != Vector2i(-1, -1):
		return true
	if player_grid.size() >= config.max_combat_units:
		return false
	# Prefer front row for melee/tanks, back row for ranged
	var is_ranged: bool = unit.behavior_profile != null and unit.behavior_profile.is_ranged
	var col_order: Array[int] = [0, 1, 2]
	if not is_ranged:
		col_order = [2, 1, 0]
	var row_order: Array[int] = [1, 0, 2]
	for c in col_order:
		for r in row_order:
			var slot := Vector2i(c, r)
			if not player_grid.has(slot):
				player_grid[slot] = unit
				_sync_skill_order()
				return true
	return false

func remove_player_slot(slot: Vector2i) -> void:
	player_grid.erase(slot)
	_sync_skill_order()

func remove_player_unit(unit_id: String) -> void:
	var slot := find_player_unit_slot(unit_id)
	if slot != Vector2i(-1, -1):
		player_grid.erase(slot)
	for i in range(player_supports.size() - 1, -1, -1):
		if player_supports[i].unit_id == unit_id:
			player_supports.remove_at(i)
	_sync_skill_order()

func find_player_unit_slot(unit_id: String) -> Vector2i:
	for slot in player_grid.keys():
		var u: UnitData = player_grid[slot]
		if u.unit_id == unit_id:
			return slot
	return Vector2i(-1, -1)

func add_player_support(unit: UnitData) -> bool:
	if unit == null or unit.unit_type != CombatEnums.UnitType.SUPPORT:
		return false
	for u in player_supports:
		if u.unit_id == unit.unit_id:
			return true
	if player_supports.size() >= config.max_support_units:
		return false
	player_supports.append(unit)
	_sync_skill_order()
	return true

func has_player_unit(unit_id: String) -> bool:
	if find_player_unit_slot(unit_id) != Vector2i(-1, -1):
		return true
	for u in player_supports:
		if u.unit_id == unit_id:
			return true
	return false

func get_player_combat_count() -> int:
	return player_grid.size()

func get_player_support_count() -> int:
	return player_supports.size()

func place_enemy_combat(unit: UnitData, slot: Vector2i) -> bool:
	if unit == null or not is_valid_slot(slot):
		return false
	enemy_grid[slot] = unit
	return true

func move_or_swap_enemy_slot(from_slot: Vector2i, to_slot: Vector2i) -> void:
	if not is_valid_slot(from_slot) or not is_valid_slot(to_slot) or from_slot == to_slot:
		return
	if not enemy_grid.has(from_slot):
		return
	var moving: UnitData = enemy_grid[from_slot]
	if enemy_grid.has(to_slot):
		enemy_grid[from_slot] = enemy_grid[to_slot]
		enemy_grid[to_slot] = moving
	else:
		enemy_grid.erase(from_slot)
		enemy_grid[to_slot] = moving

func remove_enemy_slot(slot: Vector2i) -> void:
	enemy_grid.erase(slot)

func _sync_skill_order() -> void:
	var current_by_id: Dictionary = {}
	for u in player_grid.values():
		current_by_id[u.unit_id] = u
	for s in player_supports:
		current_by_id[s.unit_id] = s

	# Keep existing order for members still in party
	for i in range(skill_order_ids.size() - 1, -1, -1):
		if not current_by_id.has(skill_order_ids[i]):
			skill_order_ids.remove_at(i)

	# Append newly added members
	for uid in current_by_id.keys():
		if not skill_order_ids.has(uid):
			skill_order_ids.append(uid)

func get_skill_order_units() -> Array[UnitData]:
	_sync_skill_order()
	var by_id: Dictionary = {}
	for u in player_grid.values():
		by_id[u.unit_id] = u
	for s in player_supports:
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

## Converts a formation slot into 3D world position on the Y=0 battlefield plane.
## Player is on -X side facing +X; Enemy is on +X side facing -X.
func get_slot_world_position(faction: CombatEnums.Faction, slot: Vector2i) -> Vector3:
	var u: float = config.battle_unit_size
	var half_gap: float = config.formation_gap_units * 0.5 * u
	var z: float = float(slot.y - 1) * u
	var x: float = 0.0
	if faction == CombatEnums.Faction.PLAYER:
		# col 2 (Front) is closest to center (-half_gap), col 0 (Back) is farthest (-half_gap - 2*u)
		x = -(half_gap + float(2 - slot.x) * u)
	else:
		# col 0 (Front) is closest to center (+half_gap), col 2 (Back) is farthest (+half_gap + 2*u)
		x = half_gap + float(slot.x) * u
	return Vector3(x, 0.0, z)
