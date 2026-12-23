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
	TRAVEL,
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
var layout_data: Dictionary = {}
var use_continuous_blocks: bool = false
var party_travel_speed: float = 2.3
var _travel_lane_y: Dictionary = {} ## CombatUnit -> preserved Y lane during Travel Formation

var current_wave_index: int = 0
var total_waves: int = 0
var wave_state: WaveState = WaveState.INACTIVE
var state_timer: float = 0.0
var wave_spawned_count: int = 0
var wave_cleared_count: int = 0
var last_spawn_positions: Array[Vector2] = []
var _triggered_wave_indices: Dictionary = {} ## Prevents duplicate wave triggers!

# T03-03 Spawn Groups within a single Extended Battle Block (SPAWN_ALL / SEQUENTIAL_GROUPS / DELAYED_GROUPS)
var _active_spawn_mode: String = "SPAWN_ALL"
var _active_spawn_groups: Array[Dictionary] = []
var _spawned_group_indices: Dictionary = {}
var _wave_combat_elapsed: float = 0.0
var _seq_group_wait_timer: float = -1.0
var _pending_group_enemy_estimate: int = 0

func setup(p_bm: BattleManager, p_esm: EnemySetManager, p_reg: GameDataRegistry) -> void:
	battle_manager = p_bm
	enemy_set_manager = p_esm
	registry = p_reg

func reset() -> void:
	active = false
	stage_config = {}
	single_wave_index = -1
	layout_data = {}
	use_continuous_blocks = false
	_travel_lane_y.clear()
	current_wave_index = 0
	total_waves = 0
	wave_state = WaveState.INACTIVE
	state_timer = 0.0
	wave_spawned_count = 0
	wave_cleared_count = 0
	last_spawn_positions.clear()
	_triggered_wave_indices.clear()
	_active_spawn_mode = "SPAWN_ALL"
	_active_spawn_groups.clear()
	_spawned_group_indices.clear()
	_wave_combat_elapsed = 0.0
	_seq_group_wait_timer = -1.0
	_pending_group_enemy_estimate = 0

func is_traveling() -> bool:
	return active and wave_state == WaveState.TRAVEL

func get_active_block() -> Dictionary:
	var blocks: Array = layout_data.get("blocks", [])
	if current_wave_index >= 0 and current_wave_index < blocks.size():
		return blocks[current_wave_index]
	return {}

func start_stage(p_stage_config: Dictionary, p_single_wave_index: int = -1) -> Dictionary:
	reset()
	if p_stage_config.is_empty() or enemy_set_manager == null or registry == null:
		return { "ok": false, "error": "Missing Stage Config, EnemySetManager, or Registry." }

	var waves: Array = p_stage_config.get("waves", [])
	if waves.is_empty():
		return { "ok": false, "error": "Stage has no waves configured." }

	# Validate referenced wave(s) before starting (supports both single enemy_set_id and T03-03 spawn_groups!)
	var check_indices: Array[int] = []
	if p_single_wave_index >= 0:
		if p_single_wave_index >= waves.size():
			return { "ok": false, "error": "Selected wave index out of range." }
		check_indices.append(p_single_wave_index)
	else:
		for i in range(waves.size()):
			check_indices.append(i)
	for wi_idx in check_indices:
		var wi: Dictionary = waves[wi_idx]
		var s_groups: Array = wi.get("spawn_groups", []) if (wi.get("spawn_groups", null) is Array) else []
		if not s_groups.is_empty():
			for gi in range(s_groups.size()):
				var g_sid := str((s_groups[gi] as Dictionary).get("enemy_set_id", ""))
				var g_es := enemy_set_manager.get_set_by_id(g_sid)
				if g_es.is_empty():
					return { "ok": false, "error": "Wave %d Group %d: Enemy Set '%s' not found." % [wi_idx + 1, gi + 1, g_sid] }
				var g_errs := enemy_set_manager.validate_set(g_es, registry, true)
				if not g_errs.is_empty():
					return { "ok": false, "error": "Wave %d Group %d: %s" % [wi_idx + 1, gi + 1, " | ".join(g_errs)] }
		else:
			var esi := enemy_set_manager.get_set_by_id(str(wi.get("enemy_set_id", "")))
			if esi.is_empty():
				return { "ok": false, "error": "Wave %d: Enemy Set '%s' not found." % [wi_idx + 1, str(wi.get("enemy_set_id", ""))] }
			var errs_i := enemy_set_manager.validate_set(esi, registry, true)
			if not errs_i.is_empty():
				return { "ok": false, "error": "Wave %d: %s" % [wi_idx + 1, " | ".join(errs_i)] }

	active = true
	stage_config = p_stage_config.duplicate(true)
	single_wave_index = p_single_wave_index
	current_wave_index = p_single_wave_index if p_single_wave_index >= 0 else 0
	total_waves = 1 if p_single_wave_index >= 0 else waves.size()
	layout_data = StageConfigManager.compute_battlefield_layout(stage_config)
	use_continuous_blocks = bool(layout_data.get("use_continuous", false))
	party_travel_speed = maxf(0.8, float(stage_config.get("party_travel_speed", 2.3)))
	_capture_travel_lanes()

	var stage_name := str(stage_config.get("stage_name", "PvE Stage"))
	CombatEvents.pve_stage_started.emit(stage_name, total_waves, single_wave_index >= 0)

	if use_continuous_blocks:
		_begin_travel_to_block(current_wave_index)
	else:
		var first_wave: Dictionary = waves[current_wave_index]
		var init_delay: float = maxf(0.0, float(first_wave.get("spawn_delay", 0.0)))
		if init_delay > 0.01:
			wave_state = WaveState.SPAWN_DELAY
			state_timer = init_delay
		else:
			_spawn_wave(current_wave_index)

	return { "ok": true, "stage_name": stage_name, "total_waves": total_waves, "layout": layout_data }

func _capture_travel_lanes() -> void:
	_travel_lane_y.clear()
	if battle_manager == null:
		return
	for p in battle_manager.player_combat_units:
		if is_instance_valid(p):
			_travel_lane_y[p] = p.global_position.y

func _begin_travel_to_block(wave_idx: int) -> void:
	wave_state = WaveState.TRAVEL
	state_timer = 0.0
	if battle_manager != null and battle_manager.config != null:
		battle_manager.config.arena_min_x = float(layout_data.get("world_min_x", -540.0))
		battle_manager.config.arena_max_x = float(layout_data.get("world_max_x", 540.0))
	for p in battle_manager.player_combat_units:
		if is_instance_valid(p) and p.is_alive():
			p.clear_pending_targets()
			if p.ai != null:
				p.ai.state = CombatEnums.AIState.TRAVEL
			p.anim_state = CombatEnums.UnitAnimState.RUN
	var waves: Array = stage_config.get("waves", [])
	var wname := str((waves[wave_idx] as Dictionary).get("wave_name", "Block %d" % (wave_idx + 1))) if wave_idx < waves.size() else "Next Block"
	CombatEvents.wave_transition_started.emit(get_display_wave_number(), total_waves, "Advancing -> " + wname, 1.8)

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
	return count + _pending_group_enemy_estimate

func has_pending_spawn_groups() -> bool:
	return not _active_spawn_groups.is_empty() and _spawned_group_indices.size() < _active_spawn_groups.size()

func get_spawned_group_count() -> int:
	return _spawned_group_indices.size()

func get_total_group_count() -> int:
	return _active_spawn_groups.size()

func _spawn_wave(wave_idx: int) -> void:
	if not active or _triggered_wave_indices.has(wave_idx):
		return
	var waves: Array = stage_config.get("waves", [])
	if wave_idx < 0 or wave_idx >= waves.size():
		return

	_triggered_wave_indices[wave_idx] = true
	var w: Dictionary = waves[wave_idx]
	var b_min_x: float = -INF
	var b_max_x: float = INF
	var blk: Dictionary = get_active_block()
	if not blk.is_empty():
		b_min_x = float(blk["start_x"])
		b_max_x = float(blk["end_x"])
		# Expand combat bounds to cover the entire active Battle Block (Extended / Wide space for Retreat & Movement!)
		if battle_manager != null and battle_manager.config != null:
			battle_manager.config.arena_min_x = b_min_x
			battle_manager.config.arena_max_x = b_max_x

	# T03-03 Spawn Groups support inside a single Battle Block
	_active_spawn_mode = str(w.get("spawn_mode", "SPAWN_ALL")).to_upper()
	_active_spawn_groups.clear()
	_spawned_group_indices.clear()
	_wave_combat_elapsed = 0.0
	_seq_group_wait_timer = -1.0
	_pending_group_enemy_estimate = 0
	last_spawn_positions.clear()
	wave_spawned_count = 0

	var raw_groups: Array = w.get("spawn_groups", []) if (w.get("spawn_groups", null) is Array) else []
	if not raw_groups.is_empty():
		for gv in raw_groups:
			if gv is Dictionary:
				_active_spawn_groups.append((gv as Dictionary).duplicate(true))
		_recalc_pending_group_estimate()
		battle_manager.spawn_pve_wave_enemies([]) # Clear previous wave enemies cleanly
		for p in battle_manager.player_combat_units:
			if is_instance_valid(p) and p.is_alive() and p.ai != null:
				p.ai.state = CombatEnums.AIState.ACQUIRE_TARGET
		wave_state = WaveState.IN_COMBAT
		state_timer = 0.0

		if _active_spawn_mode == "SPAWN_ALL":
			for gi in range(_active_spawn_groups.size()):
				_spawn_group(gi, b_min_x, b_max_x, wave_idx)
		elif _active_spawn_mode == "SEQUENTIAL_GROUPS":
			_spawn_group(0, b_min_x, b_max_x, wave_idx)
		else: # DELAYED_GROUPS
			for gi in range(_active_spawn_groups.size()):
				if float(_active_spawn_groups[gi].get("spawn_delay", 0.0)) <= 0.01:
					_spawn_group(gi, b_min_x, b_max_x, wave_idx)
		CombatEvents.wave_started.emit(get_display_wave_number(), total_waves, get_current_wave_name(), wave_spawned_count + _pending_group_enemy_estimate)
		return

	var set_id: String = str(w.get("enemy_set_id", ""))
	var es: Dictionary = enemy_set_manager.get_set_by_id(set_id)
	var plan: Dictionary = enemy_set_manager.resolve_spawn_plan(es, registry, battle_manager.config, 202612 + wave_idx * 131, b_min_x, b_max_x)
	if not bool(plan.get("ok", false)):
		return

	var spawns: Array = plan.get("spawns", [])
	for sp in spawns:
		last_spawn_positions.append(sp["pos"])

	wave_spawned_count = spawns.size()
	battle_manager.spawn_pve_wave_enemies(spawns)
	for p in battle_manager.player_combat_units:
		if is_instance_valid(p) and p.is_alive() and p.ai != null:
			p.ai.state = CombatEnums.AIState.ACQUIRE_TARGET
	wave_state = WaveState.IN_COMBAT
	state_timer = 0.0
	CombatEvents.wave_started.emit(get_display_wave_number(), total_waves, get_current_wave_name(), wave_spawned_count)

func _recalc_pending_group_estimate() -> void:
	_pending_group_enemy_estimate = 0
	for gi in range(_active_spawn_groups.size()):
		if _spawned_group_indices.has(gi):
			continue
		var g: Dictionary = _active_spawn_groups[gi]
		var q_ovr: int = int(g.get("quantity_override", 0))
		if q_ovr > 0:
			_pending_group_enemy_estimate += q_ovr
		else:
			var es: Dictionary = enemy_set_manager.get_set_by_id(str(g.get("enemy_set_id", "")))
			if not es.is_empty():
				_pending_group_enemy_estimate += int(enemy_set_manager.get_set_summary(es, registry)["total"])

func _spawn_group(group_idx: int, b_min_x: float, b_max_x: float, wave_idx: int) -> void:
	if group_idx < 0 or group_idx >= _active_spawn_groups.size() or _spawned_group_indices.has(group_idx):
		return
	_spawned_group_indices[group_idx] = true
	var g: Dictionary = _active_spawn_groups[group_idx]
	var es_orig: Dictionary = enemy_set_manager.get_set_by_id(str(g.get("enemy_set_id", "")))
	if es_orig.is_empty():
		_recalc_pending_group_estimate()
		return
	var es: Dictionary = es_orig.duplicate(true)
	var zone_ovr: String = str(g.get("spawn_zone_override", "")).strip_edges()
	var q_ovr: int = int(g.get("quantity_override", 0))
	var entries: Array = es.get("entries", [])
	if not zone_ovr.is_empty():
		for ev in entries:
			if ev is Dictionary:
				(ev as Dictionary)["spawn_zone"] = zone_ovr
	if q_ovr > 0 and not entries.is_empty():
		# Proportionally scale/limit entries to exact quantity_override while keeping enemy composition!
		var orig_total: int = 0
		for ev in entries:
			if ev is Dictionary:
				orig_total += maxi(1, int((ev as Dictionary).get("quantity", 1)))
		var assigned: int = 0
		var scaled: Array = []
		for ei in range(entries.size()):
			var ed: Dictionary = (entries[ei] as Dictionary).duplicate(true)
			var q: int = maxi(1, int(ed.get("quantity", 1)))
			var new_q: int = q_ovr - assigned if ei == entries.size() - 1 else maxi(0, int(round(float(q) * float(q_ovr) / float(maxi(1, orig_total)))))
			new_q = clampi(new_q, 0, q_ovr - assigned)
			if new_q > 0:
				ed["quantity"] = new_q
				scaled.append(ed)
				assigned += new_q
		es["entries"] = scaled

	var plan: Dictionary = enemy_set_manager.resolve_spawn_plan(es, registry, battle_manager.config, 202612 + wave_idx * 131 + group_idx * 37, b_min_x, b_max_x)
	if not bool(plan.get("ok", false)):
		_recalc_pending_group_estimate()
		return
	var spawns: Array = plan.get("spawns", [])
	for sp in spawns:
		last_spawn_positions.append(sp["pos"])
	wave_spawned_count += spawns.size()
	battle_manager.append_pve_wave_enemies(spawns)
	_recalc_pending_group_estimate()
	if group_idx > 0:
		var gname := str(g.get("group_name", "Group %d" % (group_idx + 1)))
		CombatEvents.wave_started.emit(group_idx + 1, _active_spawn_groups.size(), gname, spawns.size())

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
		WaveState.TRAVEL:
			var blk: Dictionary = get_active_block()
			var trigger_x: float = float(blk.get("encounter_trigger_x", -200.0))
			var step_px: float = party_travel_speed * battle_manager.config.battle_unit_pixels * battle_delta
			var lead_x: float = -INF
			for idx in range(battle_manager.player_combat_units.size()):
				var p: CombatUnit = battle_manager.player_combat_units[idx]
				if not is_instance_valid(p) or not p.is_alive():
					continue
				# Maintain Travel Formation (Slot 1 leads, Slot 2..4 keep horizontal spacing & vertical lane)
				var desired_x: float = trigger_x - float(idx) * 56.0
				var next_x: float = minf(desired_x + 4.0, p.global_position.x + step_px)
				var lane_y: float = float(_travel_lane_y.get(p, p.global_position.y))
				var next_y: float = lerpf(p.global_position.y, lane_y, clampf(battle_delta * 4.0, 0.0, 1.0))
				p.global_position = Vector2(next_x, next_y)
				p.set_facing_sign(1.0)
				p.anim_state = CombatEnums.UnitAnimState.RUN
				if p.animator != null:
					p.animator.step(battle_delta, CombatEnums.UnitAnimState.RUN, 0.0)
				lead_x = maxf(lead_x, p.global_position.x)
			if lead_x >= trigger_x:
				var waves_t: Array = stage_config.get("waves", [])
				var cur_wt: Dictionary = waves_t[current_wave_index] if current_wave_index < waves_t.size() else {}
				var s_del: float = maxf(0.0, float(cur_wt.get("spawn_delay", 0.0)))
				if s_del > 0.01:
					wave_state = WaveState.SPAWN_DELAY
					state_timer = s_del
				else:
					_spawn_wave(current_wave_index)

		WaveState.SPAWN_DELAY:
			state_timer -= battle_delta
			if state_timer <= 0.0:
				_spawn_wave(current_wave_index)

		WaveState.IN_COMBAT:
			_wave_combat_elapsed += battle_delta
			var spawned_group_this_tick: bool = false
			# T03-03: Process Delayed or Sequential Spawn Groups inside active Battle Block!
			if has_pending_spawn_groups():
				var blk_g: Dictionary = get_active_block()
				var g_min_x: float = float(blk_g.get("start_x", -INF))
				var g_max_x: float = float(blk_g.get("end_x", INF))
				if _active_spawn_mode == "DELAYED_GROUPS":
					for gi in range(_active_spawn_groups.size()):
						if not _spawned_group_indices.has(gi):
							var g_del: float = maxf(0.0, float(_active_spawn_groups[gi].get("spawn_delay", 0.0)))
							if _wave_combat_elapsed >= g_del:
								_spawn_group(gi, g_min_x, g_max_x, current_wave_index)
								spawned_group_this_tick = true
				elif _active_spawn_mode == "SEQUENTIAL_GROUPS":
					if alive_enemies <= 0:
						var next_g: int = _spawned_group_indices.size()
						if next_g < _active_spawn_groups.size():
							var wait_s: float = maxf(0.0, float(_active_spawn_groups[next_g].get("spawn_delay", 0.0)))
							if _seq_group_wait_timer < 0.0:
								_seq_group_wait_timer = wait_s
							_seq_group_wait_timer -= battle_delta
							if _seq_group_wait_timer <= 0.0:
								_seq_group_wait_timer = -1.0
								_spawn_group(next_g, g_min_x, g_max_x, current_wave_index)
								spawned_group_this_tick = true

			# CRITICAL (T03-03): Victory MUST NOT trigger until ALL pending Spawn Groups have spawned AND all enemies defeated!
			var live_now: int = get_remaining_enemy_count()
			if not spawned_group_this_tick and not has_pending_spawn_groups() and wave_spawned_count > 0 and alive_enemies <= 0 and live_now <= 0:
				wave_cleared_count += 1
				var waves: Array = stage_config.get("waves", [])
				var is_last_wave: bool = (single_wave_index >= 0) or (current_wave_index >= waves.size() - 1)
				if is_last_wave:
					wave_state = WaveState.COMPLETED
					return "VICTORY"

				# Transition to Next Wave (or Travel to Next Continuous Block!)
				var cur_w: Dictionary = waves[current_wave_index]
				var co: Dictionary = stage_config.get("carry_over", StageConfigManager.default_carry_over())
				var trans_delay: float = maxf(0.0, float(cur_w.get("transition_delay", co.get("wave_transition_delay", 1.5))))
				var next_idx: int = current_wave_index + 1
				var next_w: Dictionary = waves[next_idx]
				var next_name: String = str(next_w.get("wave_name", "Wave %d" % (next_idx + 1)))

				current_wave_index = next_idx
				wave_spawned_count = 0
				if use_continuous_blocks:
					_apply_carry_over_rules_between_waves()
					_begin_travel_to_block(current_wave_index)
				else:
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
