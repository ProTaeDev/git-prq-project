class_name EnemyPresetManager
extends RefCounted
## Persistent Enemy Party Preset Manager (T02-06 — 2D v1.1 Test Round 02).
## - Stores presets as versioned JSON files under `user://enemy_presets/`
## - References canonical Character IDs from GameDataRegistry (NEVER duplicates full Character Data!)
## - Stores ONLY explicit Overrides, Spawn Position/Lane, Order, AI Profile, and EX Skill Config
## - Never saves transient Combat State (Current HP, Cost, Cooldowns, Buffs/Debuffs)
## - Resilient against malformed JSON or removed Character IDs (reports warnings without crashing)

const SCHEMA_VERSION: int = 1
const DEFAULT_STORAGE_DIR: String = "user://enemy_presets"

var storage_dir: String = DEFAULT_STORAGE_DIR
var last_warnings: Array[String] = []

func _init(p_storage_dir: String = DEFAULT_STORAGE_DIR) -> void:
	storage_dir = p_storage_dir
	_ensure_storage_dir()

func _ensure_storage_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir))

func _preset_file_path(preset_id: String) -> String:
	var safe_id := preset_id.strip_edges().replace("/", "_").replace("\\", "_").replace("..", "_")
	return storage_dir.path_join("%s.json" % safe_id)

func _generate_preset_id() -> String:
	return "preset_%d_%04d" % [Time.get_unix_time_from_system(), randi() % 10000]

## Serializes the current Enemy Configuration from PartySetupManager into a Preset JSON Dictionary.
func serialize_current_setup(preset_id: String, preset_name: String, party_setup: PartySetupManager) -> Dictionary:
	var members_arr: Array = []
	for i in range(party_setup.enemy_entries.size()):
		var entry: PartySetupManager.EnemySpawnEntry = party_setup.enemy_entries[i]
		var u: UnitData = entry.unit_data
		var overrides_dict: Dictionary = {}
		if entry.class_override >= 0:
			overrides_dict["class"] = entry.class_override
		if entry.attack_type_override >= 0:
			overrides_dict["attack_type"] = entry.attack_type_override
		if entry.defense_type_override >= 0:
			overrides_dict["defense_type"] = entry.defense_type_override
		if not entry.stat_overrides.is_empty():
			overrides_dict["stats"] = entry.stat_overrides.duplicate(true)

		members_arr.append({
			"order": i,
			"character_id": entry.character_id if not entry.character_id.is_empty() else (u.unit_id if u != null else ""),
			"spawn_position": CombatEnums.combat_position_name(u.combat_position) if u != null else "FRONT",
			"spawn_lane": PartySetupManager.spawn_lane_name(entry.spawn_lane),
			"overrides": overrides_dict,
			"ex_skill_config": {
				"enabled": entry.ex_skill_enabled,
			},
		})

	var supports_arr: Array = []
	for j in range(party_setup.enemy_support_entries.size()):
		var sentry: PartySetupManager.EnemySupportEntry = party_setup.enemy_support_entries[j]
		supports_arr.append({
			"order": j,
			"character_id": sentry.character_id,
			"ex_skill_config": {
				"enabled": sentry.ex_skill_enabled,
			},
		})

	var now_str := Time.get_datetime_string_from_system()
	return {
		"schema_version": SCHEMA_VERSION,
		"preset_id": preset_id,
		"preset_name": preset_name.strip_edges(),
		"formation": "2D_ORDERED_LANES",
		"ai_profile": party_setup.enemy_ai_profile,
		"pvp_mode": party_setup.pvp_mode,
		"updated_at": now_str,
		"members": members_arr,
		"supports": supports_arr,
	}

func _write_preset_dict(data: Dictionary) -> Dictionary:
	_ensure_storage_dir()
	var pid: String = str(data.get("preset_id", ""))
	if pid.is_empty():
		return { "ok": false, "error": "Missing preset_id" }
	var path := _preset_file_path(pid)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return { "ok": false, "error": "Cannot open file for writing: %s" % path }
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return { "ok": true, "preset": data, "path": path }

func _read_preset_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return { "ok": false, "error": "Preset file not found: %s" % path }
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return { "ok": false, "error": "Cannot read preset file: %s" % path }
	var text := file.get_as_text()
	file.close()

	var json := JSON.new()
	var err := json.parse(text)
	if err != OK or not (json.data is Dictionary):
		return { "ok": false, "error": "Malformed JSON in %s (line %d)" % [path.get_file(), json.get_error_line()] }

	var d: Dictionary = json.data
	if not d.has("preset_id") or not d.has("preset_name") or not (d.get("members", null) is Array):
		return { "ok": false, "error": "Incomplete preset schema in %s" % path.get_file() }
	return { "ok": true, "preset": d }

## Lists all valid presets stored in storage_dir; collects any corrupt file warnings in last_warnings.
func list_presets() -> Array[Dictionary]:
	_ensure_storage_dir()
	last_warnings.clear()
	var result: Array[Dictionary] = []

	var dir := DirAccess.open(storage_dir)
	if dir == null:
		return result

	dir.list_dir_begin()
	var fname := dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.to_lower().ends_with(".json"):
			var read_res := _read_preset_file(storage_dir.path_join(fname))
			if read_res.get("ok", false):
				result.append(read_res["preset"])
			else:
				last_warnings.append(str(read_res.get("error", "Invalid preset file: " + fname)))
		fname = dir.get_next()
	dir.list_dir_end()

	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("preset_name", "")).naturalnocasecmp_to(str(b.get("preset_name", ""))) < 0
	)
	return result

## Save As New: creates a brand-new Preset JSON with a unique ID and user-chosen name.
func save_as_new(preset_name: String, party_setup: PartySetupManager) -> Dictionary:
	var clean_name := preset_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Enemy Preset %s" % Time.get_time_string_from_system().replace(":", "")
	var pid := _generate_preset_id()
	var data := serialize_current_setup(pid, clean_name, party_setup)
	var res := _write_preset_dict(data)
	if res.get("ok", false):
		party_setup.active_enemy_preset_id = pid
		party_setup.active_enemy_preset_name = clean_name
	return res

## Overwrite: saves current Enemy Configuration back into an existing Preset ID (preserving its name).
func overwrite_preset(preset_id: String, party_setup: PartySetupManager, new_name: String = "") -> Dictionary:
	if preset_id.is_empty():
		return { "ok": false, "error": "No active preset selected to overwrite" }
	var existing := _read_preset_file(_preset_file_path(preset_id))
	var final_name := new_name.strip_edges()
	if final_name.is_empty() and existing.get("ok", false):
		final_name = str((existing["preset"] as Dictionary).get("preset_name", "Enemy Preset"))
	if final_name.is_empty():
		final_name = "Enemy Preset"
	var data := serialize_current_setup(preset_id, final_name, party_setup)
	var res := _write_preset_dict(data)
	if res.get("ok", false):
		party_setup.active_enemy_preset_id = preset_id
		party_setup.active_enemy_preset_name = final_name
	return res

## Rename: changes only the Preset Name of an existing saved Preset JSON.
func rename_preset(preset_id: String, new_name: String) -> Dictionary:
	var clean := new_name.strip_edges()
	if preset_id.is_empty() or clean.is_empty():
		return { "ok": false, "error": "Preset ID and new name are required" }
	var read_res := _read_preset_file(_preset_file_path(preset_id))
	if not read_res.get("ok", false):
		return read_res
	var d: Dictionary = read_res["preset"]
	d["preset_name"] = clean
	d["updated_at"] = Time.get_datetime_string_from_system()
	return _write_preset_dict(d)

## Duplicate: clones a saved Preset into a new Preset ID ("<Name> Copy").
func duplicate_preset(preset_id: String) -> Dictionary:
	var read_res := _read_preset_file(_preset_file_path(preset_id))
	if not read_res.get("ok", false):
		return read_res
	var copy: Dictionary = (read_res["preset"] as Dictionary).duplicate(true)
	copy["preset_id"] = _generate_preset_id()
	copy["preset_name"] = "%s (Copy)" % str(copy.get("preset_name", "Preset"))
	copy["updated_at"] = Time.get_datetime_string_from_system()
	return _write_preset_dict(copy)

## Delete: removes a Preset JSON from persistent storage.
func delete_preset(preset_id: String) -> bool:
	if preset_id.is_empty():
		return false
	var path := _preset_file_path(preset_id)
	if not FileAccess.file_exists(path):
		return false
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return err == OK

## Load: resolves every referenced Character ID against the LATEST GameDataRegistry,
## applies ONLY explicit user overrides, and populates PartySetupManager without crashing on missing IDs.
func load_preset(preset_id: String, party_setup: PartySetupManager, registry: GameDataRegistry) -> Dictionary:
	var warnings: Array[String] = []
	var read_res := _read_preset_file(_preset_file_path(preset_id))
	if not read_res.get("ok", false):
		warnings.append(str(read_res.get("error", "Failed to read preset")))
		return { "ok": false, "warnings": warnings }

	var d: Dictionary = read_res["preset"]
	var schema_ver: int = int(d.get("schema_version", 0))
	if schema_ver > SCHEMA_VERSION:
		warnings.append("Preset schema v%d is newer than supported v%d; loading best-effort." % [schema_ver, SCHEMA_VERSION])

	party_setup.clear_enemies()
	party_setup.enemy_ai_profile = str(d.get("ai_profile", "UNIVERSAL"))
	party_setup.pvp_mode = bool(d.get("pvp_mode", party_setup.enemy_ai_profile == "COMPETITIVE"))
	party_setup.active_enemy_preset_id = str(d.get("preset_id", preset_id))
	party_setup.active_enemy_preset_name = str(d.get("preset_name", ""))

	# Restore ordered Combat members from latest canonical Character Data + explicit overrides
	var raw_members: Array = d.get("members", [])
	for raw_m in raw_members:
		if not (raw_m is Dictionary):
			warnings.append("Skipped malformed member entry in preset.")
			continue
		var m: Dictionary = raw_m
		var cid: String = str(m.get("character_id", ""))
		var base_tmpl: UnitData = registry.find_template_by_id(cid)
		if base_tmpl == null:
			warnings.append("Missing Character ID '%s' — skipped safely." % cid)
			continue

		var fresh_clone: UnitData = registry.clone_as_enemy(base_tmpl)
		fresh_clone.combat_position = PartySetupManager.parse_combat_position(str(m.get("spawn_position", CombatEnums.combat_position_name(base_tmpl.combat_position))))
		var lane := PartySetupManager.parse_spawn_lane(str(m.get("spawn_lane", "AUTO")))

		var entry := PartySetupManager.EnemySpawnEntry.new(fresh_clone, lane)
		var ov: Dictionary = m.get("overrides", {}) if (m.get("overrides", null) is Dictionary) else {}
		if ov.has("class") and ov["class"] != null:
			entry.class_override = int(ov["class"])
		if ov.has("attack_type") and ov["attack_type"] != null:
			entry.attack_type_override = int(ov["attack_type"])
		if ov.has("defense_type") and ov["defense_type"] != null:
			entry.defense_type_override = int(ov["defense_type"])
		if ov.has("stats") and ov["stats"] is Dictionary:
			entry.stat_overrides = (ov["stats"] as Dictionary).duplicate(true)

		var ex_cfg: Dictionary = m.get("ex_skill_config", {}) if (m.get("ex_skill_config", null) is Dictionary) else {}
		entry.ex_skill_enabled = bool(ex_cfg.get("enabled", true))

		PartySetupManager.apply_entry_overrides(entry, base_tmpl, registry)
		if party_setup.enemy_entries.size() < PartySetupManager.MAX_ENEMY_UNITS:
			party_setup.enemy_entries.append(entry)

	# Restore off-field Enemy Supports
	var raw_supports: Array = d.get("supports", [])
	for raw_s in raw_supports:
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s
		var sid: String = str(s.get("character_id", ""))
		var base_sup: UnitData = registry.find_template_by_id(sid)
		if base_sup == null:
			warnings.append("Missing Support Character ID '%s' — skipped safely." % sid)
			continue
		var sup_clone: UnitData = registry.clone_as_enemy(base_sup)
		var ex_cfg: Dictionary = s.get("ex_skill_config", {}) if (s.get("ex_skill_config", null) is Dictionary) else {}
		var ex_en: bool = bool(ex_cfg.get("enabled", true))
		if not ex_en:
			sup_clone.ex_skill = null
		party_setup.add_enemy_support(sup_clone, ex_en)

	party_setup._sync_enemy_units()
	last_warnings = warnings
	return { "ok": true, "warnings": warnings, "preset": d }
