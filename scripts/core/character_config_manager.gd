class_name CharacterConfigManager
extends RefCounted
## Persistent Custom Character Configuration Manager (T02-08 — 2D v1.1 Test Round 02).
## - Stores Custom Playable Character Configs as versioned JSON under `user://character_configs/`
## - Separates Character Identity (base_character_id) from Config Identity (custom_config_id)
## - Shares all visual/audio assets from Base Character (zero asset duplication!)
## - Original Characters are strictly Read-Only and can NEVER be overwritten or deleted
## - Supports Save, Save As, Load, Duplicate, Rename, Reset to Original, Delete, Export JSON, and Import JSON

const SCHEMA_VERSION: int = 1
const DEFAULT_STORAGE_DIR: String = "user://character_configs"

var storage_dir: String = DEFAULT_STORAGE_DIR
var last_warnings: Array[String] = []

func _init(p_storage_dir: String = DEFAULT_STORAGE_DIR) -> void:
	storage_dir = p_storage_dir
	_ensure_storage_dir()

func _ensure_storage_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir.path_join("exports")))

func _config_file_path(config_id: String) -> String:
	var safe := config_id.strip_edges().replace("/", "_").replace("\\", "_").replace("..", "_")
	return storage_dir.path_join("%s.json" % safe)

func _make_unique_config_id(base_id: String, registry: GameDataRegistry) -> String:
	var clean_base := base_id.strip_edges().to_lower()
	if clean_base.is_empty():
		clean_base = "custom"
	var idx := 1
	while true:
		var cand := "%s_custom_%02d" % [clean_base, idx]
		if not registry.is_original_character_id(cand) and not registry.custom_by_id.has(cand) and not FileAccess.file_exists(_config_file_path(cand)):
			return cand
		idx += 1
	return "%s_custom_%d" % [clean_base, Time.get_unix_time_from_system()]

## Serializes a UnitData into a clean versioned JSON dictionary (no asset binaries exported!).
func serialize_unit(u: UnitData) -> Dictionary:
	var ex_dict: Dictionary = {}
	if u.ex_skill != null:
		var sk: SkillData = u.ex_skill
		ex_dict = {
			"skill_id": sk.skill_id,
			"display_name": sk.display_name,
			"cost": sk.cost,
			"damage_multiplier": sk.damage_multiplier,
			"heal_multiplier": sk.heal_multiplier,
			"cast_range": sk.cast_range,
			"skill_reach": sk.skill_reach,
			"effect_radius": sk.effect_radius,
			"effect_angle_deg": sk.effect_angle_deg,
			"shield_max_hp_ratio": sk.shield_max_hp_ratio,
			"shield_duration": sk.shield_duration,
			"preparation_time": sk.preparation_time,
			"recovery_time": sk.recovery_time,
		}
		if not sk.status_effects.is_empty() and sk.status_effects[0] != null:
			ex_dict["status_magnitude"] = sk.status_effects[0].magnitude
			ex_dict["status_duration"] = sk.status_effects[0].duration

	return {
		"schema_version": SCHEMA_VERSION,
		"config_type": "CUSTOM" if u.is_custom_config else "ORIGINAL",
		"base_character_id": u.get_asset_character_id(),
		"custom_config_id": u.unit_id,
		"display_name": u.display_name.strip_edges(),
		"updated_at": Time.get_datetime_string_from_system(),
		"attributes": {
			"unit_class": int(u.unit_class),
			"combat_position": int(u.combat_position),
			"attack_type": int(u.attack_type),
			"defense_type": int(u.defense_type),
		},
		"combat_stats": {
			"max_hp": u.max_hp,
			"atk": u.atk,
			"attack_range": u.attack_range,
			"attack_speed": u.attack_speed,
			"move_speed": u.move_speed,
			"is_ranged_projectile": u.is_ranged_projectile,
			"projectile_speed": u.projectile_speed,
			"attack_windup_time": u.attack_windup_time,
			"attack_execution_time": u.attack_execution_time,
			"attack_recovery_time": u.attack_recovery_time,
		},
		"normal_attack_pattern": {
			"weapon_type": int(u.weapon_type),
			"attack_pattern": int(u.attack_pattern),
			"primary_damage_multiplier": u.normal_primary_dmg_mult,
			"secondary_damage_multiplier": u.normal_secondary_dmg_mult,
			"arc_angle_deg": u.normal_arc_angle_deg,
			"arc_range": u.normal_arc_range,
			"line_length": u.normal_line_length,
			"line_width": u.normal_line_width,
			"splash_radius": u.normal_splash_radius,
		},
		"ex_skill": ex_dict,
	}

## Validates a serialized config dictionary before Save, Import, or Apply.
## Returns an Array of error strings (empty = valid).
func validate_config_dict(d: Dictionary, registry: GameDataRegistry, allow_original_id: bool = false) -> Array[String]:
	var errs: Array[String] = []
	if not d.has("base_character_id") or str(d["base_character_id"]).strip_edges().is_empty():
		errs.append("Missing base_character_id.")
	else:
		var base_id: String = str(d["base_character_id"])
		if not registry.wildflowers_by_id.has(base_id):
			errs.append("Unknown Base Character ID '%s'." % base_id)

	var cid: String = str(d.get("custom_config_id", "")).strip_edges()
	if cid.is_empty():
		errs.append("Missing custom_config_id.")
	elif not allow_original_id and registry.is_original_character_id(cid):
		errs.append("Config ID '%s' cannot overwrite an Original Character." % cid)

	if str(d.get("display_name", "")).strip_edges().is_empty():
		errs.append("Display Name cannot be empty.")

	var stats_v = d.get("combat_stats", null)
	if not (stats_v is Dictionary):
		errs.append("Missing combat_stats section.")
	else:
		var st: Dictionary = stats_v
		if float(st.get("max_hp", 0.0)) <= 0.0:
			errs.append("Max HP must be > 0.")
		if float(st.get("atk", -1.0)) < 0.0:
			errs.append("ATK must be >= 0.")
		if float(st.get("attack_range", 0.0)) <= 0.0:
			errs.append("Attack Range must be > 0.")
		if float(st.get("attack_speed", 0.0)) <= 0.0:
			errs.append("Attack Speed must be > 0.")
		if float(st.get("move_speed", -1.0)) < 0.0:
			errs.append("Movement Speed must be >= 0.")

	var ex_v = d.get("ex_skill", null)
	if ex_v is Dictionary and not (ex_v as Dictionary).is_empty():
		var ex: Dictionary = ex_v
		var cost_v: float = float(ex.get("cost", 0.0))
		if cost_v < 0.0 or cost_v > 10.0:
			errs.append("EX Cost must be between 0 and 10.")
		if float(ex.get("damage_multiplier", 0.0)) < 0.0:
			errs.append("Damage Multiplier must be >= 0.")
		if float(ex.get("heal_multiplier", 0.0)) < 0.0:
			errs.append("Heal Multiplier must be >= 0.")
		if float(ex.get("preparation_time", 0.1)) < 0.05:
			errs.append("Preparation Time must be >= 0.05s.")
		if float(ex.get("recovery_time", 0.1)) < 0.05:
			errs.append("Recovery Time must be >= 0.05s.")

	# Optional section (backward compatible with pre-T02-09 configs)
	var nap_v = d.get("normal_attack_pattern", null)
	if nap_v is Dictionary and not (nap_v as Dictionary).is_empty():
		var nap: Dictionary = nap_v
		if float(nap.get("primary_damage_multiplier", 1.0)) < 0.0:
			errs.append("Primary Damage Multiplier must be >= 0.")
		if float(nap.get("secondary_damage_multiplier", 0.0)) < 0.0:
			errs.append("Secondary Damage Multiplier must be >= 0.")
		var pat: int = int(nap.get("attack_pattern", int(CombatEnums.AttackPattern.SINGLE)))
		if pat == int(CombatEnums.AttackPattern.ARC):
			if float(nap.get("arc_angle_deg", 110.0)) <= 0.0 or float(nap.get("arc_angle_deg", 110.0)) > 360.0:
				errs.append("Arc Angle must be between 1 and 360 deg.")
			if float(nap.get("arc_range", 2.0)) <= 0.0:
				errs.append("Arc Range must be > 0.")
		elif pat == int(CombatEnums.AttackPattern.LINE):
			if float(nap.get("line_length", 3.2)) <= 0.0:
				errs.append("Line Length must be > 0.")
			if float(nap.get("line_width", 0.9)) <= 0.0:
				errs.append("Line Width must be > 0.")
		elif pat == int(CombatEnums.AttackPattern.SPLASH):
			if float(nap.get("splash_radius", 1.6)) <= 0.0:
				errs.append("Splash Radius must be > 0.")

	return errs

## Hydrates a Custom UnitData from JSON by deep-cloning the Base Character (inheriting all assets!)
## and applying all saved attributes, combat stats, and EX Skill parameters.
func deserialize_to_unit(d: Dictionary, registry: GameDataRegistry) -> Dictionary:
	var errs := validate_config_dict(d, registry, false)
	if not errs.is_empty():
		return { "ok": false, "errors": errs }

	var base_id: String = str(d["base_character_id"])
	var base_orig: UnitData = registry.wildflowers_by_id[base_id]
	var unit: UnitData = base_orig.clone_unit_data()
	unit.unit_id = str(d["custom_config_id"]).strip_edges()
	unit.base_character_id = base_id
	unit.is_custom_config = true
	unit.display_name = str(d["display_name"]).strip_edges()
	unit.is_initial_party = false

	var attrs: Dictionary = d.get("attributes", {}) if (d.get("attributes", null) is Dictionary) else {}
	if attrs.has("unit_class"):
		unit.unit_class = int(attrs["unit_class"]) as CombatEnums.UnitClass
	if attrs.has("combat_position"):
		unit.combat_position = int(attrs["combat_position"]) as CombatEnums.CombatPosition
	if attrs.has("attack_type"):
		unit.attack_type = int(attrs["attack_type"]) as CombatEnums.AttackType
	if attrs.has("defense_type"):
		unit.defense_type = int(attrs["defense_type"]) as CombatEnums.DefenseType

	var st: Dictionary = d.get("combat_stats", {})
	unit.max_hp = float(st.get("max_hp", unit.max_hp))
	unit.atk = float(st.get("atk", unit.atk))
	unit.attack_range = float(st.get("attack_range", unit.attack_range))
	unit.attack_speed = float(st.get("attack_speed", unit.attack_speed))
	unit.move_speed = float(st.get("move_speed", unit.move_speed))
	unit.is_ranged_projectile = bool(st.get("is_ranged_projectile", unit.is_ranged_projectile))
	unit.projectile_speed = float(st.get("projectile_speed", unit.projectile_speed))
	unit.attack_windup_time = float(st.get("attack_windup_time", unit.attack_windup_time))
	unit.attack_execution_time = float(st.get("attack_execution_time", unit.attack_execution_time))
	unit.attack_recovery_time = float(st.get("attack_recovery_time", unit.attack_recovery_time))

	# T02-09 Normal Attack Pattern (Backward Compatibility: old configs without this block default to SINGLE!)
	var nap_v = d.get("normal_attack_pattern", null)
	if nap_v is Dictionary and not (nap_v as Dictionary).is_empty():
		var nap: Dictionary = nap_v
		if nap.has("weapon_type"):
			unit.weapon_type = int(nap["weapon_type"]) as CombatEnums.WeaponType
		unit.attack_pattern = int(nap.get("attack_pattern", int(CombatEnums.AttackPattern.SINGLE))) as CombatEnums.AttackPattern
		unit.normal_primary_dmg_mult = float(nap.get("primary_damage_multiplier", 1.0))
		unit.normal_secondary_dmg_mult = float(nap.get("secondary_damage_multiplier", 0.0))
		unit.normal_arc_angle_deg = float(nap.get("arc_angle_deg", unit.normal_arc_angle_deg))
		unit.normal_arc_range = float(nap.get("arc_range", unit.normal_arc_range))
		unit.normal_line_length = float(nap.get("line_length", unit.normal_line_length))
		unit.normal_line_width = float(nap.get("line_width", unit.normal_line_width))
		unit.normal_splash_radius = float(nap.get("splash_radius", unit.normal_splash_radius))
	else:
		unit.attack_pattern = CombatEnums.AttackPattern.SINGLE
		unit.normal_primary_dmg_mult = 1.0
		unit.normal_secondary_dmg_mult = 0.0

	var ex: Dictionary = d.get("ex_skill", {}) if (d.get("ex_skill", null) is Dictionary) else {}
	if unit.ex_skill != null and not ex.is_empty():
		var sk: SkillData = unit.ex_skill
		sk.cost = float(ex.get("cost", sk.cost))
		sk.damage_multiplier = float(ex.get("damage_multiplier", sk.damage_multiplier))
		sk.heal_multiplier = float(ex.get("heal_multiplier", sk.heal_multiplier))
		sk.cast_range = float(ex.get("cast_range", sk.cast_range))
		sk.skill_reach = float(ex.get("skill_reach", sk.skill_reach))
		sk.effect_radius = float(ex.get("effect_radius", sk.effect_radius))
		sk.effect_angle_deg = float(ex.get("effect_angle_deg", sk.effect_angle_deg))
		sk.shield_max_hp_ratio = float(ex.get("shield_max_hp_ratio", sk.shield_max_hp_ratio))
		sk.shield_duration = float(ex.get("shield_duration", sk.shield_duration))
		sk.preparation_time = float(ex.get("preparation_time", sk.preparation_time))
		sk.recovery_time = float(ex.get("recovery_time", sk.recovery_time))
		if not sk.status_effects.is_empty() and sk.status_effects[0] != null:
			sk.status_effects[0].magnitude = float(ex.get("status_magnitude", sk.status_effects[0].magnitude))
			sk.status_effects[0].duration = float(ex.get("status_duration", sk.status_effects[0].duration))

	return { "ok": true, "unit": unit, "errors": [] }

## Loads all Custom Character JSON files from storage_dir into registry automatically.
func load_all_into_registry(registry: GameDataRegistry) -> Array[String]:
	_ensure_storage_dir()
	last_warnings.clear()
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
			last_warnings.append("Corrupt JSON in %s — skipped safely." % fname)
			continue
		var res := deserialize_to_unit(json.data as Dictionary, registry)
		if res.get("ok", false):
			registry.register_custom_character(res["unit"])
		else:
			var errs: Array = res.get("errors", [])
			last_warnings.append("%s: %s" % [fname, ", ".join(errs)])

	return last_warnings

## Creates a new Custom Character by duplicating an Original or Custom character and persisting it immediately.
func duplicate_character(source: UnitData, registry: GameDataRegistry, custom_name: String = "") -> Dictionary:
	if source == null:
		return { "ok": false, "error": "No source character selected." }
	var base_id := source.get_asset_character_id()
	if not registry.wildflowers_by_id.has(base_id):
		return { "ok": false, "error": "Base Character '%s' not found." % base_id }

	var copy: UnitData = source.clone_unit_data()
	copy.unit_id = _make_unique_config_id(base_id, registry)
	copy.base_character_id = base_id
	copy.is_custom_config = true
	copy.is_initial_party = false
	var clean_name := custom_name.strip_edges()
	copy.display_name = clean_name if not clean_name.is_empty() else ("%s — Custom" % source.display_name)

	var save_res := save_config(copy, registry)
	if not save_res.get("ok", false):
		return save_res
	return { "ok": true, "unit": copy, "path": save_res.get("path", "") }

## Saves an existing Custom Character Config to disk and updates registry. Never modifies Original Characters.
func save_config(unit: UnitData, registry: GameDataRegistry) -> Dictionary:
	if unit == null or not unit.is_custom_config or registry.is_original_character_id(unit.unit_id):
		return { "ok": false, "error": "Original Characters are Read-Only. Duplicate first to save a Custom Config." }
	var data := serialize_unit(unit)
	var errs := validate_config_dict(data, registry, false)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }

	_ensure_storage_dir()
	var path := _config_file_path(unit.unit_id)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return { "ok": false, "error": "Failed to write %s" % path }
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	registry.register_custom_character(unit)
	return { "ok": true, "unit": unit, "path": path, "data": data }

## Save As: writes the working configuration as a brand-new Custom Character ID.
func save_as_new(working_unit: UnitData, new_name: String, registry: GameDataRegistry) -> Dictionary:
	return duplicate_character(working_unit, registry, new_name)

## Reloads a Custom Character Config from disk, discarding unsaved edits.
func load_config_by_id(config_id: String, registry: GameDataRegistry) -> Dictionary:
	var path := _config_file_path(config_id)
	if not FileAccess.file_exists(path):
		return { "ok": false, "error": "Saved config file not found for '%s'." % config_id }
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return { "ok": false, "error": "Cannot read %s" % path }
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) != OK or not (json.data is Dictionary):
		return { "ok": false, "error": "Malformed JSON in %s" % path.get_file() }
	var res := deserialize_to_unit(json.data as Dictionary, registry)
	if not res.get("ok", false):
		return { "ok": false, "error": " | ".join(res.get("errors", [])) }
	var loaded: UnitData = res["unit"]
	registry.register_custom_character(loaded)
	return { "ok": true, "unit": loaded }

## Resets a Custom Character's combat/skill fields back to its Base Original Character (preserving ID & Name).
func reset_to_original(custom_unit: UnitData, registry: GameDataRegistry) -> bool:
	if custom_unit == null or not custom_unit.is_custom_config:
		return false
	var base_id := custom_unit.get_asset_character_id()
	if not registry.wildflowers_by_id.has(base_id):
		return false
	var orig: UnitData = registry.wildflowers_by_id[base_id]
	var fresh: UnitData = orig.clone_unit_data()
	custom_unit.unit_class = fresh.unit_class
	custom_unit.combat_position = fresh.combat_position
	custom_unit.attack_type = fresh.attack_type
	custom_unit.defense_type = fresh.defense_type
	custom_unit.max_hp = fresh.max_hp
	custom_unit.atk = fresh.atk
	custom_unit.attack_range = fresh.attack_range
	custom_unit.attack_speed = fresh.attack_speed
	custom_unit.move_speed = fresh.move_speed
	custom_unit.is_ranged_projectile = fresh.is_ranged_projectile
	custom_unit.projectile_speed = fresh.projectile_speed
	custom_unit.attack_windup_time = fresh.attack_windup_time
	custom_unit.attack_execution_time = fresh.attack_execution_time
	custom_unit.attack_recovery_time = fresh.attack_recovery_time
	custom_unit.weapon_type = fresh.weapon_type
	custom_unit.attack_pattern = fresh.attack_pattern
	custom_unit.normal_primary_dmg_mult = fresh.normal_primary_dmg_mult
	custom_unit.normal_secondary_dmg_mult = fresh.normal_secondary_dmg_mult
	custom_unit.normal_arc_angle_deg = fresh.normal_arc_angle_deg
	custom_unit.normal_arc_range = fresh.normal_arc_range
	custom_unit.normal_line_length = fresh.normal_line_length
	custom_unit.normal_line_width = fresh.normal_line_width
	custom_unit.normal_splash_radius = fresh.normal_splash_radius
	custom_unit.ex_skill = fresh.ex_skill
	return true

## Checks which saved Enemy Presets reference a given Custom Config ID (to warn user before Delete).
func find_referencing_enemy_presets(config_id: String, preset_manager: EnemyPresetManager) -> Array[String]:
	var refs: Array[String] = []
	if preset_manager == null or config_id.is_empty():
		return refs
	for p in preset_manager.list_presets():
		var found := false
		for m in p.get("members", []):
			if m is Dictionary and str((m as Dictionary).get("character_id", "")) == config_id:
				found = true
				break
		if not found:
			for s in p.get("supports", []):
				if s is Dictionary and str((s as Dictionary).get("character_id", "")) == config_id:
					found = true
					break
		if found:
			refs.append(str(p.get("preset_name", p.get("preset_id", "Preset"))))
	return refs

## Deletes a Custom Character Config from disk and unregisters it from registry.
func delete_config(config_id: String, registry: GameDataRegistry) -> bool:
	if config_id.is_empty() or registry.is_original_character_id(config_id):
		return false
	var path := _config_file_path(config_id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	registry.unregister_custom_character(config_id)
	return true

## Export Config: writes a portable JSON file (no asset binaries) and returns path + JSON text.
func export_config_json(unit: UnitData, registry: GameDataRegistry, export_path: String = "") -> Dictionary:
	if unit == null:
		return { "ok": false, "error": "No character selected to export." }
	var data := serialize_unit(unit)
	var errs := validate_config_dict(data, registry, true)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }
	_ensure_storage_dir()
	var target_path := export_path.strip_edges()
	if target_path.is_empty():
		target_path = storage_dir.path_join("exports/%s_export.json" % unit.unit_id)
	var json_text := JSON.stringify(data, "\t")
	var f := FileAccess.open(target_path, FileAccess.WRITE)
	if f == null:
		return { "ok": false, "error": "Cannot write export file: %s" % target_path }
	f.store_string(json_text)
	f.close()
	return { "ok": true, "path": target_path, "global_path": ProjectSettings.globalize_path(target_path), "json": json_text }

## Import Config: accepts either a file path OR raw JSON text, validates Schema & Base Character ID,
## guarantees Original Characters are NEVER overwritten, registers as a Custom Character, and persists it.
func import_config_json(path_or_json: String, registry: GameDataRegistry) -> Dictionary:
	var raw := path_or_json.strip_edges()
	if raw.is_empty():
		return { "ok": false, "error": "Provide a JSON file path or paste JSON content." }

	var json_text := raw
	if not raw.begins_with("{"):
		if not FileAccess.file_exists(raw):
			return { "ok": false, "error": "Import file not found: %s" % raw }
		var f := FileAccess.open(raw, FileAccess.READ)
		if f == null:
			return { "ok": false, "error": "Cannot open import file: %s" % raw }
		json_text = f.get_as_text()
		f.close()

	var json := JSON.new()
	if json.parse(json_text) != OK or not (json.data is Dictionary):
		return { "ok": false, "error": "Invalid JSON format (line %d)." % json.get_error_line() }

	var d: Dictionary = (json.data as Dictionary).duplicate(true)
	var base_id: String = str(d.get("base_character_id", "")).strip_edges()
	if base_id.is_empty() or not registry.wildflowers_by_id.has(base_id):
		return { "ok": false, "error": "Import rejected: unknown Base Character ID '%s'." % base_id }

	# Ensure imported config ALWAYS gets a safe unique Custom ID and NEVER overwrites an Original Character
	var cid: String = str(d.get("custom_config_id", "")).strip_edges()
	if cid.is_empty() or registry.is_original_character_id(cid) or registry.custom_by_id.has(cid):
		cid = _make_unique_config_id(base_id, registry)
	d["custom_config_id"] = cid
	d["config_type"] = "CUSTOM"

	var res := deserialize_to_unit(d, registry)
	if not res.get("ok", false):
		return { "ok": false, "error": " | ".join(res.get("errors", [])) }

	var imported_unit: UnitData = res["unit"]
	var save_res := save_config(imported_unit, registry)
	if not save_res.get("ok", false):
		return save_res
	return { "ok": true, "unit": imported_unit, "path": save_res.get("path", "") }
