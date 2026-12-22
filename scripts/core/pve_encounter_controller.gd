class_name PveEncounterController
extends RefCounted
## PvE Stage & Sequential Wave Encounter Controller (T02-12 — Shared Architecture).
## - Responsibilities: Sequential Wave Spawning, Spawn Delay, Wave Transition Delay,
##   Stage Carry Over Rules (HP / Cost / Dead Revival / Buff-Debuff preserving remaining duration),
##   Single-Wave Debug Test Mode, and Victory / Defeat coordination.
## - Never duplicates Combat Calculation or Competitive AI logic — delegates simulation to BattleManager.
## - Guarantees: NO duplicate wave spawns, halts immediately on Player Defeat.

enum WaveState {
	INACTIVE,
	SPAWN_DELAY,
	IN_COMBAT,
	TRANSITION_DELAY,
	COMPLETED,
}

var battle_manager: BattleManager
var enemy_set_manager: EnemySetManager
var registry: GameDataRegistry

var active: bool = false
var stage_config: Dictionary = {}
var single_wave_index: int = -1 ## >= 0 means "Test Selected Wave" debug mode (fresh state, 1 wave only)

var current_wave_index: int = 0
var total_waves: int = 0
var wave_state: WaveState = WaveState.INACTIVE
var state_timer: float = 0.0
var wave_spawned_count: int = 0
var wave_cleared_count: int = 0
var last_spawn_positions: Array[Vector2] = []
var _triggered_wave_indices: Dictionary = {} ## Prevents duplicate wave triggers!

func setup(p_bm: BattleManager, p_esm: EnemySetManager, p_reg: GameDataRegistry) -> void:
	battle_manager = p_bm
	enemy_set_manager = p_esm
	registry = p_reg

func reset() -> void:
	active = false
	stage_config = {}
	single_wave_index = -1
	current_wave_index = 0
	total_waves = 0
	wave_state = WaveState.INACTIVE
	state_timer = 0.0
	wave_spawned_count = 0
	wave_cleared_count = 0
	last_spawn_positions.clear()
	_triggered_wave_indices.clear()

func start_stage(p_stage_config: Dictionary, p_single_wave_index: int = -1) -> Dictionary:
	reset()
	if p_stage_config.is_empty() or enemy_set_manager == null or registry == null:
		return { "ok": false, "error": "Missing Stage Config, EnemySetManager, or Registry." }

	var waves: Array = p_stage_config.get("waves", [])
	if waves.is_empty():
		return { "ok": false, "error": "Stage has no waves configured." }

	# Validate referenced wave(s) before starting
	if p_single_wave_index >= 0:
		if p_single_wave_index >= waves.size():
			return { "ok": false, "error": "Selected wave index out of range." }
		var w_single: Dictionary = waves[p_single_wave_index]
		var es_single := enemy_set_manager.get_set_by_id(str(w_single.get("enemy_set_id", "")))
		var errs_s := enemy_set_manager.validate_set(es_single, registry, true)
		if not errs_s.is_empty():
			return { "ok": false, "error": " | ".join(errs_s) }
	else:
		for i in range(waves.size()):
			var wi: Dictionary = waves[i]
			var esi := enemy_set_manager.get_set_by_id(str(wi.get("enemy_set_id", "")))
			if esi.is_empty():
				return { "ok": false, "error": "Wave %d: Enemy Set '%s' not found." % [i + 1, str(wi.get("enemy_set_id", ""))] }
			var errs_i := enemy_set_manager.validate_set(esi, registry, true)
			if not errs_i.is_empty():
				return { "ok": false, "error": "Wave %d: %s" % [i + 1, " | ".join(errs_i)] }

	active = true
	stage_config = p_stage_config.duplicate(true)
	single_wave_index = p_single_wave_index
	current_wave_index = p_single_wave_index if p_single_wave_index >= 0 else 0
	total_waves = 1 if p_single_wave_index >= 0 else waves.size()

	var stage_name := str(stage_config.get("stage_name", "PvE Stage"))
	CombatEvents.pve_stage_started.emit(stage_name, total_waves, single_wave_index >= 0)

	var first_wave: Dictionary = waves[current_wave_index]
	var init_delay: float = maxf(0.0, float(first_wave.get("spawn_delay", 0.0)))
	if init_delay > 0.01:
		wave_state = WaveState.SPAWN_DELAY
		state_timer = init_delay
	else:
		_spawn_wave(current_wave_index)

	return { "ok": true, "stage_name": stage_name, "total_waves": total_waves }

func get_display_wave_number() -> int:
	if not active:
		return 0
	return 1 if single_wave_index >= 0 else (current_wave_index + 1)

func get_current_wave_name() -> String:
	if not active:
		return ""
	var waves: Array = stage_config.get("waves", [])
	if current_wave_index >= 0 and current_wave_index < waves.size():
		return str((waves[current_wave_index] as Dictionary).get("wave_name", "Wave %d" % (current_wave_index + 1)))
	return ""

func get_remaining_enemy_count() -> int:
	if battle_manager == null:
		return 0
	var count := 0
	for e in battle_manager.enemy_combat_units:
		if is_instance_valid(e) and e.is_alive():
			count += 1
	return count

func _spawn_wave(wave_idx: int) -> void:
	if not active or _triggered_wave_indices.has(wave_idx):
		return
	var waves: Array = stage_config.get("waves", [])
	if wave_idx < 0 or wave_idx >= waves.size():
		return

	_triggered_wave_indices[wave_idx] = true
	var w: Dictionary = waves[wave_idx]
	var set_id: String = str(w.get("enemy_set_id", ""))
	var es: Dictionary = enemy_set_manager.get_set_by_id(set_id)
	var plan: Dictionary = enemy_set_manager.resolve_spawn_plan(es, registry, battle_manager.config, 202612 + wave_idx * 131)
	if not bool(plan.get("ok", false)):
		return

	var spawns: Array = plan.get("spawns", [])
	last_spawn_positions.clear()
	for sp in spawns:
		last_spawn_positions.append(sp["pos"])

	wave_spawned_count = spawns.size()
	battle_manager.spawn_pve_wave_enemies(spawns)
	wave_state = WaveState.IN_COMBAT
	state_timer = 0.0
	CombatEvents.wave_started.emit(get_display_wave_number(), total_waves, get_current_wave_name(), wave_spawned_count)

func _apply_carry_over_rules_between_waves() -> void:
	var co: Dictionary = stage_config.get("carry_over", StageConfigManager.default_carry_over())
	var hp_carry: bool = bool(co.get("hp_carry_over", true))
	var cost_carry: bool = bool(co.get("cost_carry_over", true))
	var dead_revival: bool = bool(co.get("dead_revival", false))
	var buff_carry: bool = bool(co.get("buff_debuff_carry_over", true))

	if not cost_carry:
		battle_manager.cost_manager.current_cost = battle_manager.config.initial_cost
		battle_manager.cost_manager.cost_changed.emit(battle_manager.cost_manager.current_cost, battle_manager.cost_manager.max_cost)

	for p in battle_manager.player_combat_units:
		if not is_instance_valid(p):
			continue
		if not p.is_alive():
			if dead_revival:
				p.revive_unit(1.0)
				battle_manager.card_manager.add_owner_card_if_missing(p)
			continue
		if not hp_carry:
			p.current_hp = p.max_hp
		if not buff_carry:
			p.status_manager.clear_all()
			p.shield_manager.clear_all()
		# Note: when buff_carry == true, active StatusEffects & Shields retain their exact remaining duration without renewing!

	battle_manager.cost_manager.set_active_combat_units(battle_manager._count_alive_combat_units(CombatEnums.Faction.PLAYER))

## Called every simulation tick by BattleManager while BattleState == RUNNING.
## Returns "VICTORY", "DEFEAT", or "" (keep running).
func step(battle_delta: float, alive_players: int, alive_enemies: int) -> String:
	if not active:
		return ""

	# Immediate Defeat check — stops any pending Wave spawn!
	if alive_players <= 0:
		wave_state = WaveState.COMPLETED
		return "DEFEAT"

	match wave_state:
		WaveState.SPAWN_DELAY:
			state_timer -= battle_delta
			if state_timer <= 0.0:
				_spawn_wave(current_wave_index)

		WaveState.IN_COMBAT:
			# Verify all enemies for this wave were actually spawned AND defeated
			if wave_spawned_count > 0 and alive_enemies <= 0:
				wave_cleared_count += 1
				var waves: Array = stage_config.get("waves", [])
				var is_last_wave: bool = (single_wave_index >= 0) or (current_wave_index >= waves.size() - 1)
				if is_last_wave:
					wave_state = WaveState.COMPLETED
					return "VICTORY"

				# Transition to Next Wave!
				var cur_w: Dictionary = waves[current_wave_index]
				var co: Dictionary = stage_config.get("carry_over", StageConfigManager.default_carry_over())
				var trans_delay: float = maxf(0.0, float(cur_w.get("transition_delay", co.get("wave_transition_delay", 1.5))))
				var next_idx: int = current_wave_index + 1
				var next_w: Dictionary = waves[next_idx]
				var next_name: String = str(next_w.get("wave_name", "Wave %d" % (next_idx + 1)))

				current_wave_index = next_idx
				wave_spawned_count = 0
				wave_state = WaveState.TRANSITION_DELAY
				state_timer = trans_delay
				CombatEvents.wave_transition_started.emit(get_display_wave_number(), total_waves, next_name, trans_delay)
				if trans_delay <= 0.01:
					_advance_after_transition()

		WaveState.TRANSITION_DELAY:
			state_timer -= battle_delta
			if state_timer <= 0.0:
				_advance_after_transition()

	return ""

func _advance_after_transition() -> void:
	_apply_carry_over_rules_between_waves()
	var waves: Array = stage_config.get("waves", [])
	if current_wave_index >= waves.size():
		wave_state = WaveState.COMPLETED
		return
	var next_w: Dictionary = waves[current_wave_index]
	var s_delay: float = maxf(0.0, float(next_w.get("spawn_delay", 0.0)))
	if s_delay > 0.01:
		wave_state = WaveState.SPAWN_DELAY
		state_timer = s_delay
	else:
		_spawn_wave(current_wave_index)
