class_name CostManager
extends RefCounted
## Shared Cost resource pool (Blue Archive style).
## Regenerates over Battle Time proportionally to ALIVE on-field Combat Units.
## Off-field Support/Special units do NOT contribute to Cost Regeneration.

signal cost_changed(current_cost: float, max_cost: float)

var max_cost: float = 10.0
var current_cost: float = 5.0
var regen_per_combat_unit: float = 0.14
var active_combat_units: int = 0
var regen_per_second: float = 0.0

func configure(config: BattleConfig, alive_combat_count: int = 1) -> void:
	max_cost = config.max_cost
	current_cost = clampf(config.initial_cost, 0.0, max_cost)
	regen_per_combat_unit = config.cost_regen_per_combat_unit
	set_active_combat_units(alive_combat_count)
	cost_changed.emit(current_cost, max_cost)

func set_active_combat_units(alive_count: int) -> void:
	active_combat_units = maxi(0, alive_count)
	regen_per_second = float(active_combat_units) * regen_per_combat_unit

func get_effective_regen_per_second() -> float:
	return regen_per_second

func step(battle_delta: float) -> void:
	if battle_delta <= 0.0 or current_cost >= max_cost or regen_per_second <= 0.0:
		return
	var prev := current_cost
	current_cost = minf(max_cost, current_cost + regen_per_second * battle_delta)
	if not is_equal_approx(prev, current_cost):
		cost_changed.emit(current_cost, max_cost)

func can_afford(cost: float) -> bool:
	return current_cost + 0.0001 >= cost

func spend(cost: float) -> bool:
	if not can_afford(cost):
		return false
	current_cost = maxf(0.0, current_cost - cost)
	cost_changed.emit(current_cost, max_cost)
	return true
