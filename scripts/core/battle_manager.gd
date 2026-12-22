class_name BattleManager
extends Node
## Central Combat Simulation Orchestrator (2D Tactical Semi-Auto RPG).
## Preserves BattleTimer, CostManager, SkillCardManager, DamageCalculator, SkillEngine,
## M03B Casting Pipeline, M03C Attack Timing, and M03D Short EX Skill Scene.
## Uses PartySetupManager (Ordered Party Slots 1->4) and Universal Combat AI.

signal units_spawned(player_combat: Array, enemy_combat: Array, player_supports: Array)
signal skill_selection_changed(selected_index: int, card: SkillCardManager.CardEntry)

var config: BattleConfig
var damage_matrix: DamageMatrixData
var party_setup: PartySetupManager
var battle_timer: BattleTimer
var cost_manager: CostManager
var card_manager: SkillCardManager
var enemy_cost_manager: CostManager
var enemy_card_manager: SkillCardManager
var competitive_ai: CompetitiveAIController
var pve_controller: PveEncounterController
var stats_tracker: CombatStatsTracker
var damage_calculator: DamageCalculator
var skill_engine: SkillEngine

var battle_state: CombatEnums.BattleState = CombatEnums.BattleState.PRE_BATTLE
var current_stage: StageData
var units_container: Node2D

var player_combat_units: Array[CombatUnit] = []
var enemy_combat_units: Array[CombatUnit] = []
var player_support_units: Array[SupportUnit] = []
var enemy_support_units: Array[SupportUnit] = []
var active_supply_drops: Array[SupplyDropObject] = []

var focus_target: CombatUnit = null
var selected_card_index: int = -1
var _active_skill_scene: Dictionary = {}
# T03-07 Boss Defeat Slow Motion (Combat Simulation ONLY; Engine.time_scale, UI & BGM stay at 1.0x!)
var _boss_slowmo_active: bool = false
var _boss_slowmo_elapsed: float = 0.0
var _boss_slowmo_duration: float = 1.2
var _boss_slowmo_target_scale: float = 0.25
var _boss_slowmo_current_scale: float = 1.0
var _slowmo_triggered_boss_ids: Dictionary = {}
## Optional PvE Enemy Set spawn override (T02-11; replaced/extended by PveEncounterController in T02-12)
var _active_enemy_set_plan: Array[Dictionary] = []
var _active_enemy_set_name: String = ""
var _default_arena_min_x: float = -540.0
var _default_arena_max_x: float = 540.0

func setup(p_config: BattleConfig, p_matrix: DamageMatrixData, p_party_setup: PartySetupManager, p_units_container: Node2D) -> void:
	config = p_config
	_default_arena_min_x = config.arena_min_x
	_default_arena_max_x = config.arena_max_x
	damage_matrix = p_matrix
	party_setup = p_party_setup
	units_container = p_units_container

	battle_timer = BattleTimer.new()
	cost_manager = CostManager.new()
	card_manager = SkillCardManager.new()
	enemy_cost_manager = CostManager.new()
	enemy_card_manager = SkillCardManager.new()
	damage_calculator = DamageCalculator.new(damage_matrix)
	skill_engine = SkillEngine.new(self, damage_calculator, config)
	competitive_ai = CompetitiveAIController.new(self, enemy_cost_manager, enemy_card_manager, skill_engine, config)
	pve_controller = PveEncounterController.new()
	stats_tracker = CombatStatsTracker.new()
	stats_tracker.attach(battle_timer)

	if not CombatEvents.unit_defeated.is_connected(_on_unit_defeated):
		CombatEvents.unit_defeated.connect(_on_unit_defeated)

func start_enemy_set_battle(set_dict: Dictionary, set_manager: EnemySetManager, registry: GameDataRegistry, stage: StageData = null) -> Dictionary:
	if set_manager == null or registry == null:
		return { "ok": false, "error": "Missing EnemySetManager or Registry." }
	var plan := set_manager.resolve_spawn_plan(set_dict, registry, config)
	if not bool(plan.get("ok", false)):
		return { "ok": false, "errors": plan.get("errors", []) }
	_active_enemy_set_plan.clear()
	for sp in plan["spawns"]:
		_active_enemy_set_plan.append(sp)
	_active_enemy_set_name = str(set_dict.get("display_name", "Enemy Set"))
	var started := start_battle(stage)
	return { "ok": started, "spawned": enemy_combat_units.size() }

func start_pve_stage_battle(
	stage_dict: Dictionary,
	set_manager: EnemySetManager,
	registry: GameDataRegistry,
	single_wave_index: int = -1
) -> Dictionary:
	if party_setup.get_player_combat_count() <= 0:
		return { "ok": false, "error": "Select at least 1 Player Combat Unit first." }
	clear_enemy_set_override()
	pve_controller.setup(self, set_manager, registry)
	# Pre-validate before resetting active battle
	var check_stage := StageConfigManager.new()
	var errs := check_stage.validate_stage(stage_dict, set_manager, registry, true)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }

	current_stage = null
	stop_boss_slowmo()
	_slowmo_triggered_boss_ids.clear()
	_cancel_skill_scene()
	_clear_units()
	skill_engine.reset()
	focus_target = null
	selected_card_index = -1

	# Spawn Player Combat & Support Units (positioned cleanly inside the starting Battle Block!)
	var layout: Dictionary = StageConfigManager.compute_battlefield_layout(stage_dict)
	var blocks: Array = layout.get("blocks", [])
	var start_w_idx: int = single_wave_index if single_wave_index >= 0 else 0
	var start_blk: Dictionary = blocks[start_w_idx] if (start_w_idx >= 0 and start_w_idx < blocks.size()) else {}
	config.arena_min_x = float(layout.get("world_min_x", _default_arena_min_x))
	config.arena_max_x = float(layout.get("world_max_x", _default_arena_max_x))

	var p_total: int = party_setup.combat_slots.size()
	var custom_px: float = float(start_blk.get("player_entry_x", float(stage_dict.get("player_spawn_x", -335.0))))
	if bool(layout.get("use_continuous", false)) and not start_blk.is_empty():
		# Start slightly left of Block's encounter trigger so Party visibly marches into Block 1!
		custom_px = float(start_blk["start_x"]) + 115.0
	for idx in range(p_total):
		var udata: UnitData = party_setup.combat_slots[idx]
		var spawn_pos: Vector2 = party_setup.get_spawn_position_2d(CombatEnums.Faction.PLAYER, idx, p_total, udata.combat_position)
		spawn_pos.x = clampf(custom_px - float(idx) * 56.0, config.arena_min_x + 24.0, config.arena_max_x - 24.0)
		var delay: float = 0.0 if bool(layout.get("use_continuous", false)) else float(idx) * config.slot_advance_stagger_sec
		var unit := _spawn_combat_unit(udata, CombatEnums.Faction.PLAYER, idx, spawn_pos, delay)
		player_combat_units.append(unit)

	for sdata in party_setup.support_slots:
		var sup := SupportUnit.new()
		sup.name = "Support_%s" % sdata.unit_id
		sup.initialize(sdata, CombatEnums.Faction.PLAYER, self)
		add_child(sup)
		player_support_units.append(sup)

	cost_manager.configure(config, _count_alive_combat_units(CombatEnums.Faction.PLAYER))
	var all_player_card_owners: Array = []
	all_player_card_owners.append_array(player_combat_units)
	all_player_card_owners.append_array(player_support_units)
	var ordered_ids: Array[String] = party_setup.skill_order_ids.duplicate()
	card_manager.initialize(all_player_card_owners, config.card_hand_size, ordered_ids.is_empty(), ordered_ids)

	var duration: float = maxf(30.0, float(stage_dict.get("battle_duration", config.default_battle_duration)))
	battle_timer.reset(duration)
	battle_timer.start()
	stats_tracker.reset(true)
	_set_battle_state(CombatEnums.BattleState.RUNNING)

	var res := pve_controller.start_stage(stage_dict, single_wave_index)
	if not bool(res.get("ok", false)):
		stop_to_pre_battle()
		return res
	units_spawned.emit(player_combat_units, enemy_combat_units, player_support_units)
	CombatEvents.battle_started.emit(null)
	return res

## Called by PveEncounterController to spawn the enemies of a Wave without resetting Player Battle State!
func spawn_pve_wave_enemies(spawns: Array) -> void:
	for u in enemy_combat_units:
		if is_instance_valid(u):
			u.queue_free()
	enemy_combat_units.clear()
	set_focus_target(null)
	for p in player_combat_units:
		if is_instance_valid(p) and p.is_alive():
			p.clear_pending_targets()
	for idx in range(spawns.size()):
		var sp: Dictionary = spawns[idx]
		var edata: UnitData = (sp["unit_data"] as UnitData).clone_unit_data()
		var spawn_pos: Vector2 = sp["pos"]
		var delay: float = float(idx % 6) * 0.03
		var unit := _spawn_combat_unit(edata, CombatEnums.Faction.ENEMY, idx, spawn_pos, delay)
		if pve_controller != null and pve_controller.active:
			var ovr: Dictionary = pve_controller.stage_config.get("enemy_behavior_override", {})
			if not ovr.is_empty():
				unit.apply_behavior_override(ovr)
		enemy_combat_units.append(unit)
	units_spawned.emit(player_combat_units, enemy_combat_units, player_support_units)

## Appends Delayed / Sequential Spawn Group enemies inside the active Battle Block without clearing alive units (T03-03).
func append_pve_wave_enemies(spawns: Array) -> void:
	var base_idx: int = enemy_combat_units.size()
	for idx in range(spawns.size()):
		var sp: Dictionary = spawns[idx]
		var edata: UnitData = (sp["unit_data"] as UnitData).clone_unit_data()
		var spawn_pos: Vector2 = sp["pos"]
		var delay: float = float(idx % 6) * 0.03
		var unit := _spawn_combat_unit(edata, CombatEnums.Faction.ENEMY, base_idx + idx, spawn_pos, delay)
		if pve_controller != null and pve_controller.active:
			var ovr: Dictionary = pve_controller.stage_config.get("enemy_behavior_override", {})
			if not ovr.is_empty():
				unit.apply_behavior_override(ovr)
		enemy_combat_units.append(unit)
	units_spawned.emit(player_combat_units, enemy_combat_units, player_support_units)

func clear_enemy_set_override() -> void:
	_active_enemy_set_plan.clear()
	_active_enemy_set_name = ""
	if pve_controller != null:
		pve_controller.reset()
	if config != null:
		config.arena_min_x = _default_arena_min_x
		config.arena_max_x = _default_arena_max_x

func start_battle(stage: StageData) -> bool:
	if party_setup.get_player_combat_count() <= 0:
		return false

	current_stage = stage
	stop_boss_slowmo()
	_slowmo_triggered_boss_ids.clear()
	_cancel_skill_scene()
	_clear_units()
	skill_engine.reset()
	focus_target = null
	selected_card_index = -1

	# Spawn Player Combat Units in Ordered Party Slot sequence (Slot 1 -> Slot 4)
	var p_total: int = party_setup.combat_slots.size()
	for idx in range(p_total):
		var udata: UnitData = party_setup.combat_slots[idx]
		var spawn_pos: Vector2 = party_setup.get_spawn_position_2d(CombatEnums.Faction.PLAYER, idx, p_total, udata.combat_position)
		var delay: float = float(idx) * config.slot_advance_stagger_sec
		var unit := _spawn_combat_unit(udata, CombatEnums.Faction.PLAYER, idx, spawn_pos, delay)
		player_combat_units.append(unit)

	# Spawn Player Support Units (off-field)
	for sdata in party_setup.support_slots:
		var sup := SupportUnit.new()
		sup.name = "Support_%s" % sdata.unit_id
		sup.initialize(sdata, CombatEnums.Faction.PLAYER, self)
		add_child(sup)
		player_support_units.append(sup)

	# Spawn Enemy Combat & Off-Field Support Units
	_spawn_enemy_wave()

	# Initialize Player Shared Cost & Skill Cards (alive on-field Combat Units only; Support excluded)
	cost_manager.configure(config, _count_alive_combat_units(CombatEnums.Faction.PLAYER))
	var all_player_card_owners: Array = []
	all_player_card_owners.append_array(player_combat_units)
	all_player_card_owners.append_array(player_support_units)
	var ordered_ids: Array[String] = party_setup.skill_order_ids.duplicate()
	card_manager.initialize(all_player_card_owners, config.card_hand_size, ordered_ids.is_empty(), ordered_ids)

	# Initialize Enemy Competitive Shared Cost & Skill Cards (exact same rules as Player!)
	enemy_cost_manager.configure(config, _count_alive_combat_units(CombatEnums.Faction.ENEMY))
	var all_enemy_card_owners: Array = []
	all_enemy_card_owners.append_array(enemy_combat_units)
	all_enemy_card_owners.append_array(enemy_support_units)
	enemy_card_manager.initialize(all_enemy_card_owners, config.card_hand_size, true)
	competitive_ai.reset()

	var duration: float = stage.battle_duration if stage != null else config.default_battle_duration
	battle_timer.reset(duration)
	battle_timer.start()
	stats_tracker.reset(true)

	_set_battle_state(CombatEnums.BattleState.RUNNING)
	units_spawned.emit(player_combat_units, enemy_combat_units, player_support_units)
	CombatEvents.battle_started.emit(stage)
	return true

func stop_to_pre_battle() -> void:
	battle_timer.stop()
	stop_boss_slowmo()
	cancel_skill_selection()
	_cancel_skill_scene()
	_clear_units()
	focus_target = null
	_set_battle_state(CombatEnums.BattleState.PRE_BATTLE)

## Respawns a fresh wave of the current stage's enemies while preserving party state, Cost, Cards, and Timer.
func respawn_enemies() -> void:
	if current_stage == null or battle_state == CombatEnums.BattleState.PRE_BATTLE:
		return
	stop_boss_slowmo()
	_slowmo_triggered_boss_ids.clear()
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
	for s in enemy_support_units:
		if is_instance_valid(s):
			s.queue_free()
	enemy_combat_units.clear()
	enemy_support_units.clear()

	_spawn_enemy_wave()
	enemy_cost_manager.configure(config, _count_alive_combat_units(CombatEnums.Faction.ENEMY))
	var all_enemy_card_owners: Array = []
	all_enemy_card_owners.append_array(enemy_combat_units)
	all_enemy_card_owners.append_array(enemy_support_units)
	enemy_card_manager.initialize(all_enemy_card_owners, config.card_hand_size, true)
	competitive_ai.reset()

	if battle_state == CombatEnums.BattleState.VICTORY and not battle_timer.is_expired():
		battle_timer.start()
		_set_battle_state(CombatEnums.BattleState.RUNNING)

	units_spawned.emit(player_combat_units, enemy_combat_units, player_support_units)

func _spawn_enemy_wave() -> void:
	if not _active_enemy_set_plan.is_empty():
		for idx in range(_active_enemy_set_plan.size()):
			var sp: Dictionary = _active_enemy_set_plan[idx]
			var edata: UnitData = (sp["unit_data"] as UnitData).clone_unit_data()
			var spawn_pos: Vector2 = sp["pos"]
			var delay: float = float(idx % 6) * 0.03
			var unit := _spawn_combat_unit(edata, CombatEnums.Faction.ENEMY, idx, spawn_pos, delay)
			enemy_combat_units.append(unit)
		return

	var e_total: int = party_setup.enemy_entries.size()
	for idx in range(e_total):
		var entry: PartySetupManager.EnemySpawnEntry = party_setup.enemy_entries[idx]
		var edata: UnitData = entry.unit_data
		var spawn_pos: Vector2 = party_setup.get_spawn_position_2d(
			CombatEnums.Faction.ENEMY,
			idx,
			e_total,
			edata.combat_position,
			entry.spawn_lane
		)
		var delay: float = float(idx) * (config.slot_advance_stagger_sec * 0.6)
		var unit := _spawn_combat_unit(edata, CombatEnums.Faction.ENEMY, idx, spawn_pos, delay)
		enemy_combat_units.append(unit)

	for sdata in party_setup.enemy_support_slots:
		var esup := SupportUnit.new()
		esup.name = "EnemySupport_%s" % sdata.unit_id
		esup.initialize(sdata, CombatEnums.Faction.ENEMY, self)
		add_child(esup)
		enemy_support_units.append(esup)

func is_competitive_enemy_active() -> bool:
	if party_setup == null or not _active_enemy_set_plan.is_empty() or (pve_controller != null and pve_controller.active):
		return false
	return party_setup.pvp_mode or party_setup.enemy_ai_profile == "COMPETITIVE"

func _spawn_combat_unit(udata: UnitData, faction: CombatEnums.Faction, slot_idx: int, spawn_pos: Vector2, entry_delay: float) -> CombatUnit:
	var unit := CombatUnit.new()
	unit.name = "%s_%s_%d" % ["P" if faction == CombatEnums.Faction.PLAYER else "E", udata.unit_id, slot_idx]
	units_container.add_child(unit)
	unit.global_position = spawn_pos
	unit.initialize(udata, faction, slot_idx, self, entry_delay)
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
	clear_supply_drops()
	player_combat_units.clear()
	enemy_combat_units.clear()
	player_support_units.clear()
	enemy_support_units.clear()

func _exit_tree() -> void:
	stop_boss_slowmo()

func is_boss_slowmo_active() -> bool:
	return _boss_slowmo_active

func get_boss_slowmo_scale() -> float:
	return _boss_slowmo_current_scale

func is_boss_slowmo_allowed_for_current_stage() -> bool:
	if config == null or not config.boss_slowmo_enabled:
		return false
	if pve_controller != null and pve_controller.active:
		var scfg: Dictionary = pve_controller.stage_config
		var stype: int = int(scfg.get("stage_type", 0))
		if stype == int(CombatEnums.StageType.MONEY_FARM):
			return false
		if scfg.has("boss_slowmo_enabled"):
			return bool(scfg["boss_slowmo_enabled"])
		# Enabled in Adventure, Disabled by default in EXP Farm!
		return stype == int(CombatEnums.StageType.ADVENTURE)
	return true

func _try_trigger_boss_slowmo(boss_unit: CombatUnit) -> void:
	if boss_unit == null or boss_unit.faction != CombatEnums.Faction.ENEMY or boss_unit.unit_data == null:
		return
	var is_boss: bool = (
		boss_unit.unit_data.enemy_tier == CombatEnums.EnemyTier.BOSS
		or boss_unit.unit_data.unit_class == CombatEnums.UnitClass.BOSS
	)
	if not is_boss or not is_boss_slowmo_allowed_for_current_stage():
		return
	var inst_id: int = boss_unit.get_instance_id()
	if _slowmo_triggered_boss_ids.has(inst_id):
		return
	_slowmo_triggered_boss_ids[inst_id] = true
	_boss_slowmo_active = true
	_boss_slowmo_elapsed = 0.0
	_boss_slowmo_duration = maxf(0.2, config.boss_slowmo_duration)
	_boss_slowmo_target_scale = clampf(config.boss_slowmo_time_scale, 0.05, 0.95)
	_boss_slowmo_current_scale = _boss_slowmo_target_scale
	# Cancel any pending boss skills on remaining units if no enemies remain
	if _count_alive_combat_units(CombatEnums.Faction.ENEMY) <= 0:
		skill_engine.clear_pending_enemy_impacts()
	CombatEvents.boss_defeat_slowmo_started.emit(boss_unit, _boss_slowmo_duration, _boss_slowmo_target_scale)

func stop_boss_slowmo() -> void:
	var was_active: bool = _boss_slowmo_active
	_boss_slowmo_active = false
	_boss_slowmo_elapsed = 0.0
	_boss_slowmo_current_scale = 1.0
	if was_active:
		CombatEvents.boss_defeat_slowmo_ended.emit()

func _step_boss_slowmo(real_delta: float) -> void:
	if not _boss_slowmo_active:
		_boss_slowmo_current_scale = 1.0
		return
	_boss_slowmo_elapsed += maxf(0.0, real_delta)
	var ratio: float = clampf(_boss_slowmo_elapsed / maxf(0.05, _boss_slowmo_duration), 0.0, 1.0)
	var ramp_start: float = clampf(1.0 - config.boss_slowmo_ramp_out_ratio, 0.1, 0.98)
	if ratio < ramp_start:
		_boss_slowmo_current_scale = _boss_slowmo_target_scale
	else:
		var t: float = clampf((ratio - ramp_start) / maxf(0.01, 1.0 - ramp_start), 0.0, 1.0)
		_boss_slowmo_current_scale = lerpf(_boss_slowmo_target_scale, 1.0, t * t * (3.0 - 2.0 * t))
	if _boss_slowmo_elapsed >= _boss_slowmo_duration:
		stop_boss_slowmo()

func spawn_supply_drop(caster: Node, world_pos: Vector2, skill: SkillData) -> SupplyDropObject:
	if units_container == null or caster == null or skill == null:
		return null
	var drop := SupplyDropObject.new()
	drop.name = "SupplyDrop_%d" % active_supply_drops.size()
	units_container.add_child(drop)
	var clamped_pos := Vector2(
		clampf(world_pos.x, config.arena_min_x + 28.0, config.arena_max_x - 28.0),
		clampf(world_pos.y, config.arena_min_y + 18.0, config.arena_max_y - 18.0)
	)
	drop.initialize(
		caster.faction,
		caster,
		clamped_pos,
		skill.supply_heal_amount,
		skill.supply_duration,
		skill.supply_pickup_radius,
		skill.supply_require_missing_hp
	)
	active_supply_drops.append(drop)
	CombatEvents.supply_drop_spawned.emit(drop, caster, clamped_pos)
	return drop

func clear_supply_drops() -> void:
	for sd in active_supply_drops:
		if is_instance_valid(sd):
			sd.queue_free()
	active_supply_drops.clear()

func get_assigned_supply_drop(unit: Node2D) -> Node2D:
	for sd in active_supply_drops:
		if is_instance_valid(sd) and sd.is_active() and sd.assigned_unit == unit:
			return sd
	return null

func _step_supply_drops(battle_delta: float) -> void:
	for i in range(active_supply_drops.size() - 1, -1, -1):
		var sd: SupplyDropObject = active_supply_drops[i]
		if not is_instance_valid(sd) or not sd.is_active():
			active_supply_drops.remove_at(i)
			continue
		var allies: Array = player_combat_units if sd.faction == CombatEnums.Faction.PLAYER else enemy_combat_units
		sd.step_supply(battle_delta, allies)
		if not is_instance_valid(sd) or not sd.is_active():
			active_supply_drops.remove_at(i)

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

	var traveling: bool = (pve_controller != null and pve_controller.is_traveling())
	var is_time_attack: bool = (
		pve_controller != null
		and pve_controller.active
		and int(pve_controller.stage_config.get("clear_condition", 0)) == int(CombatEnums.ClearCondition.TIME_UP)
	)
	# T03-04: Time Attack timer starts ONLY when Combat begins (never ticks down during Travel!)
	var b_delta: float = 0.0
	if is_time_attack and traveling:
		if not battle_timer.paused:
			b_delta = delta * battle_timer.speed_multiplier * battle_timer.aiming_scale
	else:
		b_delta = battle_timer.step(delta)
	if b_delta <= 0.0:
		return

	# T03-07: Boss Defeat Slow Motion scales ONLY combat simulation delta using Real Time (UI & BGM stay at 1.0x!)
	if _boss_slowmo_active:
		_step_boss_slowmo(delta)
		b_delta *= _boss_slowmo_current_scale

	cost_manager.step(b_delta)
	if is_competitive_enemy_active():
		enemy_cost_manager.step(b_delta)
		competitive_ai.step(b_delta)
	skill_engine.step(b_delta)
	_step_supply_drops(b_delta)

	var all_combat := get_all_combat_units()
	if not traveling:
		for u in player_combat_units:
			if is_instance_valid(u) and u.is_alive():
				u.step_simulation(b_delta, all_combat, focus_target, config)
	for u in enemy_combat_units:
		if is_instance_valid(u) and u.is_alive():
			u.step_simulation(b_delta, all_combat, null, config)
	for s in player_support_units:
		if is_instance_valid(s):
			s.step_simulation(b_delta, skill_engine)
	for s in enemy_support_units:
		if is_instance_valid(s):
			s.step_simulation(b_delta, skill_engine)

	_check_victory_or_defeat(b_delta)

func _check_victory_or_defeat(b_delta: float = 0.0) -> void:
	var alive_enemies := 0
	for e in enemy_combat_units:
		if is_instance_valid(e) and e.is_alive():
			alive_enemies += 1

	var alive_players := 0
	for p in player_combat_units:
		if is_instance_valid(p) and p.is_alive():
			alive_players += 1

	# T03-07: Hold Wave Transition / Stage Victory until Boss Defeat Slow Motion completes! (Immediate Defeat still allowed)
	if _boss_slowmo_active and alive_players > 0:
		return

	if pve_controller != null and pve_controller.active:
		var pve_outcome: String = pve_controller.step(b_delta, alive_players, alive_enemies)
		if pve_outcome == "VICTORY":
			var sname := str(pve_controller.stage_config.get("stage_name", "Stage"))
			_end_battle(true, "%s Cleared! (%d/%d Waves)" % [sname, pve_controller.wave_cleared_count, pve_controller.total_waves])
			return
		elif pve_outcome == "DEFEAT":
			_end_battle(false, "All party Combat Units defeated on Wave %d." % pve_controller.get_display_wave_number())
			return
		if battle_timer.is_expired():
			var clear_cond: int = int(pve_controller.stage_config.get("clear_condition", 0))
			if clear_cond == int(CombatEnums.ClearCondition.TIME_UP):
				var sname_t := str(pve_controller.stage_config.get("stage_name", "Time Attack"))
				_end_battle(true, "%s — TIME UP! (%.0fs Challenge Completed)" % [sname_t, battle_timer.duration])
			else:
				_end_battle(false, "Battle Timer expired on Wave %d." % pve_controller.get_display_wave_number())
			return
		return

	if alive_enemies == 0:
		_end_battle(true, "All enemies defeated!")
		return
	if alive_players == 0:
		_end_battle(false, "All party Combat Units defeated.")
		return
	if battle_timer.is_expired():
		_end_battle(false, "Battle Timer expired.")
		return

func _end_battle(victory: bool, reason: String) -> void:
	battle_timer.stop()
	stop_boss_slowmo()
	clear_supply_drops()
	if stats_tracker != null:
		stats_tracker.stop_recording()
	skill_engine.reset()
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

func preview_selected_skill(cursor_world_pos: Vector2, hovered_unit: Node) -> Dictionary:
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

func confirm_selected_skill(cursor_world_pos: Vector2, hovered_unit: Node) -> Dictionary:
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

func _count_alive_combat_units(target_faction: CombatEnums.Faction) -> int:
	var list := player_combat_units if target_faction == CombatEnums.Faction.PLAYER else enemy_combat_units
	var count := 0
	for u in list:
		if is_instance_valid(u) and u.is_alive():
			count += 1
	return count

func _on_unit_defeated(unit: Node, _killer: Node) -> void:
	skill_engine.cancel_casts_for_unit(unit)
	if unit == focus_target:
		set_focus_target(null)
	var sel := get_selected_card()
	if sel != null and sel.owner_unit == unit:
		cancel_skill_selection()
	card_manager.remove_cards_for_unit(unit)
	enemy_card_manager.remove_cards_for_unit(unit)
	# Immediately update Shared Cost regeneration on whichever side lost an on-field Combat Unit (off-field Support excluded)
	if unit is CombatUnit:
		var cu := unit as CombatUnit
		if cu.faction == CombatEnums.Faction.PLAYER:
			cost_manager.set_active_combat_units(_count_alive_combat_units(CombatEnums.Faction.PLAYER))
		else:
			enemy_cost_manager.set_active_combat_units(_count_alive_combat_units(CombatEnums.Faction.ENEMY))
			_try_trigger_boss_slowmo(cu)
