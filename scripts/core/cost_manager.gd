class_name CostManager
extends RefCounted
## Shared Cost resource pool (Blue Archive style).
## Regenerates over Battle Time; all EX Skills draw from this shared pool.

signal cost_changed(current_cost: float, max_cost: float)

var max_cost: float = 10.0
var current_cost: float = 5.0
var regen_per_second: float = 1.0 / 3.0

func configure(config: BattleConfig) -> void:
	max_cost = config.max_cost
	current_cost = clampf(config.initial_cost, 0.0, max_cost)
	regen_per_second = config.cost_regen_per_second
	cost_changed.emit(current_cost, max_cost)

func step(battle_delta: float) -> void:
	if battle_delta <= 0.0 or current_cost >= max_cost:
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
