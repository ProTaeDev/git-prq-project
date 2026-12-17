class_name BattleManager
extends Node
## Central Combat Simulation Orchestrator.
## Owns BattleTimer, CostManager, SkillCardManager, DamageCalculator, SkillEngine,
## and manages CombatUnits + SupportUnits for both factions.

signal units_spawned(player_combat: Array, enemy_combat: Array, player_supports: Array)
signal skill_selection_changed(selected_index: int, card: SkillCardManager.CardEntry)

var config: BattleConfig
var damage_matrix: DamageMatrixData
var formation_manager: FormationManager
var battle_timer: BattleTimer
var cost_manager: CostManager
var card_manager: SkillCardManager
var damage_calculator: DamageCalculator
var skill_engine: SkillEngine

var battle_state: CombatEnums.BattleState = CombatEnums.BattleState.PRE_BATTLE
var current_stage: StageData
var units_container: Node3D

var player_combat_units: Array[CombatUnit] = []
var enemy_combat_units: Array[CombatUnit] = []
var player_support_units: Array[SupportUnit] = []
var enemy_support_units: Array[SupportUnit] = []

var focus_target: CombatUnit = null
var selected_card_index: int = -1
var _active_skill_scene: Dictionary = {}

func setup(p_config: BattleConfig, p_matrix: DamageMatrixData, p_formation: FormationManager, p_units_container: Node3D) -> void:
	config = p_config
	damage_matrix = p_matrix
	formation_manager = p_formation
	units_container = p_units_container

	battle_timer = BattleTimer.new()
	cost_manager = CostManager.new()
	card_manager = SkillCardManager.new()
	damage_calculator = DamageCalculator.new(damage_matrix)
	skill_engine = SkillEngine.new(self, damage_calculator, config)

	if not CombatEvents.unit_defeated.is_connected(_on_unit_defeated):
		CombatEvents.unit_defeated.connect(_on_unit_defeated)

func start_battle(stage: StageData) -> bool:
	if formation_manager.get_player_combat_count() <= 0:
		return false

	current_stage = stage
	_cancel_skill_scene()
	_clear_units()
	skill_engine.reset()
	focus_target = null
	selected_card_index = -1

	# Spawn Player Combat Units
	for slot in formation_manager.player_grid.keys():
		var udata: UnitData = formation_manager.player_grid[slot]
		var unit := _spawn_combat_unit(udata, CombatEnums.Faction.PLAYER, slot)
		player_combat_units.append(unit)

	# Spawn Player Support Units (off-field)
	for sdata in formation_manager.player_supports:
		var sup := SupportUnit.new()
		sup.name = "Support_%s" % sdata.unit_id
		sup.initialize(sdata, CombatEnums.Faction.PLAYER, self)
		add_child(sup)
		player_support_units.append(sup)

	# Spawn Enemy Combat Units
	for slot in formation_manager.enemy_grid.keys():
		var edata: UnitData = formation_manager.enemy_grid[slot]
		var unit := _spawn_combat_unit(edata, CombatEnums.Faction.ENEMY, slot)
		enemy_combat_units.append(unit)

	# Initialize Cost, Cards (respecting configured Skill Order), Timer
	cost_manager.configure(config)
	var all_player_card_owners: Array = []
	all_player_card_owners.append_array(player_combat_units)
	all_player_card_owners.append_array(player_support_units)
	var ordered_ids: Array[String] = formation_manager.skill_order_ids.duplicate()
	card_manager.initialize(all_player_card_owners, config.card_hand_size, ordered_ids.is_empty(), ordered_ids)

	var duration: float = stage.battle_duration if stage != null else config.default_battle_duration
	battle_timer.reset(duration)
	battle_timer.start()

	_set_battle_state(CombatEnums.BattleState.RUNNING)
	units_spawned.emit(player_combat_units, enemy_combat_units, player_support_units)
	CombatEvents.battle_started.emit(stage)
	return true

func stop_to_pre_battle() -> void:
	battle_timer.stop()
	cancel_skill_selection()
	_cancel_skill_scene()
	_clear_units()
	focus_target = null
	_set_battle_state(CombatEnums.BattleState.PRE_BATTLE)

## Respawns a fresh wave of the current stage's enemies while preserving party state, Cost, Cards, and Timer.
func respawn_enemies() -> void:
	if current_stage == null or battle_state == CombatEnums.BattleState.PRE_BATTLE:
		return
	cancel_skill_selection()
	_cancel_skill_scene()
	set_focus_target(null)
	skill_engine.clear_pending_enemy_impacts()
	for p in player_combat_units:
		if is_instance_valid(p):
			p.clear_pending_targets()
	for u in enemy_combat_units:
		if is_instance_valid(u):
			u.queue_free()
	enemy_combat_units.clear()

	for slot in formation_manager.enemy_grid.keys():
		var edata: UnitData = formation_manager.enemy_grid[slot]
		var unit := _spawn_combat_unit(edata, CombatEnums.Faction.ENEMY, slot)
		enemy_combat_units.append(unit)

	# If battle had just ended in Victory (and player still has alive units & time), resume seamlessly
	if battle_state == CombatEnums.BattleState.VICTORY and not battle_timer.is_expired():
		battle_timer.start()
		_set_battle_state(CombatEnums.BattleState.RUNNING)

	units_spawned.emit(player_combat_units, enemy_combat_units, player_support_units)

func _spawn_combat_unit(udata: UnitData, faction: CombatEnums.Faction, slot: Vector2i) -> CombatUnit:
	var unit := CombatUnit.new()
	unit.name = "%s_%s_%d_%d" % ["P" if faction == CombatEnums.Faction.PLAYER else "E", udata.unit_id, slot.x, slot.y]
	units_container.add_child(unit)
	unit.global_position = formation_manager.get_slot_world_position(faction, slot)
	unit.initialize(udata, faction, slot, self)
	return unit

func _clear_units() -> void:
	for u in player_combat_units:
		if is_instance_valid(u):
			u.queue_free()
	for u in enemy_combat_units:
		if is_instance_valid(u):
			u.queue_free()
	for s in player_support_units:
		if is_instance_valid(s):
			s.queue_free()
	for s in enemy_support_units:
		if is_instance_valid(s):
			s.queue_free()
	player_combat_units.clear()
	enemy_combat_units.clear()
	player_support_units.clear()
	enemy_support_units.clear()

func is_in_skill_scene() -> bool:
	return not _active_skill_scene.is_empty()

func _cancel_skill_scene() -> void:
	if _active_skill_scene.is_empty():
		return
	var caster: Node = _active_skill_scene.get("caster", null)
	var skill: SkillData = _active_skill_scene.get("skill", null)
	_active_skill_scene.clear()
	CombatEvents.skill_scene_ended.emit(caster, skill)

func _start_skill_scene(caster: Node, skill: SkillData, validation: Dictionary) -> void:
	var dur: float = maxf(0.1, config.ex_skill_scene_duration)
	_active_skill_scene = {
		"caster": caster,
		"skill": skill,
		"validation": validation,
		"elapsed": 0.0,
		"duration": dur,
	}
	if caster is CombatUnit and is_instance_valid(caster):
		var target_pos: Vector3 = validation.get("resolved_pos", caster.global_position)
		if validation.get("resolved_unit", null) != caster:
			caster.face_position(target_pos)
		caster.anim_state = CombatEnums.UnitAnimState.SKILL_CAST
	CombatEvents.skill_scene_started.emit(caster, skill, dur)

func _finish_skill_scene() -> void:
	if _active_skill_scene.is_empty():
		return
	var caster: Node = _active_skill_scene["caster"]
	var skill: SkillData = _active_skill_scene["skill"]
	var validation: Dictionary = _active_skill_scene["validation"]
	_active_skill_scene.clear()
	CombatEvents.skill_scene_ended.emit(caster, skill)
	# Proceed directly into the M03B Casting Pipeline (never duplicates cost or damage)
	if is_instance_valid(caster) and caster.is_alive():
		skill_engine.execute_ex_skill(caster, skill, validation)

func _process(delta: float) -> void:
	if battle_state != CombatEnums.BattleState.RUNNING:
		return

	# M03D: While Short EX Skill Scene is playing, Battle Time, Cost Regen, and Combat Simulation pause
	if is_in_skill_scene():
		var scene_delta := delta * battle_timer.speed_multiplier
		_active_skill_scene["elapsed"] = float(_active_skill_scene["elapsed"]) + scene_delta
		var dur: float = maxf(0.05, float(_active_skill_scene["duration"]))
		var progress := clampf(float(_active_skill_scene["elapsed"]) / dur, 0.0, 1.0)
		CombatEvents.skill_scene_updated.emit(progress)
		if float(_active_skill_scene["elapsed"]) >= dur:
			_finish_skill_scene()
		return

	var b_delta := battle_timer.step(delta)
	if b_delta <= 0.0:
		return

	cost_manager.step(b_delta)
	skill_engine.step(b_delta)

	var all_combat := get_all_combat_units()
	for u in player_combat_units:
		if is_instance_valid(u) and u.is_alive():
			u.step_simulation(b_delta, all_combat, focus_target, config)
	for u in enemy_combat_units:
		if is_instance_valid(u) and u.is_alive():
			u.step_simulation(b_delta, all_combat, null, config)
	for s in player_support_units:
		if is_instance_valid(s):
			s.step_simulation(b_delta, skill_engine)

	_check_victory_or_defeat()

func _check_victory_or_defeat() -> void:
	# Rule: Check Victory before Timeout if both occur on the same simulation tick.
	var alive_enemies := 0
	for e in enemy_combat_units:
		if is_instance_valid(e) and e.is_alive():
			alive_enemies += 1

	if alive_enemies == 0:
		_end_battle(true, "All enemies defeated!")
		return

	# Rule: Support units remaining off-field cannot keep battle alive if all Combat Units fall.
	var alive_players := 0
	for p in player_combat_units:
		if is_instance_valid(p) and p.is_alive():
			alive_players += 1

	if alive_players == 0:
		_end_battle(false, "All party Combat Units defeated.")
		return

	if battle_timer.is_expired():
		_end_battle(false, "Battle Timer expired.")
		return

func _end_battle(victory: bool, reason: String) -> void:
	battle_timer.stop()
	cancel_skill_selection()
	_cancel_skill_scene()
	_set_battle_state(CombatEnums.BattleState.VICTORY if victory else CombatEnums.BattleState.DEFEAT)
	CombatEvents.battle_ended.emit(victory, reason)

func _set_battle_state(new_state: CombatEnums.BattleState) -> void:
	battle_state = new_state
	CombatEvents.battle_state_changed.emit(new_state)

func toggle_pause() -> void:
	if battle_state == CombatEnums.BattleState.RUNNING:
		battle_timer.set_paused(true)
		_set_battle_state(CombatEnums.BattleState.PAUSED)
	elif battle_state == CombatEnums.BattleState.PAUSED:
		battle_timer.set_paused(false)
		_set_battle_state(CombatEnums.BattleState.RUNNING)

func set_battle_speed(mult: float) -> void:
	battle_timer.set_speed(mult)

func set_focus_target(unit: CombatUnit) -> void:
	if not config.enable_focus_target:
		return
	if focus_target != null and is_instance_valid(focus_target):
		focus_target.set_focus_highlight(false)
	if unit != null and unit.is_alive() and unit.faction == CombatEnums.Faction.ENEMY:
		focus_target = unit
		focus_target.set_focus_highlight(true)
	else:
		focus_target = null
	CombatEvents.focus_target_changed.emit(focus_target)

## Skill Selection Flow: Select -> Check Cost -> Aim/Validate -> Confirm -> Consume Cost -> Execute -> Rotate
func select_skill_card(hand_index: int) -> bool:
	if battle_state != CombatEnums.BattleState.RUNNING or is_in_skill_scene():
		return false
	if selected_card_index == hand_index:
		cancel_skill_selection()
		return false
	var card := card_manager.get_card_at(hand_index)
	if card == null or card.owner_unit == null or not card.owner_unit.is_alive():
		return false
	if skill_engine.is_unit_casting(card.owner_unit):
		return false
	if not cost_manager.can_afford(card.skill_data.cost):
		return false

	selected_card_index = hand_index
	battle_timer.set_aiming_scale(config.aiming_time_scale)
	skill_selection_changed.emit(selected_card_index, card)
	return true

func cancel_skill_selection() -> void:
	if selected_card_index == -1:
		return
	selected_card_index = -1
	battle_timer.set_aiming_scale(1.0)
	_clear_all_target_highlights()
	skill_selection_changed.emit(-1, null)

func get_selected_card() -> SkillCardManager.CardEntry:
	if selected_card_index < 0:
		return null
	return card_manager.get_card_at(selected_card_index)

func preview_selected_skill(cursor_world_pos: Vector3, hovered_unit: Node) -> Dictionary:
	var card := get_selected_card()
	if card == null:
		return {}
	var validation := TargetingSystem.validate_skill_target(
		card.owner_unit,
		card.skill_data,
		cursor_world_pos,
		hovered_unit,
		get_all_combat_units(),
		config
	)
	_clear_all_target_highlights()
	var affected: Array = validation.get("affected_units", [])
	var is_valid: bool = validation.get("valid", false)
	for u in affected:
		if u is CombatUnit and is_instance_valid(u):
			u.set_target_highlight(true, is_valid)
	if not is_valid and validation.get("resolved_unit", null) is CombatUnit:
		validation["resolved_unit"].set_target_highlight(true, false)
	return validation

## Confirms the currently selected EX Skill. Never consumes Cost if target is invalid or out of range.
func confirm_selected_skill(cursor_world_pos: Vector3, hovered_unit: Node) -> Dictionary:
	if is_in_skill_scene():
		return { "executed": false, "reason": "Skill Scene in progress" }
	var card := get_selected_card()
	if card == null:
		return { "executed": false, "reason": "No card selected" }
	if not cost_manager.can_afford(card.skill_data.cost):
		cancel_skill_selection()
		return { "executed": false, "reason": "Insufficient Cost" }
	if skill_engine.is_unit_casting(card.owner_unit):
		cancel_skill_selection()
		return { "executed": false, "reason": "%s is already casting!" % card.unit_data.display_name }

	var validation := TargetingSystem.validate_skill_target(
		card.owner_unit,
		card.skill_data,
		cursor_world_pos,
		hovered_unit,
		get_all_combat_units(),
		config
	)
	if not validation.get("valid", false):
		# Invalid target or out of range: MUST NOT consume cost!
		return { "executed": false, "reason": validation.get("reason", "Invalid target") }

	if not cost_manager.spend(card.skill_data.cost):
		return { "executed": false, "reason": "Insufficient Cost" }

	var idx := selected_card_index
	cancel_skill_selection()
	card_manager.consume_and_rotate(idx)
	if config.enable_ex_skill_scene and config.ex_skill_scene_duration > 0.0:
		_start_skill_scene(card.owner_unit, card.skill_data, validation)
		return { "executed": true, "reason": "" }
	if skill_engine.execute_ex_skill(card.owner_unit, card.skill_data, validation):
		return { "executed": true, "reason": "" }
	return { "executed": false, "reason": "Failed to start cast" }

func get_all_combat_units() -> Array:
	var arr: Array = []
	arr.append_array(player_combat_units)
	arr.append_array(enemy_combat_units)
	return arr

func find_lowest_hp_ally(faction: CombatEnums.Faction) -> CombatUnit:
	var list := player_combat_units if faction == CombatEnums.Faction.PLAYER else enemy_combat_units
	var lowest: CombatUnit = null
	var lowest_ratio: float = 2.0
	for u in list:
		if is_instance_valid(u) and u.is_alive():
			var r := u.current_hp / maxf(1.0, u.max_hp)
			if r < lowest_ratio:
				lowest_ratio = r
				lowest = u
	return lowest

func _clear_all_target_highlights() -> void:
	for u in get_all_combat_units():
		if is_instance_valid(u):
			u.set_target_highlight(false)

func _on_unit_defeated(unit: Node, _killer: Node) -> void:
	skill_engine.cancel_casts_for_unit(unit)
	if unit == focus_target:
		set_focus_target(null)
	var sel := get_selected_card()
	if sel != null and sel.owner_unit == unit:
		cancel_skill_selection()
	card_manager.remove_cards_for_unit(unit)
