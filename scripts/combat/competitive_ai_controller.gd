class_name CompetitiveAIController
extends RefCounted
## Competitive AI Controller (2D v1.1 — Test Round 02).
## "Same Character, Same Combat Rules, Different Decision Logic."
##
## Uses the EXACT same Shared Cost (CostManager), Skill Card Hand/Rotation (SkillCardManager),
## Target Validation (TargetingSystem), and 5-Stage Skill Execution Pipeline (SkillEngine) as the Player.
## - NO individual EX Cooldowns (strictly Shared Cost + Card Rotation).
## - Supports saving/accumulating Cost for high-impact EX Skills in hand (e.g. Violet Mist, Thorn Shot).

var battle_manager: Node
var cost_manager: CostManager
var card_manager: SkillCardManager
var skill_engine: SkillEngine
var config: BattleConfig

var _decision_timer: float = 0.0
var _decision_interval: float = 0.45
var _planned_card_index: int = -1
var _planned_cost: float = 0.0
var _last_decision_note: String = "Idle"

func _init(
	p_battle_manager: Node,
	p_cost_manager: CostManager,
	p_card_manager: SkillCardManager,
	p_skill_engine: SkillEngine,
	p_config: BattleConfig
) -> void:
	battle_manager = p_battle_manager
	cost_manager = p_cost_manager
	card_manager = p_card_manager
	skill_engine = p_skill_engine
	config = p_config

func reset() -> void:
	_decision_timer = 0.75 # Small grace window at battle start before first AI evaluation
	_planned_card_index = -1
	_planned_cost = 0.0
	_last_decision_note = "Ready"

func get_last_decision_note() -> String:
	return _last_decision_note

func is_saving_cost() -> bool:
	return _planned_card_index >= 0 and _planned_cost > cost_manager.current_cost + 0.001

func step(battle_delta: float) -> void:
	if battle_delta <= 0.0 or card_manager == null or card_manager.hand.is_empty():
		return

	_decision_timer -= battle_delta
	if _decision_timer > 0.0:
		return
	_decision_timer = _decision_interval

	_evaluate_and_act()

func _evaluate_and_act() -> void:
	var all_units: Array = battle_manager.get_all_combat_units()
	var best_overall_idx: int = -1
	var best_overall_score: float = -1.0
	var best_overall_plan: Dictionary = {}

	var best_affordable_idx: int = -1
	var best_affordable_score: float = -1.0
	var best_affordable_plan: Dictionary = {}

	var cur_cost: float = cost_manager.current_cost

	for i in range(card_manager.hand.size()):
		var entry: SkillCardManager.CardEntry = card_manager.hand[i]
		if entry == null or entry.owner_unit == null or entry.skill_data == null:
			continue
		if not is_instance_valid(entry.owner_unit) or not entry.owner_unit.is_alive():
			continue
		if skill_engine.is_unit_casting(entry.owner_unit):
			continue

		var plan := _plan_skill_target(entry.owner_unit, entry.skill_data, all_units)
		if not plan.get("valid", false):
			continue

		var score: float = float(plan.get("score", 0.0))
		if score <= 0.0:
			continue

		if score > best_overall_score:
			best_overall_score = score
			best_overall_idx = i
			best_overall_plan = plan

		if cost_manager.can_afford(entry.skill_data.cost) and score > best_affordable_score:
			best_affordable_score = score
			best_affordable_idx = i
			best_affordable_plan = plan

	if best_overall_idx < 0:
		_planned_card_index = -1
		_planned_cost = 0.0
		_last_decision_note = "Waiting for valid target"
		return

	var top_entry: SkillCardManager.CardEntry = card_manager.hand[best_overall_idx]

	# Cost Saving / Accumulation Rule:
	# If the highest-value EX Skill in hand is slightly unaffordable right now, SAVE Cost for it
	# unless we have an urgent emergency affordable skill (score >= 95) or Cost is nearly capped (>= 9.0).
	if not cost_manager.can_afford(top_entry.skill_data.cost):
		var urgent_override: bool = (best_affordable_idx >= 0 and (best_affordable_score >= 95.0 or cur_cost >= cost_manager.max_cost - 1.0))
		if not urgent_override:
			_planned_card_index = best_overall_idx
			_planned_cost = top_entry.skill_data.cost
			_last_decision_note = "Saving %.0f Cost for %s" % [_planned_cost, top_entry.skill_data.display_name]
			return

	var chosen_idx: int = best_overall_idx if cost_manager.can_afford(top_entry.skill_data.cost) else best_affordable_idx
	if chosen_idx < 0:
		return

	var chosen_entry: SkillCardManager.CardEntry = card_manager.hand[chosen_idx]
	var chosen_plan: Dictionary = best_overall_plan if chosen_idx == best_overall_idx else best_affordable_plan
	var validation: Dictionary = chosen_plan["validation"]

	# Final safety validation before spending Shared Cost (exact same rule as Player!)
	if not validation.get("valid", false) or not cost_manager.can_afford(chosen_entry.skill_data.cost):
		return
	if not cost_manager.spend(chosen_entry.skill_data.cost):
		return

	_planned_card_index = -1
	_planned_cost = 0.0
	_last_decision_note = "Cast %s (%s)" % [chosen_entry.skill_data.display_name, chosen_entry.unit_data.display_name]
	card_manager.consume_and_rotate(chosen_idx)
	skill_engine.execute_ex_skill(chosen_entry.owner_unit, chosen_entry.skill_data, validation)

## Plans and validates a candidate EX Skill for an AI caster using TargetingSystem.validate_skill_target().
func _plan_skill_target(caster: Node, skill: SkillData, all_units: Array) -> Dictionary:
	var allies := TargetingSystem.get_allies(caster, all_units, true)
	var opponents := TargetingSystem.get_opponents(caster, all_units)

	match skill.targeting_type:
		CombatEnums.TargetingType.SELF:
			if not (caster is CombatUnit):
				return { "valid": false }
			var cu := caster as CombatUnit
			var has_shield: bool = cu.shield_manager.get_total_shield() > cu.max_hp * 0.12
			if has_shield:
				return { "valid": false }
			var hp_ratio: float = cu.current_hp / maxf(1.0, cu.max_hp)
			var val := TargetingSystem.validate_skill_target(caster, skill, cu.global_position, cu, all_units, config)
			if not val.get("valid", false):
				return { "valid": false }
			# Cast Pink Warden once engaged or missing HP
			var engaged := false
			for opp in opponents:
				if TargetingSystem.ground_dist(cu.global_position, (opp as Node2D).global_position, config) <= config.battle_unit_pixels * 2.8:
					engaged = true
					break
			if not engaged and hp_ratio > 0.96:
				return { "valid": false }
			var score: float = 72.0 + (1.0 - hp_ratio) * 45.0
			return { "valid": true, "score": score, "validation": val }

		CombatEnums.TargetingType.SINGLE_ALLY:
			var lowest: CombatUnit = null
			var lowest_ratio: float = 1.0
			for a in allies:
				if a is CombatUnit and a.is_alive():
					var r: float = a.current_hp / maxf(1.0, a.max_hp)
					if r < lowest_ratio:
						lowest_ratio = r
						lowest = a
			if lowest == null or lowest_ratio > 0.78:
				return { "valid": false } # Don't waste heal on healthy allies
			var val := TargetingSystem.validate_skill_target(caster, skill, lowest.global_position, lowest, all_units, config)
			if not val.get("valid", false):
				return { "valid": false }
			var score: float = 65.0 + (1.0 - lowest_ratio) * 75.0 # Emergency > 100 when HP < 50%
			return { "valid": true, "score": score, "validation": val }

		CombatEnums.TargetingType.SINGLE_ENEMY:
			if opponents.is_empty():
				return { "valid": false }
			var best_val: Dictionary = {}
			var best_score: float = -1.0
			for opp in opponents:
				if not (opp is CombatUnit):
					continue
				var ou := opp as CombatUnit
				var val := TargetingSystem.validate_skill_target(caster, skill, ou.global_position, ou, all_units, config)
				if not val.get("valid", false):
					continue
				var hp_ratio: float = ou.current_hp / maxf(1.0, ou.max_hp)
				# Prefer low-HP targets and backline glass cannons (Archer/Mage)
				var backline_bonus: float = 18.0 if ou.unit_data.combat_position == CombatEnums.CombatPosition.BACK else 0.0
				var score: float = 68.0 + (1.0 - hp_ratio) * 28.0 + backline_bonus
				if score > best_score:
					best_score = score
					best_val = val
			if best_score < 0.0:
				return { "valid": false }
			return { "valid": true, "score": best_score, "validation": best_val }

		CombatEnums.TargetingType.DIRECTIONAL_CONE:
			if opponents.is_empty() or not (caster is Node2D):
				return { "valid": false }
			var best_val: Dictionary = {}
			var best_hits: int = 0
			for opp in opponents:
				var o2d := opp as Node2D
				var val := TargetingSystem.validate_skill_target(caster, skill, o2d.global_position, null, all_units, config)
				if not val.get("valid", false):
					continue
				var hits: int = (val.get("affected_units", []) as Array).size()
				if hits > best_hits:
					best_hits = hits
					best_val = val
			if best_hits <= 0:
				return { "valid": false }
			var score: float = 62.0 + float(best_hits) * 20.0
			return { "valid": true, "score": score, "validation": best_val }

		CombatEnums.TargetingType.CIRCULAR_GROUND:
			if opponents.is_empty() or not (caster is Node2D):
				return { "valid": false }
			var best_val: Dictionary = {}
			var best_hits: int = 0
			for opp in opponents:
				var o2d := opp as Node2D
				var val := TargetingSystem.validate_skill_target(caster, skill, o2d.global_position, null, all_units, config)
				if not val.get("valid", false):
					continue
				var hits: int = (val.get("affected_units", []) as Array).size()
				if hits > best_hits:
					best_hits = hits
					best_val = val
			if best_hits <= 0:
				return { "valid": false }
			# High value AoE + Slow (especially when hitting 2+ units -> encourages saving 4 Cost!)
			var score: float = 70.0 + float(best_hits) * 24.0
			return { "valid": true, "score": score, "validation": best_val }

	return { "valid": false }
