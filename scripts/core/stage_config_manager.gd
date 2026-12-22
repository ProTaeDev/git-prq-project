class_name StageConfigManager
extends RefCounted
## Persistent PvE Stage & Wave Configuration Manager (T02-12 — Core Development Tool on develop-2D).
## - Stores Stage Configs under `user://stage_configs/` (schema v1)
## - References Enemy Set IDs from EnemySetManager (never duplicates Enemy Set or Enemy Stats internally)
## - Provides Initial Test Stage `test_slime_invasion_01` (3 Waves: Slime Swarm -> Mixed Encounter -> Giant Slime Guard)
## - Supports Individual Stage JSON AND Complete Stage Bundle (Stage + referenced Enemy Sets + referenced Enemies)
## - Validates dependencies & ID conflicts before Import (never overwrites existing configs without explicit confirmation!)

const SCHEMA_VERSION: int = 1
const DEFAULT_STORAGE_DIR: String = "user://stage_configs"

var storage_dir: String = DEFAULT_STORAGE_DIR
var builtin_stages: Array[Dictionary] = []
var builtin_by_id: Dictionary = {}
var custom_stages: Array[Dictionary] = []
var custom_by_id: Dictionary = {}
var last_warnings: Array[String] = []

func _init(p_storage_dir: String = DEFAULT_STORAGE_DIR) -> void:
	storage_dir = p_storage_dir
	_ensure_storage_dir()
	_build_builtin_stages()

func _ensure_storage_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir.path_join("exports")))

func _stage_file_path(stage_id: String) -> String:
	var safe := stage_id.strip_edges().replace("/", "_").replace("\\", "_").replace("..", "_")
	return storage_dir.path_join("%s.json" % safe)

static func default_carry_over() -> Dictionary:
	return {
		"hp_carry_over": true,
		"cost_carry_over": true,
		"dead_revival": false,
		"buff_debuff_carry_over": true,
		"wave_transition_delay": 1.5,
	}

static func make_spawn_group(
	group_name: String,
	enemy_set_id: String,
	spawn_delay: float = 0.0,
	quantity_override: int = 0,
	spawn_zone_override: String = ""
) -> Dictionary:
	return {
		"group_name": group_name,
		"enemy_set_id": enemy_set_id,
		"spawn_delay": maxf(0.0, spawn_delay),
		"quantity_override": maxi(0, quantity_override),
		"spawn_zone_override": spawn_zone_override,
	}

static func make_wave(
	wave_number: int,
	wave_name: String,
	enemy_set_id: String,
	spawn_condition: String = "PREVIOUS_WAVE_CLEARED",
	spawn_delay: float = 0.0,
	transition_delay: float = 1.5,
	block_width: float = 1200.0,
	encounter_trigger_offset: float = 280.0,
	spawn_mode: String = "SPAWN_ALL",
	spawn_groups: Array = []
) -> Dictionary:
	return {
		"wave_number": wave_number,
		"wave_name": wave_name,
		"enemy_set_id": enemy_set_id,
		"spawn_condition": spawn_condition,
		"spawn_delay": maxf(0.0, spawn_delay),
		"transition_delay": maxf(0.0, transition_delay),
		"block_width": maxf(960.0, block_width),
		"encounter_trigger_offset": maxf(120.0, encounter_trigger_offset),
		"spawn_mode": spawn_mode,
		"spawn_groups": spawn_groups.duplicate(true),
	}

## Computes cumulative Continuous Battlefield Block layout from individual Block Widths & Block Spacing (T03-02).
## Backward compatible: older stages without block_width auto-default to 1160px per block.
static func compute_battlefield_layout(stage_dict: Dictionary) -> Dictionary:
	var waves: Array = stage_dict.get("waves", [])
	var block_gap: float = maxf(0.0, float(stage_dict.get("block_spacing", 480.0)))
	var use_continuous: bool = bool(stage_dict.get("use_continuous_blocks", false))
	var blocks: Array[Dictionary] = []
	var cursor_x: float = -540.0

	if not use_continuous:
		for i in range(waves.size()):
			var w: Dictionary = waves[i]
			var bw: float = maxf(1080.0, float(w.get("block_width", 1080.0)))
			var bmin: float = -bw * 0.5
			var bmax: float = bw * 0.5
			blocks.append({
				"wave_index": i,
				"start_x": bmin,
				"end_x": bmax,
				"width": bw,
				"player_entry_x": bmin + 205.0,
				"encounter_trigger_x": bmin + 205.0,
			})
		var total_w: float = float(blocks[0]["width"]) if not blocks.is_empty() else 1080.0
		return {
			"use_continuous": false,
			"world_min_x": -total_w * 0.5,
			"world_max_x": total_w * 0.5,
			"blocks": blocks,
		}

	for i in range(waves.size()):
		var w: Dictionary = waves[i]
		var bw: float = maxf(960.0, float(w.get("block_width", 1200.0)))
		var trig_off: float = clampf(float(w.get("encounter_trigger_offset", 280.0)), 100.0, bw * 0.45)
		var b_start: float = cursor_x
		var b_end: float = b_start + bw
		blocks.append({
			"wave_index": i,
			"start_x": b_start,
			"end_x": b_end,
			"width": bw,
			"player_entry_x": b_start + 170.0,
			"encounter_trigger_x": b_start + trig_off,
		})
		cursor_x = b_end + block_gap

	var world_min: float = float(blocks[0]["start_x"]) if not blocks.is_empty() else -540.0
	var world_max: float = float(blocks[blocks.size() - 1]["end_x"]) if not blocks.is_empty() else 540.0
	return {
		"use_continuous": true,
		"world_min_x": world_min,
		"world_max_x": world_max,
		"blocks": blocks,
	}

func _build_builtin_stages() -> void:
	builtin_stages.clear()
	builtin_by_id.clear()

	# T03-02 Section 9 — Initial Adventure Stage: Slime Adventure (3 Continuous Blocks with Individual Widths!)
	var slime_adventure := {
		"schema_version": SCHEMA_VERSION,
		"config_type": "ORIGINAL",
		"stage_id": "adv_slime_adventure_01",
		"stage_name": "Slime Adventure",
		"stage_type": int(CombatEnums.StageType.ADVENTURE),
		"clear_condition": int(CombatEnums.ClearCondition.DEFEAT_ALL),
		"score_metric": int(CombatEnums.ScoreMetric.CLEAR_TIME),
		"reward_type": int(CombatEnums.RewardType.CUSTOM),
		"use_continuous_blocks": true,
		"block_spacing": 480.0,
		"party_travel_speed": 2.3,
		"description": "Continuous 3-Block Adventure Stage: Block 1 Standard (Slime Swarm) -> Block 2 Extended (Mixed Encounter) -> Block 3 Wide Boss Arena (Giant Slime Guard).",
		"battlefield_ref": "arena_2d_continuous",
		"player_spawn_x": -370.0,
		"enemy_spawn_zones": ["FRONT", "MIDDLE", "BACK"],
		"battle_duration": 210.0,
		"carry_over": default_carry_over(),
		"waves": [
			make_wave(1, "Slime Swarm", "set_slime_swarm", "ENCOUNTER_TRIGGER", 0.0, 0.8, 1180.0, 260.0),
			make_wave(2, "Mixed Encounter", "set_mixed_encounter", "ENCOUNTER_TRIGGER", 0.0, 0.8, 1460.0, 280.0),
			make_wave(3, "Giant Slime Guard", "set_giant_slime_guard", "ENCOUNTER_TRIGGER", 0.0, 0.0, 1760.0, 300.0),
		],
	}
	builtin_stages.append(slime_adventure)
	builtin_by_id["adv_slime_adventure_01"] = slime_adventure

	# T02-12 Section 10 — Initial Test Stage: Slime Invasion (Single-Arena 3 Waves — preserved for regression compatibility)
	var slime_invasion := {
		"schema_version": SCHEMA_VERSION,
		"config_type": "ORIGINAL",
		"stage_id": "test_slime_invasion_01",
		"stage_name": "Slime Invasion",
		"stage_type": int(CombatEnums.StageType.ADVENTURE),
		"clear_condition": int(CombatEnums.ClearCondition.DEFEAT_ALL),
		"score_metric": int(CombatEnums.ScoreMetric.CLEAR_TIME),
		"reward_type": int(CombatEnums.RewardType.CUSTOM),
		"use_continuous_blocks": false,
		"block_spacing": 0.0,
		"party_travel_speed": 2.3,
		"description": "3-Wave PvE Stage: Wave 1 Slime Swarm (15) -> Wave 2 Mixed Encounter (10) -> Wave 3 Giant Slime Guard (7).",
		"battlefield_ref": "arena_2d_default",
		"player_spawn_x": -335.0,
		"enemy_spawn_zones": ["FRONT", "MIDDLE", "BACK"],
		"battle_duration": 180.0,
		"carry_over": default_carry_over(),
		"waves": [
			make_wave(1, "Slime Swarm", "set_slime_swarm", "STAGE_START", 0.0, 1.5, 1080.0, 200.0),
			make_wave(2, "Mixed Encounter", "set_mixed_encounter", "PREVIOUS_WAVE_CLEARED", 0.0, 1.5, 1080.0, 200.0),
			make_wave(3, "Giant Slime Guard", "set_giant_slime_guard", "PREVIOUS_WAVE_CLEARED", 0.0, 0.0, 1080.0, 200.0),
		],
	}
	builtin_stages.append(slime_invasion)
	builtin_by_id["test_slime_invasion_01"] = slime_invasion

	# T03-03 — EXP Farm: Slime Invasion (Single Extended Battle Block + Delayed Spawn Groups — 20 Slimes)
	var exp_slime_20 := {
		"schema_version": SCHEMA_VERSION,
		"config_type": "ORIGINAL",
		"stage_id": "exp_slime_invasion_01",
		"stage_name": "EXP Farm — Slime Invasion (20)",
		"stage_type": int(CombatEnums.StageType.EXP_FARM),
		"clear_condition": int(CombatEnums.ClearCondition.DEFEAT_ALL),
		"score_metric": int(CombatEnums.ScoreMetric.CLEAR_TIME),
		"reward_type": int(CombatEnums.RewardType.EXP),
		"use_continuous_blocks": false,
		"block_spacing": 0.0,
		"party_travel_speed": 2.3,
		"description": "EXP Farm (Single Extended Block): 20 Slimes arriving in 2 Delayed Spawn Groups. Tests AoE EX Skills, Survivability & Extended Arena.",
		"battlefield_ref": "arena_2d_extended",
		"player_spawn_x": -620.0,
		"enemy_spawn_zones": ["FRONT", "MIDDLE", "BACK"],
		"battle_duration": 150.0,
		"carry_over": default_carry_over(),
		"reward_preview": { "base_exp": 1200, "exp_per_enemy": 60, "currency_name": "EXP" },
		"waves": [
			make_wave(1, "Slime Invasion Surge", "set_slime_swarm", "STAGE_START", 0.0, 0.0, 1850.0, 260.0, "DELAYED_GROUPS", [
				make_spawn_group("Vanguard Swarm (10)", "set_slime_swarm", 0.0, 10, "FRONT"),
				make_spawn_group("Reinforcement Swarm (10)", "set_slime_swarm", 4.5, 10, "BACK"),
			]),
		],
	}
	builtin_stages.append(exp_slime_20)
	builtin_by_id["exp_slime_invasion_01"] = exp_slime_20

	# T03-03 — EXP Farm: Slime Swarm Surge (30 Slimes — Sequential Groups Stress & AoE Test)
	var exp_slime_30 := {
		"schema_version": SCHEMA_VERSION,
		"config_type": "ORIGINAL",
		"stage_id": "exp_slime_invasion_swarm_30",
		"stage_name": "EXP Farm — Slime Swarm (30)",
		"stage_type": int(CombatEnums.StageType.EXP_FARM),
		"clear_condition": int(CombatEnums.ClearCondition.DEFEAT_ALL),
		"score_metric": int(CombatEnums.ScoreMetric.CLEAR_TIME),
		"reward_type": int(CombatEnums.RewardType.EXP),
		"use_continuous_blocks": false,
		"block_spacing": 0.0,
		"party_travel_speed": 2.3,
		"description": "EXP Farm (Single Extended Block): 30 Slimes in 2 Sequential Spawn Groups (15 -> 15). High-density AoE & Swarm performance benchmark.",
		"battlefield_ref": "arena_2d_extended",
		"player_spawn_x": -660.0,
		"enemy_spawn_zones": ["FRONT", "MIDDLE", "BACK"],
		"battle_duration": 180.0,
		"carry_over": default_carry_over(),
		"reward_preview": { "base_exp": 2000, "exp_per_enemy": 80, "currency_name": "EXP" },
		"waves": [
			make_wave(1, "30-Slime Swarm", "set_slime_swarm", "STAGE_START", 0.0, 0.0, 1950.0, 260.0, "SEQUENTIAL_GROUPS", [
				make_spawn_group("First Swarm (15)", "set_slime_swarm", 0.0, 15, ""),
				make_spawn_group("Second Swarm (15)", "set_slime_swarm", 0.8, 15, ""),
			]),
		],
	}
	builtin_stages.append(exp_slime_30)
	builtin_by_id["exp_slime_invasion_swarm_30"] = exp_slime_30

	# T03-04 — Money Farm: Golden Slime Challenge (Time Attack 60s, Passive Infinite-HP Target, Burst & DPS Analytics)
	var money_golden_slime := {
		"schema_version": SCHEMA_VERSION,
		"config_type": "ORIGINAL",
		"stage_id": "money_golden_slime_challenge",
		"stage_name": "Money Farm — Golden Slime Challenge",
		"stage_type": int(CombatEnums.StageType.MONEY_FARM),
		"clear_condition": int(CombatEnums.ClearCondition.TIME_UP),
		"score_metric": int(CombatEnums.ScoreMetric.TOTAL_DAMAGE),
		"reward_type": int(CombatEnums.RewardType.MONEY),
		"use_continuous_blocks": false,
		"block_spacing": 0.0,
		"party_travel_speed": 2.3,
		"description": "Money Farm (60s Time Attack): Deal maximum burst & sustained damage against Passive Infinite-HP Golden Giant Slime for Bronze/Silver/Gold/Platinum Rewards.",
		"battlefield_ref": "arena_2d_extended",
		"player_spawn_x": -460.0,
		"enemy_spawn_zones": ["MIDDLE"],
		"battle_duration": 60.0,
		"carry_over": default_carry_over(),
		"enemy_behavior_override": {
			"movement_enabled": false,
			"normal_attack_enabled": false,
			"skill_enabled": false,
			"targetable": true,
			"damageable": true,
			"hp_mode": "INFINITE",
		},
		"reward_preview": {
			"base_money": 500,
			"money_per_1000_dmg": 250,
			"tiers": [
				{ "name": "Bronze", "min_damage": 0.0, "bonus_money": 200 },
				{ "name": "Silver", "min_damage": 4000.0, "bonus_money": 800 },
				{ "name": "Gold", "min_damage": 9000.0, "bonus_money": 2000 },
				{ "name": "Platinum", "min_damage": 16000.0, "bonus_money": 4500 },
			],
		},
		"waves": [
			make_wave(1, "Golden Slime Target", "set_golden_slime_target", "STAGE_START", 0.0, 0.0, 1450.0, 240.0),
		],
	}
	builtin_stages.append(money_golden_slime)
	builtin_by_id["money_golden_slime_challenge"] = money_golden_slime

func is_builtin_stage_id(stage_id: String) -> bool:
	return builtin_by_id.has(stage_id)

func get_all_stages() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for b in builtin_stages:
		all.append(b.duplicate(true))
	for c in custom_stages:
		all.append(c.duplicate(true))
	return all

func get_stage_by_id(stage_id: String) -> Dictionary:
	if builtin_by_id.has(stage_id):
		return (builtin_by_id[stage_id] as Dictionary).duplicate(true)
	if custom_by_id.has(stage_id):
		return (custom_by_id[stage_id] as Dictionary).duplicate(true)
	return {}

func _make_unique_stage_id(base_name: String) -> String:
	var clean := ""
	for ch in base_name.strip_edges().to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			clean += ch
		elif ch == " " or ch == "-":
			clean += "_"
	if clean.is_empty():
		clean = "custom_stage"
	var idx := 1
	while true:
		var cand := "%s_%02d" % [clean, idx]
		if not builtin_by_id.has(cand) and not custom_by_id.has(cand) and not FileAccess.file_exists(_stage_file_path(cand)):
			return cand
		idx += 1
	return "%s_%d" % [clean, Time.get_unix_time_from_system()]

## Validates Stage Configuration and every Wave's Enemy Set & Enemy references.
func validate_stage(stage_dict: Dictionary, set_manager: EnemySetManager, registry: GameDataRegistry, allow_builtin_id: bool = true) -> Array[String]:
	var errs: Array[String] = []
	var sid: String = str(stage_dict.get("stage_id", "")).strip_edges()
	if sid.is_empty():
		errs.append("Missing stage_id.")
	elif not allow_builtin_id and is_builtin_stage_id(sid):
		errs.append("Built-in Stage '%s' is Read-Only. Duplicate to customize." % sid)

	if str(stage_dict.get("stage_name", "")).strip_edges().is_empty():
		errs.append("Stage Name cannot be empty.")

	var waves_v = stage_dict.get("waves", null)
	if not (waves_v is Array) or (waves_v as Array).is_empty():
		errs.append("Stage must have at least 1 Wave.")
		return errs

	var waves: Array = waves_v
	for i in range(waves.size()):
		var wv = waves[i]
		if not (wv is Dictionary):
			errs.append("Wave #%d is malformed." % (i + 1))
			continue
		var w: Dictionary = wv
		var s_groups: Array = w.get("spawn_groups", []) if (w.get("spawn_groups", null) is Array) else []
		if not s_groups.is_empty():
			for gi in range(s_groups.size()):
				var g_v = s_groups[gi]
				if not (g_v is Dictionary):
					errs.append("Wave %d Group %d is malformed." % [i + 1, gi + 1])
					continue
				var g_sid: String = str((g_v as Dictionary).get("enemy_set_id", "")).strip_edges()
				if g_sid.is_empty():
					errs.append("Wave %d Group %d is missing enemy_set_id." % [i + 1, gi + 1])
				elif set_manager != null:
					var ges: Dictionary = set_manager.get_set_by_id(g_sid)
					if ges.is_empty():
						errs.append("Wave %d Group %d: Unresolved Enemy Set ID '%s'." % [i + 1, gi + 1, g_sid])
					elif registry != null:
						var g_errs := set_manager.validate_set(ges, registry, true)
						for ge in g_errs:
							errs.append("Wave %d Group %d (%s): %s" % [i + 1, gi + 1, g_sid, ge])
			continue
		var es_id: String = str(w.get("enemy_set_id", "")).strip_edges()
		if es_id.is_empty():
			errs.append("Wave %d is missing enemy_set_id." % (i + 1))
		elif set_manager != null:
			var es: Dictionary = set_manager.get_set_by_id(es_id)
			if es.is_empty():
				errs.append("Wave %d: Unresolved Enemy Set ID '%s'." % [i + 1, es_id])
			elif registry != null:
				var set_errs := set_manager.validate_set(es, registry, true)
				for se in set_errs:
					errs.append("Wave %d (%s): %s" % [i + 1, es_id, se])

	return errs

func get_stage_summary(stage_dict: Dictionary, set_manager: EnemySetManager, registry: GameDataRegistry) -> Dictionary:
	var waves: Array = stage_dict.get("waves", []) if (stage_dict.get("waves", null) is Array) else []
	var total: int = 0
	var small: int = 0
	var medium: int = 0
	var boss: int = 0
	for wv in waves:
		if not (wv is Dictionary):
			continue
		var wd: Dictionary = wv
		var s_groups: Array = wd.get("spawn_groups", []) if (wd.get("spawn_groups", null) is Array) else []
		if not s_groups.is_empty() and set_manager != null:
			for gv in s_groups:
				if not (gv is Dictionary):
					continue
				var gd: Dictionary = gv
				var ges: Dictionary = set_manager.get_set_by_id(str(gd.get("enemy_set_id", "")))
				if not ges.is_empty():
					var gs := set_manager.get_set_summary(ges, registry)
					var q_ovr: int = int(gd.get("quantity_override", 0))
					if q_ovr > 0:
						total += q_ovr
						var base_t: int = maxi(1, int(gs["total"]))
						small += int(round(float(gs["small"]) * float(q_ovr) / float(base_t)))
						medium += int(round(float(gs["medium"]) * float(q_ovr) / float(base_t)))
						boss += int(round(float(gs["boss"]) * float(q_ovr) / float(base_t)))
					else:
						total += int(gs["total"])
						small += int(gs["small"])
						medium += int(gs["medium"])
						boss += int(gs["boss"])
			continue
		var es_id: String = str(wd.get("enemy_set_id", ""))
		if set_manager != null:
			var es: Dictionary = set_manager.get_set_by_id(es_id)
			if not es.is_empty():
				var s := set_manager.get_set_summary(es, registry)
				total += int(s["total"])
				small += int(s["small"])
				medium += int(s["medium"])
				boss += int(s["boss"])
	var errs := validate_stage(stage_dict, set_manager, registry, true)
	return {
		"wave_count": waves.size(),
		"total_enemies": total,
		"small": small,
		"medium": medium,
		"boss": boss,
		"valid": errs.is_empty(),
		"errors": errs,
	}

func load_all() -> Array[String]:
	_ensure_storage_dir()
	last_warnings.clear()
	custom_stages.clear()
	custom_by_id.clear()
	var dir := DirAccess.open(storage_dir)
	if dir == null:
		return last_warnings

	var fnames: Array[String] = []
	dir.list_dir_begin()
	var fn := dir.get_next()
	while not fn.is_empty():
		if not dir.current_is_dir() and fn.to_lower().ends_with(".json"):
			fnames.append(fn)
		fn = dir.get_next()
	dir.list_dir_end()
	fnames.sort()

	for fname in fnames:
		var path := storage_dir.path_join(fname)
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			last_warnings.append("Cannot read %s" % fname)
			continue
		var txt := f.get_as_text()
		f.close()
		var json := JSON.new()
		if json.parse(txt) != OK or not (json.data is Dictionary):
			last_warnings.append("Corrupt Stage JSON in %s — skipped safely." % fname)
			continue
		var d: Dictionary = (json.data as Dictionary).duplicate(true)
		var sid: String = str(d.get("stage_id", "")).strip_edges()
		if sid.is_empty() or is_builtin_stage_id(sid):
			last_warnings.append("Invalid or conflicting stage_id in %s — skipped." % fname)
			continue
		d["config_type"] = "CUSTOM"
		_register_custom_in_memory(d)
	return last_warnings

func _register_custom_in_memory(d: Dictionary) -> void:
	var sid := str(d["stage_id"])
	if custom_by_id.has(sid):
		for i in range(custom_stages.size()):
			if str(custom_stages[i]["stage_id"]) == sid:
				custom_stages[i] = d
				break
	else:
		custom_stages.append(d)
	custom_by_id[sid] = d

func create_new_stage(stage_name: String, set_manager: EnemySetManager, registry: GameDataRegistry) -> Dictionary:
	var clean := stage_name.strip_edges()
	if clean.is_empty():
		clean = "New PvE Stage"
	var d := {
		"schema_version": SCHEMA_VERSION,
		"config_type": "CUSTOM",
		"stage_id": _make_unique_stage_id(clean),
		"stage_name": clean,
		"description": "",
		"battlefield_ref": "arena_2d_default",
		"player_spawn_x": -335.0,
		"enemy_spawn_zones": ["FRONT", "MIDDLE", "BACK"],
		"battle_duration": 180.0,
		"carry_over": default_carry_over(),
		"waves": [
			make_wave(1, "Wave 1", "set_slime_swarm", "STAGE_START", 0.0, 1.5),
		],
	}
	return save_stage(d, set_manager, registry)

func duplicate_stage(source_dict: Dictionary, set_manager: EnemySetManager, registry: GameDataRegistry, new_name: String = "") -> Dictionary:
	if source_dict.is_empty():
		return { "ok": false, "error": "No Stage selected." }
	var copy: Dictionary = source_dict.duplicate(true)
	var clean := new_name.strip_edges()
	if clean.is_empty():
		clean = "%s — Custom" % str(source_dict.get("stage_name", "Stage"))
	copy["stage_id"] = _make_unique_stage_id(clean)
	copy["stage_name"] = clean
	copy["config_type"] = "CUSTOM"
	return save_stage(copy, set_manager, registry)

func save_stage(stage_dict: Dictionary, set_manager: EnemySetManager, registry: GameDataRegistry) -> Dictionary:
	var errs := validate_stage(stage_dict, set_manager, registry, false)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }
	var data: Dictionary = stage_dict.duplicate(true)
	# Normalize sequential wave numbers
	var waves: Array = data.get("waves", [])
	for i in range(waves.size()):
		(waves[i] as Dictionary)["wave_number"] = i + 1
	data["schema_version"] = SCHEMA_VERSION
	data["config_type"] = "CUSTOM"
	data["updated_at"] = Time.get_datetime_string_from_system()
	_ensure_storage_dir()
	var path := _stage_file_path(str(data["stage_id"]))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return { "ok": false, "error": "Cannot write %s" % path }
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	_register_custom_in_memory(data)
	return { "ok": true, "stage": data.duplicate(true), "path": path }

func rename_stage(stage_id: String, new_name: String, set_manager: EnemySetManager, registry: GameDataRegistry) -> Dictionary:
	if is_builtin_stage_id(stage_id) or not custom_by_id.has(stage_id):
		return { "ok": false, "error": "Built-in Stages are Read-Only or Stage not found." }
	var clean := new_name.strip_edges()
	if clean.is_empty():
		return { "ok": false, "error": "Stage Name cannot be empty." }
	var d: Dictionary = (custom_by_id[stage_id] as Dictionary).duplicate(true)
	d["stage_name"] = clean
	return save_stage(d, set_manager, registry)

func delete_stage(stage_id: String) -> bool:
	if stage_id.is_empty() or is_builtin_stage_id(stage_id):
		return false
	var path := _stage_file_path(stage_id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	custom_by_id.erase(stage_id)
	for i in range(custom_stages.size() - 1, -1, -1):
		if str(custom_stages[i]["stage_id"]) == stage_id:
			custom_stages.remove_at(i)
	return true

## Used by EnemySetEditorModal (T02-11) to warn user before deleting an Enemy Set referenced by a Stage!
func find_stages_referencing_set(set_id: String) -> Array[String]:
	var refs: Array[String] = []
	for st in get_all_stages():
		var waves: Array = st.get("waves", [])
		for wv in waves:
			if wv is Dictionary and str((wv as Dictionary).get("enemy_set_id", "")) == set_id:
				refs.append(str(st.get("stage_name", st.get("stage_id", "Stage"))))
				break
	return refs

## Export 1: Individual Stage JSON
func export_stage_json(stage_dict: Dictionary, set_manager: EnemySetManager, registry: GameDataRegistry, export_path: String = "") -> Dictionary:
	var errs := validate_stage(stage_dict, set_manager, registry, true)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }
	_ensure_storage_dir()
	var target_path := export_path.strip_edges()
	if target_path.is_empty():
		target_path = storage_dir.path_join("exports/%s_stage.json" % str(stage_dict.get("stage_id", "stage")))
	var txt := JSON.stringify(stage_dict, "\t")
	var f := FileAccess.open(target_path, FileAccess.WRITE)
	if f == null:
		return { "ok": false, "error": "Cannot write %s" % target_path }
	f.store_string(txt)
	f.close()
	return { "ok": true, "path": target_path, "global_path": ProjectSettings.globalize_path(target_path), "json": txt }

## Export 2: Complete Stage Bundle JSON (Stage + all referenced Enemy Sets + all referenced Enemy Configs — NO asset binaries!)
func export_stage_bundle_json(
	stage_dict: Dictionary,
	set_manager: EnemySetManager,
	enemy_cfg_manager: EnemyConfigManager,
	registry: GameDataRegistry,
	export_path: String = ""
) -> Dictionary:
	var errs := validate_stage(stage_dict, set_manager, registry, true)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }

	var bundled_sets: Array[Dictionary] = []
	var seen_sets: Dictionary = {}
	var bundled_enemies: Array[Dictionary] = []
	var seen_enemies: Dictionary = {}

	for wv in stage_dict.get("waves", []):
		var sid: String = str((wv as Dictionary).get("enemy_set_id", ""))
		if sid.is_empty() or seen_sets.has(sid):
			continue
		var es: Dictionary = set_manager.get_set_by_id(sid)
		if not es.is_empty():
			seen_sets[sid] = true
			bundled_sets.append(es)
			for ev in es.get("entries", []):
				var eid: String = str((ev as Dictionary).get("enemy_id", ""))
				if eid.is_empty() or seen_enemies.has(eid):
					continue
				var eu: UnitData = registry.find_enemy_by_id(eid)
				if eu != null and enemy_cfg_manager != null:
					seen_enemies[eid] = true
					bundled_enemies.append(enemy_cfg_manager.serialize_enemy(eu))

	var bundle := {
		"bundle_type": "STAGE_BUNDLE",
		"schema_version": SCHEMA_VERSION,
		"exported_at": Time.get_datetime_string_from_system(),
		"stage": stage_dict.duplicate(true),
		"enemy_sets": bundled_sets,
		"enemies": bundled_enemies,
	}

	_ensure_storage_dir()
	var target_path := export_path.strip_edges()
	if target_path.is_empty():
		target_path = storage_dir.path_join("exports/%s_bundle.json" % str(stage_dict.get("stage_id", "stage")))
	var txt := JSON.stringify(bundle, "\t")
	var f := FileAccess.open(target_path, FileAccess.WRITE)
	if f == null:
		return { "ok": false, "error": "Cannot write %s" % target_path }
	f.store_string(txt)
	f.close()
	return { "ok": true, "path": target_path, "global_path": ProjectSettings.globalize_path(target_path), "json": txt, "bundle": bundle }

## Imports either an Individual Stage JSON OR a Complete Stage Bundle JSON.
## Checks dependencies and ID conflicts BEFORE saving — NEVER silently overwrites existing configs!
## Pass `remap_conflicts = true` to safely import as brand-new Custom IDs when conflicts exist.
func import_stage_or_bundle_json(
	path_or_json: String,
	set_manager: EnemySetManager,
	enemy_cfg_manager: EnemyConfigManager,
	registry: GameDataRegistry,
	remap_conflicts: bool = false
) -> Dictionary:
	var raw := path_or_json.strip_edges()
	if raw.is_empty():
		return { "ok": false, "error": "Provide a JSON file path or paste JSON content." }
	var json_text := raw
	if not raw.begins_with("{"):
		if not FileAccess.file_exists(raw):
			return { "ok": false, "error": "Import file not found: %s" % raw }
		var f := FileAccess.open(raw, FileAccess.READ)
		if f == null:
			return { "ok": false, "error": "Cannot open %s" % raw }
		json_text = f.get_as_text()
		f.close()

	var json := JSON.new()
	if json.parse(json_text) != OK or not (json.data is Dictionary):
		return { "ok": false, "error": "Invalid JSON format (line %d)." % json.get_error_line() }

	var parsed: Dictionary = (json.data as Dictionary).duplicate(true)
	var is_bundle: bool = str(parsed.get("bundle_type", "")) == "STAGE_BUNDLE"
	var stage_d: Dictionary = (parsed.get("stage", {}) as Dictionary).duplicate(true) if is_bundle else parsed

	# Step 1: Detect ID conflicts BEFORE mutating anything!
	var conflicts: Array[String] = []
	var st_id: String = str(stage_d.get("stage_id", "")).strip_edges()
	if not st_id.is_empty() and (is_builtin_stage_id(st_id) or custom_by_id.has(st_id)):
		conflicts.append("Stage ID '%s' already exists" % st_id)

	var bundle_sets: Array = parsed.get("enemy_sets", []) if is_bundle else []
	var bundle_enemies: Array = parsed.get("enemies", []) if is_bundle else []
	if is_bundle:
		for ed in bundle_enemies:
			if ed is Dictionary:
				var eid := str((ed as Dictionary).get("enemy_id", ""))
				if registry.custom_enemies_by_id.has(eid):
					conflicts.append("Custom Enemy ID '%s' already exists" % eid)
		for sd in bundle_sets:
			if sd is Dictionary:
				var esid := str((sd as Dictionary).get("set_id", ""))
				if set_manager.custom_by_id.has(esid):
					conflicts.append("Custom Enemy Set ID '%s' already exists" % esid)

	if not conflicts.is_empty() and not remap_conflicts:
		return {
			"ok": false,
			"has_conflicts": true,
			"conflicts": conflicts,
			"error": "ID Conflict detected (nothing overwritten): %s. Use 'Import as Copy' to auto-remap IDs." % "; ".join(conflicts),
		}

	# Step 2: Import bundled Enemies & Enemy Sets first (preserving built-ins, remapping custom IDs when needed)
	var enemy_id_map: Dictionary = {}
	var set_id_map: Dictionary = {}

	if is_bundle:
		for ed_v in bundle_enemies:
			if not (ed_v is Dictionary):
				continue
			var ed: Dictionary = (ed_v as Dictionary).duplicate(true)
			var old_eid := str(ed.get("enemy_id", ""))
			if registry.is_original_enemy_id(old_eid):
				enemy_id_map[old_eid] = old_eid
				continue
			if registry.custom_enemies_by_id.has(old_eid) and remap_conflicts:
				var imp_e := enemy_cfg_manager.import_enemy_json(JSON.stringify(ed), registry)
				if not imp_e.get("ok", false):
					return { "ok": false, "error": "Bundled Enemy import failed: %s" % str(imp_e.get("error", "")) }
				enemy_id_map[old_eid] = (imp_e["enemy"] as UnitData).unit_id
			elif not registry.custom_enemies_by_id.has(old_eid):
				var imp_e2 := enemy_cfg_manager.import_enemy_json(JSON.stringify(ed), registry)
				if not imp_e2.get("ok", false):
					return { "ok": false, "error": "Bundled Enemy import failed: %s" % str(imp_e2.get("error", "")) }
				enemy_id_map[old_eid] = (imp_e2["enemy"] as UnitData).unit_id

		for sd_v in bundle_sets:
			if not (sd_v is Dictionary):
				continue
			var sd: Dictionary = (sd_v as Dictionary).duplicate(true)
			var old_sid := str(sd.get("set_id", ""))
			if set_manager.is_builtin_set_id(old_sid):
				set_id_map[old_sid] = old_sid
				continue
			for ev in sd.get("entries", []):
				if ev is Dictionary:
					var oe := str((ev as Dictionary).get("enemy_id", ""))
					if enemy_id_map.has(oe):
						(ev as Dictionary)["enemy_id"] = enemy_id_map[oe]
			var imp_s := set_manager.import_set_json(JSON.stringify(sd), registry)
			if not imp_s.get("ok", false):
				return { "ok": false, "error": "Bundled Enemy Set import failed: %s" % str(imp_s.get("error", "")) }
			set_id_map[old_sid] = str((imp_s["set"] as Dictionary)["set_id"])

	# Remap wave set IDs if any were remapped during bundle import
	for wv in stage_d.get("waves", []):
		if wv is Dictionary:
			var ws := str((wv as Dictionary).get("enemy_set_id", ""))
			if set_id_map.has(ws):
				(wv as Dictionary)["enemy_set_id"] = set_id_map[ws]

	if st_id.is_empty() or is_builtin_stage_id(st_id) or custom_by_id.has(st_id):
		stage_d["stage_id"] = _make_unique_stage_id(st_id if not st_id.is_empty() else str(stage_d.get("stage_name", "imported_stage")))
	stage_d["config_type"] = "CUSTOM"

	return save_stage(stage_d, set_manager, registry)
