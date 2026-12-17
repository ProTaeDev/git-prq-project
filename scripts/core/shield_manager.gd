class_name ShieldManager
extends RefCounted
## Manages active Shields for a single CombatUnit.
## Prototype rules:
## - Shield absorbs damage before HP.
## - Pink Warden replaces existing shield from the same skill_id.
## - Shield expires when capacity reaches 0 or duration expires.

class ShieldInstance:
	var skill_id: String
	var source_unit: Node
	var max_amount: float
	var remaining_amount: float
	var remaining_duration: float

	func _init(p_skill_id: String, p_source: Node, p_amount: float, p_duration: float) -> void:
		skill_id = p_skill_id
		source_unit = p_source
		max_amount = p_amount
		remaining_amount = p_amount
		remaining_duration = p_duration

var owner_unit: Node
var shields: Array[ShieldInstance] = []

func _init(unit: Node) -> void:
	owner_unit = unit

func apply_shield(skill_id: String, source: Node, amount: float, duration: float) -> void:
	if amount <= 0.0 or duration <= 0.0:
		return
	# Replace existing shield from the same skill_id
	for i in range(shields.size() - 1, -1, -1):
		if shields[i].skill_id == skill_id:
			shields.remove_at(i)
	shields.append(ShieldInstance.new(skill_id, source, amount, duration))
	CombatEvents.shield_applied.emit(source, owner_unit, amount, duration, skill_id)

func step(battle_delta: float) -> void:
	if battle_delta <= 0.0 or shields.is_empty():
		return
	for i in range(shields.size() - 1, -1, -1):
		shields[i].remaining_duration -= battle_delta
		if shields[i].remaining_duration <= 0.0:
			shields.remove_at(i)
			CombatEvents.shield_broken.emit(owner_unit, true)

## Absorbs incoming damage. Returns { "absorbed": float, "remaining_damage": float }.
func absorb_damage(damage: float) -> Dictionary:
	var remaining_damage: float = damage
	var total_absorbed: float = 0.0
	if shields.is_empty() or damage <= 0.0:
		return { "absorbed": 0.0, "remaining_damage": damage }

	for i in range(shields.size() - 1, -1, -1):
		if remaining_damage <= 0.0:
			break
		var s: ShieldInstance = shields[i]
		var absorbed := minf(s.remaining_amount, remaining_damage)
		s.remaining_amount -= absorbed
		remaining_damage -= absorbed
		total_absorbed += absorbed
		if s.remaining_amount <= 0.01:
			shields.remove_at(i)
			CombatEvents.shield_broken.emit(owner_unit, false)

	if total_absorbed > 0.0:
		CombatEvents.shield_hit.emit(owner_unit, total_absorbed, get_total_shield())

	return { "absorbed": total_absorbed, "remaining_damage": remaining_damage }

func get_total_shield() -> float:
	var total: float = 0.0
	for s in shields:
		total += s.remaining_amount
	return total

func clear_all() -> void:
	shields.clear()
