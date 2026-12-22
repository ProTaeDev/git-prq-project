class_name EnemyConfigManager
extends RefCounted
## Persistent Custom Enemy Configuration Manager (T02-10 — Core Development Tool on develop-2D).
## - Stores Custom Enemy Configs as versioned JSON under `user://enemy_configs/`
## - Original Enemies are strictly Read-Only and can NEVER be overwritten or deleted
## - Supports Create, View, Edit, Duplicate, Rename, Save, Save As, Delete, Import JSON, Export JSON
## - Independent of Normal Attack Pattern Experiment (T02-09)

const SCHEMA_VERSION: int = 1
const DEFAULT_STORAGE_DIR: String = "user://enemy_configs"

var storage_dir: String = DEFAULT_STORAGE_DIR
var last_warnings: Array[String] = []

func _init(p_storage_dir: String = DEFAULT_STORAGE_DIR) -> void:
	storage_dir = p_storage_dir
	_ensure_storage_dir()

func _ensure_storage_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir.path_join("exports")))

func _config_file_path(enemy_id: String) -> String:
	var safe := enemy_id.strip_edges().replace("/", "_").replace("\\", "_").replace("..", "_")
	return storage_dir.path_join("%s.json" % safe)

func _make_unique_enemy_id(base_slug: String, registry: GameDataRegistry) -> String:
	var clean := ""
	for ch in base_slug.strip_edges().to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			clean += ch
		elif ch == " " or ch == "-":
			clean += "_"
	if clean.is_empty():
		clean = "custom_enemy"
	var idx := 1
	while true:
		var cand := "%s_%02d" % [clean, idx]
		if (
			not registry.is_original_enemy_id(cand)
			and not registry.is_original_character_id(cand)
			and not registry.custom_enemies_by_id.has(cand)
			and not FileAccess.file_exists(_config_file_path(cand))
		):
			return cand
		idx += 1
	return "%s_%d" % [clean, Time.get_unix_time_from_system()]

## Returns sensible initial defaults per Enemy Tier (categorization defaults only — never forces stats!).
static func apply_tier_defaults(u: UnitData, tier: CombatEnums.EnemyTier) -> void:
	if u == null:
		return
	u.enemy_tier = tier
	match tier:
		CombatEnums.EnemyTier.SMALL:
			u.unit_class = CombatEnums.UnitClass.FIGHTER
			u.visual_scale = 0.56
			u.collision_radius_px = 18.0
			u.max_hp = 240.0
			u.atk = 20.0
			u.attack_range = 0.85
			u.attack_speed = 0.90
			u.move_speed = 1.90
			if u.visual_shape_id.is_empty():
				u.visual_shape_id = "slime_green"
		CombatEnums.EnemyTier.MEDIUM:
			u.unit_class = CombatEnums.UnitClass.FIGHTER
			u.visual_scale = 1.00
			u.collision_radius_px = 38.0
			u.max_hp = 1200.0
			u.atk = 80.0
			u.attack_range = 1.15
			u.attack_speed = 0.85
			u.move_speed = 1.65
			if u.visual_shape_id.is_empty():
				u.visual_shape_id = "orc"
		CombatEnums.EnemyTier.BOSS:
			u.unit_class = CombatEnums.UnitClass.BOSS
			u.visual_scale = 1.55
			u.collision_radius_px = 58.0
			u.max_hp = 5400.0
			u.atk = 125.0
			u.attack_range = 1.45
			u.attack_speed = 0.70
			u.move_speed = 1.25
			if u.visual_shape_id.is_empty():
				u.visual_shape_id = "slime_boss"

func serialize_enemy(u: UnitData) -> Dictionary:
	var interval: float = 1.0 / maxf(0.05, u.attack_speed)
	var b_skills: Array[Dictionary] = []
	for bs in u.boss_skills:
		if bs != null:
			b_skills.append(bs.to_dict())
	return {
		"schema_version": SCHEMA_VERSION,
		"config_type": "CUSTOM" if u.is_custom_config else "ORIGINAL",
		"enemy_id": u.unit_id,
		"base_enemy_id": u.get_asset_character_id(),
		"display_name": u.display_name.strip_edges(),
		"enemy_tier": int(u.enemy_tier),
		"updated_at": Time.get_datetime_string_from_system(),
		"visual": {
			"visual_shape_id": u.visual_shape_id,
			"sprite_frames_dir": u.sprite_frames_dir,
			"visual_scale": u.visual_scale,
			"collision_radius_px": u.collision_radius_px if u.collision_radius_px > 0.0 else 38.0,
			"primary_color": u.primary_color.to_html(false),
			"secondary_color": u.secondary_color.to_html(false),
		},
		"combat_stats": {
			"max_hp": u.max_hp,
			"atk": u.atk,
			"attack_range": u.attack_range,
			"attack_interval": interval,
			"attack_speed": u.attack_speed,
			"move_speed": u.move_speed,
			"is_ranged_projectile": u.is_ranged_projectile,
			"projectile_speed": u.projectile_speed,
			"attack_windup_time": u.attack_windup_time,
			"attack_execution_time": u.attack_execution_time,
			"attack_recovery_time": u.attack_recovery_time,
		},
		"combat_attributes": {
			"unit_class": int(u.unit_class),
			"combat_position": int(u.combat_position),
			"attack_type": int(u.attack_type),
			"defense_type": int(u.defense_type),
			"target_behavior": u.target_behavior,
		},
		"boss_skills": b_skills,
	}

func validate_enemy_dict(d: Dictionary, registry: GameDataRegistry, allow_original_id: bool = false) -> Array[String]:
	var errs: Array[String] = []
	var eid: String = str(d.get("enemy_id", "")).strip_edges()
	if eid.is_empty():
		errs.append("Missing enemy_id.")
	elif not allow_original_id and (registry.is_original_enemy_id(eid) or registry.is_original_character_id(eid)):
		errs.append("Enemy ID '%s' cannot overwrite an Original unit." % eid)

	if str(d.get("display_name", "")).strip_edges().is_empty():
		errs.append("Display Name cannot be empty.")

	var vis_v = d.get("visual", null)
	if vis_v is Dictionary:
		var vis: Dictionary = vis_v
		if float(vis.get("visual_scale", 1.0)) <= 0.1 or float(vis.get("visual_scale", 1.0)) > 5.0:
			errs.append("Visual Scale must be between 0.1 and 5.0.")
		if float(vis.get("collision_radius_px", 38.0)) < 6.0 or float(vis.get("collision_radius_px", 38.0)) > 160.0:
			errs.append("Collision Radius must be between 6 and 160 px.")

	var st_v = d.get("combat_stats", null)
	if not (st_v is Dictionary):
		errs.append("Missing combat_stats section.")
	else:
		var st: Dictionary = st_v
		if float(st.get("max_hp", 0.0)) <= 0.0:
			errs.append("Max HP must be > 0.")
		if float(st.get("atk", -1.0)) < 0.0:
			errs.append("ATK must be >= 0.")
		if float(st.get("attack_range", 0.0)) <= 0.0:
			errs.append("Attack Range must be > 0.")
		var interval: float = float(st.get("attack_interval", 1.0 / maxf(0.05, float(st.get("attack_speed", 1.0)))))
		if interval <= 0.05:
			errs.append("Attack Interval must be > 0.05s.")
		if float(st.get("move_speed", -1.0)) < 0.0:
			errs.append("Movement Speed must be >= 0.")

	return errs

func deserialize_to_enemy(d: Dictionary, registry: GameDataRegistry) -> Dictionary:
	var errs := validate_enemy_dict(d, registry, false)
	if not errs.is_empty():
		return { "ok": false, "errors": errs }

	var u := UnitData.new()
	u.unit_id = str(d["enemy_id"]).strip_edges()
	u.base_character_id = str(d.get("base_enemy_id", u.unit_id)).strip_edges()
	u.is_custom_config = true
	u.faction = CombatEnums.Faction.ENEMY
	u.unit_type = CombatEnums.UnitType.COMBAT
	u.display_name = str(d["display_name"]).strip_edges()
	u.enemy_tier = int(d.get("enemy_tier", int(CombatEnums.EnemyTier.MEDIUM))) as CombatEnums.EnemyTier

	var vis: Dictionary = d.get("visual", {}) if (d.get("visual", null) is Dictionary) else {}
	u.visual_shape_id = str(vis.get("visual_shape_id", ""))
	u.sprite_frames_dir = str(vis.get("sprite_frames_dir", ""))
	u.visual_scale = float(vis.get("visual_scale", 1.0))
	u.collision_radius_px = float(vis.get("collision_radius_px", 38.0))
	if vis.has("primary_color"):
		u.primary_color = Color.html(str(vis["primary_color"]))
	if vis.has("secondary_color"):
		u.secondary_color = Color.html(str(vis["secondary_color"]))

	var st: Dictionary = d.get("combat_stats", {})
	u.max_hp = float(st.get("max_hp", 1000.0))
	u.atk = float(st.get("atk", 70.0))
	u.attack_range = float(st.get("attack_range", 1.15))
	if st.has("attack_interval") and float(st["attack_interval"]) > 0.05:
		u.attack_speed = 1.0 / float(st["attack_interval"])
	else:
		u.attack_speed = maxf(0.1, float(st.get("attack_speed", 0.9)))
	u.move_speed = float(st.get("move_speed", 1.65))
	u.is_ranged_projectile = bool(st.get("is_ranged_projectile", false))
	u.projectile_speed = float(st.get("projectile_speed", 9.5))
	u.attack_windup_time = float(st.get("attack_windup_time", 0.28))
	u.attack_execution_time = float(st.get("attack_execution_time", 0.10))
	u.attack_recovery_time = float(st.get("attack_recovery_time", 0.26))

	var attr: Dictionary = d.get("combat_attributes", {}) if (d.get("combat_attributes", null) is Dictionary) else {}
	u.unit_class = int(attr.get("unit_class", int(CombatEnums.UnitClass.FIGHTER))) as CombatEnums.UnitClass
	u.combat_position = int(attr.get("combat_position", int(CombatEnums.CombatPosition.FRONT))) as CombatEnums.CombatPosition
	u.attack_type = int(attr.get("attack_type", int(CombatEnums.AttackType.NONE))) as CombatEnums.AttackType
	u.defense_type = int(attr.get("defense_type", int(CombatEnums.DefenseType.LIGHT))) as CombatEnums.DefenseType
	u.target_behavior = str(attr.get("target_behavior", "NEAREST"))

	var bs_arr: Array[BossSkillData] = []
	var raw_bs = d.get("boss_skills", [])
	if raw_bs is Array:
		for item in raw_bs:
			if item is Dictionary:
				bs_arr.append(BossSkillData.from_dict(item as Dictionary))
	u.boss_skills = bs_arr

	return { "ok": true, "enemy": u, "errors": [] }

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
		var res := deserialize_to_enemy(json.data as Dictionary, registry)
		if res.get("ok", false):
			registry.register_custom_enemy(res["enemy"])
		else:
			var errs: Array = res.get("errors", [])
			last_warnings.append("%s: %s" % [fname, ", ".join(errs)])

	return last_warnings

func create_new_enemy(display_name: String, tier: CombatEnums.EnemyTier, registry: GameDataRegistry) -> Dictionary:
	var clean_name := display_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "New %s Enemy" % CombatEnums.enemy_tier_name(tier)
	var u := UnitData.new()
	u.unit_id = _make_unique_enemy_id(clean_name, registry)
	u.base_character_id = u.unit_id
	u.is_custom_config = true
	u.faction = CombatEnums.Faction.ENEMY
	u.unit_type = CombatEnums.UnitType.COMBAT
	u.display_name = clean_name
	u.primary_color = CombatEnums.enemy_tier_color(tier)
	u.secondary_color = Color("#2C2836")
	u.attack_type = CombatEnums.AttackType.NONE
	u.defense_type = CombatEnums.DefenseType.LIGHT
	apply_tier_defaults(u, tier)
	return save_enemy(u, registry)

func duplicate_enemy(source: UnitData, registry: GameDataRegistry, custom_name: String = "") -> Dictionary:
	if source == null:
		return { "ok": false, "error": "No source enemy selected." }
	var copy: UnitData = source.clone_unit_data()
	copy.unit_id = _make_unique_enemy_id(source.unit_id, registry)
	copy.base_character_id = source.get_asset_character_id()
	copy.is_custom_config = true
	copy.faction = CombatEnums.Faction.ENEMY
	var clean_name := custom_name.strip_edges()
	copy.display_name = clean_name if not clean_name.is_empty() else ("%s — Custom" % source.display_name)
	return save_enemy(copy, registry)

func save_enemy(unit: UnitData, registry: GameDataRegistry) -> Dictionary:
	if unit == null or not unit.is_custom_config or registry.is_original_enemy_id(unit.unit_id) or registry.is_original_character_id(unit.unit_id):
		return { "ok": false, "error": "Original Enemies are Read-Only. Click Duplicate or Create Enemy first." }
	var data := serialize_enemy(unit)
	var errs := validate_enemy_dict(data, registry, false)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }

	_ensure_storage_dir()
	var path := _config_file_path(unit.unit_id)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return { "ok": false, "error": "Failed to write %s" % path }
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	registry.register_custom_enemy(unit)
	return { "ok": true, "enemy": unit, "path": path, "data": data }

func save_as_new(working_unit: UnitData, new_name: String, registry: GameDataRegistry) -> Dictionary:
	return duplicate_enemy(working_unit, registry, new_name)

func rename_enemy(enemy_id: String, new_name: String, registry: GameDataRegistry) -> Dictionary:
	var target: UnitData = registry.custom_enemies_by_id.get(enemy_id, null)
	if target == null:
		return { "ok": false, "error": "Custom Enemy '%s' not found (Originals are Read-Only)." % enemy_id }
	var clean := new_name.strip_edges()
	if clean.is_empty():
		return { "ok": false, "error": "Display Name cannot be empty." }
	target.display_name = clean
	return save_enemy(target, registry)

func load_enemy_by_id(enemy_id: String, registry: GameDataRegistry) -> Dictionary:
	var path := _config_file_path(enemy_id)
	if not FileAccess.file_exists(path):
		return { "ok": false, "error": "Saved file not found for '%s'." % enemy_id }
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return { "ok": false, "error": "Cannot read %s" % path }
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) != OK or not (json.data is Dictionary):
		return { "ok": false, "error": "Malformed JSON in %s" % path.get_file() }
	var res := deserialize_to_enemy(json.data as Dictionary, registry)
	if not res.get("ok", false):
		return { "ok": false, "error": " | ".join(res.get("errors", [])) }
	var loaded: UnitData = res["enemy"]
	registry.register_custom_enemy(loaded)
	return { "ok": true, "enemy": loaded }

## Checks if any Enemy Sets reference this Enemy ID (hook for T02-11 EnemySetManager).
func find_referencing_enemy_sets(enemy_id: String, enemy_set_manager: Object) -> Array[String]:
	if enemy_set_manager != null and enemy_set_manager.has_method("find_sets_referencing_enemy"):
		return enemy_set_manager.call("find_sets_referencing_enemy", enemy_id)
	return []

func delete_enemy(enemy_id: String, registry: GameDataRegistry) -> bool:
	if enemy_id.is_empty() or registry.is_original_enemy_id(enemy_id) or registry.is_original_character_id(enemy_id):
		return false
	var path := _config_file_path(enemy_id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	registry.unregister_custom_enemy(enemy_id)
	return true

func export_enemy_json(unit: UnitData, registry: GameDataRegistry, export_path: String = "") -> Dictionary:
	if unit == null:
		return { "ok": false, "error": "No enemy selected to export." }
	var data := serialize_enemy(unit)
	var errs := validate_enemy_dict(data, registry, true)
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

func import_enemy_json(path_or_json: String, registry: GameDataRegistry) -> Dictionary:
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
	var eid: String = str(d.get("enemy_id", "")).strip_edges()
	if eid.is_empty() or registry.is_original_enemy_id(eid) or registry.is_original_character_id(eid) or registry.custom_enemies_by_id.has(eid):
		eid = _make_unique_enemy_id(eid if not eid.is_empty() else str(d.get("display_name", "imported_enemy")), registry)
	d["enemy_id"] = eid
	d["config_type"] = "CUSTOM"

	var res := deserialize_to_enemy(d, registry)
	if not res.get("ok", false):
		return { "ok": false, "error": " | ".join(res.get("errors", [])) }

	var imported: UnitData = res["enemy"]
	return save_enemy(imported, registry)
