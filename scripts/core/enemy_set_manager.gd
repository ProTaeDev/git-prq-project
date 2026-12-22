class_name EnemySetManager
extends RefCounted
## Persistent Enemy Set Library & Spatial Spawn Planner (T02-11 — Core Development Tool on develop-2D).
## - Stores reusable Enemy Sets under `user://enemy_sets/` (schema v1)
## - References Enemy IDs from GameDataRegistry (NEVER duplicates Enemy Stats!)
## - Supports unlimited enemy quantities (5 / 10 / 20 / 30 / Custom) without altering Competitive AI 6-slot rules
## - Supports 6 Spawn Formations: Clustered, Linear, Spread, Center, Random, Manual
## - Provides built-in initial sets: Slime Swarm (15), Mixed Encounter (10), Giant Slime Guard (7)

const SCHEMA_VERSION: int = 1
const DEFAULT_STORAGE_DIR: String = "user://enemy_sets"
const SPAWN_ZONES: Array[String] = ["FRONT", "MIDDLE", "BACK", "FULL_RIGHT", "TOP_FLANK", "BOT_FLANK"]

var storage_dir: String = DEFAULT_STORAGE_DIR
var builtin_sets: Array[Dictionary] = []
var builtin_by_id: Dictionary = {}
var custom_sets: Array[Dictionary] = []
var custom_by_id: Dictionary = {}
var last_warnings: Array[String] = []

func _init(p_storage_dir: String = DEFAULT_STORAGE_DIR) -> void:
	storage_dir = p_storage_dir
	_ensure_storage_dir()
	_build_builtin_sets()

func _ensure_storage_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir.path_join("exports")))

func _set_file_path(set_id: String) -> String:
	var safe := set_id.strip_edges().replace("/", "_").replace("\\", "_").replace("..", "_")
	return storage_dir.path_join("%s.json" % safe)

func _build_builtin_sets() -> void:
	builtin_sets.clear()
	builtin_by_id.clear()

	# 1) Enemy Set — Slime Swarm (Green Slime x10 + Blue Slime x5 = 15)
	_register_builtin({
		"schema_version": SCHEMA_VERSION,
		"config_type": "ORIGINAL",
		"set_id": "set_slime_swarm",
		"display_name": "Slime Swarm",
		"description": "10x Green Slime + 5x Blue Slime (Total 15) — Swarm combat test.",
		"entries": [
			make_entry("green_slime", 10, CombatEnums.SpawnFormation.CLUSTERED, "FRONT", 42.0),
			make_entry("blue_slime", 5, CombatEnums.SpawnFormation.CLUSTERED, "MIDDLE", 44.0),
		],
	})

	# 2) Enemy Set — Mixed Encounter (Green Slime x8 + Orc x2 = 10)
	_register_builtin({
		"schema_version": SCHEMA_VERSION,
		"config_type": "ORIGINAL",
		"set_id": "set_mixed_encounter",
		"display_name": "Mixed Encounter",
		"description": "8x Green Slime + 2x Orc (Total 10) — Mixed Small + Medium encounter.",
		"entries": [
			make_entry("green_slime", 8, CombatEnums.SpawnFormation.CLUSTERED, "FRONT", 44.0),
			make_entry("orc", 2, CombatEnums.SpawnFormation.SPREAD, "MIDDLE", 76.0),
		],
	})

	# 3) Enemy Set — Giant Slime Guard (Giant Slime x1 + Green Slime x6 = 7)
	_register_builtin({
		"schema_version": SCHEMA_VERSION,
		"config_type": "ORIGINAL",
		"set_id": "set_giant_slime_guard",
		"display_name": "Giant Slime Guard",
		"description": "1x Giant Slime (Boss) + 6x Green Slime (Total 7) — Boss + Minion guard encounter.",
		"entries": [
			make_entry("giant_slime", 1, CombatEnums.SpawnFormation.CENTER, "MIDDLE", 64.0),
			make_entry("green_slime", 6, CombatEnums.SpawnFormation.SPREAD, "FRONT", 46.0),
		],
	})

	# 4) Enemy Set — Golden Giant Slime Target (T03-04 Money Farm Time Attack DPS Dummy)
	_register_builtin({
		"schema_version": SCHEMA_VERSION,
		"config_type": "ORIGINAL",
		"set_id": "set_golden_slime_target",
		"display_name": "Golden Giant Slime Target",
		"description": "1x Golden Giant Slime (Boss) — Time Attack burst & damage optimization target.",
		"entries": [
			make_entry("golden_giant_slime", 1, CombatEnums.SpawnFormation.CENTER, "MIDDLE", 64.0),
		],
	})

func _register_builtin(d: Dictionary) -> void:
	var sid := str(d["set_id"])
	builtin_sets.append(d)
	builtin_by_id[sid] = d

static func make_entry(
	enemy_id: String,
	quantity: int = 5,
	formation: CombatEnums.SpawnFormation = CombatEnums.SpawnFormation.CLUSTERED,
	spawn_zone: String = "FRONT",
	spacing_px: float = 44.0,
	manual_x: float = 240.0,
	manual_y: float = 400.0
) -> Dictionary:
	return {
		"enemy_id": enemy_id,
		"quantity": maxi(1, quantity),
		"formation": int(formation),
		"spawn_zone": spawn_zone,
		"spacing_px": maxf(16.0, spacing_px),
		"manual_x": manual_x,
		"manual_y": manual_y,
	}

func is_builtin_set_id(set_id: String) -> bool:
	return builtin_by_id.has(set_id)

func get_all_sets() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for b in builtin_sets:
		all.append(b.duplicate(true))
	for c in custom_sets:
		all.append(c.duplicate(true))
	return all

func get_set_by_id(set_id: String) -> Dictionary:
	if builtin_by_id.has(set_id):
		return (builtin_by_id[set_id] as Dictionary).duplicate(true)
	if custom_by_id.has(set_id):
		return (custom_by_id[set_id] as Dictionary).duplicate(true)
	return {}

func _make_unique_set_id(base_name: String) -> String:
	var clean := ""
	for ch in base_name.strip_edges().to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			clean += ch
		elif ch == " " or ch == "-":
			clean += "_"
	if clean.is_empty():
		clean = "enemy_set"
	var idx := 1
	while true:
		var cand := "%s_%02d" % [clean, idx]
		if not builtin_by_id.has(cand) and not custom_by_id.has(cand) and not FileAccess.file_exists(_set_file_path(cand)):
			return cand
		idx += 1
	return "%s_%d" % [clean, Time.get_unix_time_from_system()]

## Validates an Enemy Set against the live Enemy Registry.
## Blocks starting battle if any referenced Enemy ID cannot be resolved!
func validate_set(set_dict: Dictionary, registry: GameDataRegistry, allow_builtin_id: bool = true) -> Array[String]:
	var errs: Array[String] = []
	var sid: String = str(set_dict.get("set_id", "")).strip_edges()
	if sid.is_empty():
		errs.append("Missing set_id.")
	elif not allow_builtin_id and is_builtin_set_id(sid):
		errs.append("Built-in Enemy Set '%s' is Read-Only. Duplicate to customize." % sid)

	if str(set_dict.get("display_name", "")).strip_edges().is_empty():
		errs.append("Display Name cannot be empty.")

	var entries_v = set_dict.get("entries", null)
	if not (entries_v is Array) or (entries_v as Array).is_empty():
		errs.append("Enemy Set must contain at least 1 Enemy Entry.")
		return errs

	for idx in range((entries_v as Array).size()):
		var ev = (entries_v as Array)[idx]
		if not (ev is Dictionary):
			errs.append("Entry #%d is malformed." % (idx + 1))
			continue
		var e: Dictionary = ev
		var eid: String = str(e.get("enemy_id", "")).strip_edges()
		if eid.is_empty():
			errs.append("Entry #%d is missing enemy_id." % (idx + 1))
		elif registry != null and registry.find_enemy_by_id(eid) == null:
			errs.append("Entry #%d: Unresolved Enemy ID '%s'." % [idx + 1, eid])
		if int(e.get("quantity", 0)) < 1:
			errs.append("Entry #%d: Quantity must be >= 1." % (idx + 1))
		if float(e.get("spacing_px", 44.0)) < 12.0:
			errs.append("Entry #%d: Spacing must be >= 12 px." % (idx + 1))

	return errs

## Computes total enemy count & Tier breakdown (Small / Medium / Boss) using live Enemy Registry.
func get_set_summary(set_dict: Dictionary, registry: GameDataRegistry) -> Dictionary:
	var total: int = 0
	var small: int = 0
	var medium: int = 0
	var boss: int = 0
	var errs := validate_set(set_dict, registry, true)
	var entries: Array = set_dict.get("entries", []) if (set_dict.get("entries", null) is Array) else []
	for ev in entries:
		if not (ev is Dictionary):
			continue
		var e: Dictionary = ev
		var qty: int = maxi(0, int(e.get("quantity", 0)))
		total += qty
		var tpl: UnitData = registry.find_enemy_by_id(str(e.get("enemy_id", ""))) if registry != null else null
		if tpl != null:
			match tpl.enemy_tier:
				CombatEnums.EnemyTier.SMALL: small += qty
				CombatEnums.EnemyTier.MEDIUM: medium += qty
				CombatEnums.EnemyTier.BOSS: boss += qty
	return {
		"total": total,
		"small": small,
		"medium": medium,
		"boss": boss,
		"valid": errs.is_empty(),
		"errors": errs,
	}

## Returns bounding Rect2 on the 2D battlefield for a named Spawn Zone.
## Optionally scopes enemy spawn zones inside a specific Continuous Battle Block [block_min_x, block_max_x].
static func get_spawn_zone_rect(zone: String, config: BattleConfig, block_min_x: float = -INF, block_max_x: float = INF) -> Rect2:
	var has_block: bool = is_finite(block_min_x) and is_finite(block_max_x) and block_max_x > block_min_x + 120.0
	var min_x: float = lerpf(block_min_x, block_max_x, 0.48) if has_block else 85.0
	var max_x: float = (block_max_x - 24.0) if has_block else ((config.arena_max_x - 24.0) if config != null else 516.0)
	var min_y: float = (config.arena_min_y + 24.0) if config != null else 284.0
	var max_y: float = (config.arena_max_y - 24.0) if config != null else 516.0
	var mid_y: float = (min_y + max_y) * 0.5
	var span_x: float = maxf(180.0, max_x - min_x)
	var third_x: float = span_x / 3.0
	match zone.to_upper():
		"FRONT":
			return Rect2(min_x, min_y, third_x, max_y - min_y)
		"MIDDLE":
			return Rect2(min_x + third_x, min_y, third_x, max_y - min_y)
		"BACK":
			return Rect2(min_x + third_x * 2.0, min_y, maxf(80.0, max_x - (min_x + third_x * 2.0)), max_y - min_y)
		"TOP_FLANK":
			return Rect2(min_x + 24.0, min_y, maxf(80.0, max_x - (min_x + 24.0)), (mid_y - min_y) + 20.0)
		"BOT_FLANK":
			return Rect2(min_x + 24.0, mid_y - 20.0, maxf(80.0, max_x - (min_x + 24.0)), (max_y - mid_y) + 20.0)
		_: # FULL_RIGHT
			return Rect2(min_x, min_y, span_x, max_y - min_y)

## Resolves an Enemy Set into a deterministic spawn plan using LIVE Enemy Registry data.
## Supports optional Continuous Battle Block bounds [block_min_x, block_max_x] for T03-02+.
func resolve_spawn_plan(
	set_dict: Dictionary,
	registry: GameDataRegistry,
	config: BattleConfig,
	seed_val: int = 202611,
	block_min_x: float = -INF,
	block_max_x: float = INF
) -> Dictionary:
	var errs := validate_set(set_dict, registry, true)
	if not errs.is_empty():
		return { "ok": false, "errors": errs, "spawns": [] }

	var has_block: bool = is_finite(block_min_x) and is_finite(block_max_x) and block_max_x > block_min_x + 120.0
	var spawns: Array[Dictionary] = []
	var occupied: Array[Dictionary] = [] ## { "pos": Vector2, "radius": float }
	var arena_min_x: float = (block_min_x + 22.0) if has_block else ((config.arena_min_x + 22.0) if config != null else -518.0)
	var arena_max_x: float = (block_max_x - 22.0) if has_block else ((config.arena_max_x - 22.0) if config != null else 518.0)
	var arena_min_y: float = (config.arena_min_y + 22.0) if config != null else 282.0
	var arena_max_y: float = (config.arena_max_y - 22.0) if config != null else 518.0

	var entries: Array = set_dict.get("entries", [])
	for e_idx in range(entries.size()):
		var entry: Dictionary = entries[e_idx]
		var eid: String = str(entry["enemy_id"])
		var tpl: UnitData = registry.find_enemy_by_id(eid)
		var qty: int = maxi(1, int(entry.get("quantity", 1)))
		var form: CombatEnums.SpawnFormation = int(entry.get("formation", int(CombatEnums.SpawnFormation.CLUSTERED))) as CombatEnums.SpawnFormation
		var zone: String = str(entry.get("spawn_zone", "FRONT"))
		var radius: float = tpl.get_collision_radius(config)
		var spacing: float = maxf(float(entry.get("spacing_px", 44.0)), radius * 1.65)
		var rect: Rect2 = get_spawn_zone_rect(zone, config, block_min_x, block_max_x)
		var raw_mx: float = float(entry.get("manual_x", rect.get_center().x))
		if has_block:
			raw_mx = block_min_x + clampf(raw_mx + 540.0, 200.0, (block_max_x - block_min_x) - 40.0)
		var raw_positions: Array[Vector2] = _compute_entry_positions(
			qty, form, rect, spacing,
			raw_mx,
			float(entry.get("manual_y", rect.get_center().y)),
			seed_val + e_idx * 97
		)

		for i in range(raw_positions.size()):
			var pos: Vector2 = _deoverlap_and_clamp(raw_positions[i], radius, occupied, arena_min_x, arena_max_x, arena_min_y, arena_max_y)
			occupied.append({ "pos": pos, "radius": radius })
			var cloned: UnitData = tpl.clone_unit_data()
			cloned.faction = CombatEnums.Faction.ENEMY
			if qty > 1:
				cloned.display_name = "%s #%d" % [tpl.display_name, i + 1]
			spawns.append({
				"unit_data": cloned,
				"enemy_id": eid,
				"pos": pos,
				"tier": tpl.enemy_tier,
				"radius": radius,
				"color": tpl.primary_color,
				"entry_index": e_idx,
			})

	return { "ok": true, "errors": [], "spawns": spawns }

func _compute_entry_positions(
	qty: int,
	form: CombatEnums.SpawnFormation,
	rect: Rect2,
	spacing: float,
	manual_x: float,
	manual_y: float,
	seed_val: int
) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	var cx: float = rect.get_center().x
	var cy: float = rect.get_center().y
	var step_x: float = spacing
	var step_y: float = maxf(24.0, spacing * 0.65)

	match form:
		CombatEnums.SpawnFormation.CLUSTERED:
			var rows: int = clampi(int(ceil(sqrt(float(qty)))), 1, 7)
			var cols: int = int(ceil(float(qty) / float(rows)))
			var sx: float = cx - float(cols - 1) * step_x * 0.5
			var sy: float = cy - float(rows - 1) * step_y * 0.5
			for i in range(qty):
				var r: int = i % rows
				var c: int = i / rows
				var stag: float = step_x * 0.35 if (r % 2 == 1) else 0.0
				pts.append(Vector2(sx + float(c) * step_x + stag, sy + float(r) * step_y))

		CombatEnums.SpawnFormation.LINEAR:
			var per_file: int = mini(qty, 10)
			var files: int = int(ceil(float(qty) / float(per_file)))
			var sx: float = rect.position.x + 16.0
			var span_x: float = maxf(step_x, (rect.size.x + 140.0) / maxf(1.0, float(per_file - 1)))
			var eff_step: float = minf(step_x, span_x)
			for i in range(qty):
				var f_idx: int = i / per_file
				var c_idx: int = i % per_file
				var y_off: float = (float(f_idx) - float(files - 1) * 0.5) * step_y
				pts.append(Vector2(sx + float(c_idx) * eff_step, cy + y_off))

		CombatEnums.SpawnFormation.SPREAD:
			var lanes: int = clampi(int(ceil(sqrt(float(qty) * 1.4))), 2, 8)
			var cols: int = int(ceil(float(qty) / float(lanes)))
			for i in range(qty):
				var lane: int = i % lanes
				var col: int = i / lanes
				var ty: float = float(lane) / maxf(1.0, float(lanes - 1)) if lanes > 1 else 0.5
				var tx: float = float(col) / maxf(1.0, float(cols - 1)) if cols > 1 else 0.5
				pts.append(Vector2(lerpf(rect.position.x + 10.0, rect.end.x - 10.0, tx), lerpf(rect.position.y + 8.0, rect.end.y - 8.0, ty)))

		CombatEnums.SpawnFormation.CENTER:
			if qty == 1:
				pts.append(Vector2(cx, cy))
			else:
				pts.append(Vector2(cx, cy))
				for i in range(1, qty):
					var ring: int = 1 + (i - 1) / 6
					var ang: float = float((i - 1) % 6) / 6.0 * TAU
					pts.append(Vector2(cx + cos(ang) * step_x * float(ring), cy + sin(ang) * step_y * float(ring)))

		CombatEnums.SpawnFormation.RANDOM:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_val
			for i in range(qty):
				pts.append(Vector2(
					rng.randf_range(rect.position.x + 10.0, rect.end.x - 10.0),
					rng.randf_range(rect.position.y + 10.0, rect.end.y - 10.0)
				))

		CombatEnums.SpawnFormation.MANUAL:
			var cols: int = maxi(1, int(ceil(sqrt(float(qty)))))
			for i in range(qty):
				var r: int = i / cols
				var c: int = i % cols
				pts.append(Vector2(manual_x + float(c) * step_x, manual_y + float(r) * step_y))

	return pts

func _deoverlap_and_clamp(
	raw: Vector2,
	radius: float,
	occupied: Array[Dictionary],
	min_x: float,
	max_x: float,
	min_y: float,
	max_y: float
) -> Vector2:
	var p := Vector2(clampf(raw.x, min_x, max_x), clampf(raw.y, min_y, max_y))
	for _iter in range(6):
		var pushed := false
		for occ in occupied:
			var op: Vector2 = occ["pos"]
			var min_d: float = (radius + float(occ["radius"])) * 0.92
			var diff: Vector2 = p - op
			var d: float = diff.length()
			if d < min_d:
				if d < 0.5:
					diff = Vector2(0.0, 1.0 if (occupied.size() % 2 == 0) else -1.0)
					d = 1.0
				p += (diff / d) * (min_d - d + 1.5)
				p.x = clampf(p.x, min_x, max_x)
				p.y = clampf(p.y, min_y, max_y)
				pushed = true
		if not pushed:
			break
	return p

## Loads all Custom Enemy Sets from `user://enemy_sets/` safely.
func load_all() -> Array[String]:
	_ensure_storage_dir()
	last_warnings.clear()
	custom_sets.clear()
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
			last_warnings.append("Corrupt Enemy Set JSON in %s — skipped safely." % fname)
			continue
		var d: Dictionary = (json.data as Dictionary).duplicate(true)
		var sid: String = str(d.get("set_id", "")).strip_edges()
		if sid.is_empty() or is_builtin_set_id(sid):
			last_warnings.append("Invalid or conflicting set_id in %s — skipped." % fname)
			continue
		d["config_type"] = "CUSTOM"
		_register_custom_in_memory(d)
	return last_warnings

func _register_custom_in_memory(d: Dictionary) -> void:
	var sid := str(d["set_id"])
	if custom_by_id.has(sid):
		for i in range(custom_sets.size()):
			if str(custom_sets[i]["set_id"]) == sid:
				custom_sets[i] = d
				break
	else:
		custom_sets.append(d)
	custom_by_id[sid] = d

func create_new_set(display_name: String, registry: GameDataRegistry) -> Dictionary:
	var clean := display_name.strip_edges()
	if clean.is_empty():
		clean = "New Enemy Set"
	var default_eid := "green_slime"
	if registry != null and registry.find_enemy_by_id(default_eid) == null:
		var all := registry.get_all_enemies()
		if not all.is_empty():
			default_eid = all[0].unit_id
	var d := {
		"schema_version": SCHEMA_VERSION,
		"config_type": "CUSTOM",
		"set_id": _make_unique_set_id(clean),
		"display_name": clean,
		"description": "",
		"updated_at": Time.get_datetime_string_from_system(),
		"entries": [
			make_entry(default_eid, 5, CombatEnums.SpawnFormation.CLUSTERED, "FRONT", 44.0),
		],
	}
	return save_set(d, registry)

func duplicate_set(source_dict: Dictionary, registry: GameDataRegistry, new_name: String = "") -> Dictionary:
	if source_dict.is_empty():
		return { "ok": false, "error": "No source Enemy Set selected." }
	var copy: Dictionary = source_dict.duplicate(true)
	var clean_name := new_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "%s — Custom" % str(source_dict.get("display_name", "Enemy Set"))
	copy["set_id"] = _make_unique_set_id(clean_name)
	copy["display_name"] = clean_name
	copy["config_type"] = "CUSTOM"
	copy["schema_version"] = SCHEMA_VERSION
	return save_set(copy, registry)

func save_set(set_dict: Dictionary, registry: GameDataRegistry) -> Dictionary:
	var errs := validate_set(set_dict, registry, false)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }
	var data: Dictionary = set_dict.duplicate(true)
	data["schema_version"] = SCHEMA_VERSION
	data["config_type"] = "CUSTOM"
	data["updated_at"] = Time.get_datetime_string_from_system()
	_ensure_storage_dir()
	var path := _set_file_path(str(data["set_id"]))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return { "ok": false, "error": "Cannot write %s" % path }
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	_register_custom_in_memory(data)
	return { "ok": true, "set": data.duplicate(true), "path": path }

func rename_set(set_id: String, new_name: String, registry: GameDataRegistry) -> Dictionary:
	if is_builtin_set_id(set_id) or not custom_by_id.has(set_id):
		return { "ok": false, "error": "Built-in Enemy Sets are Read-Only or Set not found." }
	var clean := new_name.strip_edges()
	if clean.is_empty():
		return { "ok": false, "error": "Display Name cannot be empty." }
	var d: Dictionary = (custom_by_id[set_id] as Dictionary).duplicate(true)
	d["display_name"] = clean
	return save_set(d, registry)

func delete_set(set_id: String) -> bool:
	if set_id.is_empty() or is_builtin_set_id(set_id):
		return false
	var path := _set_file_path(set_id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	custom_by_id.erase(set_id)
	for i in range(custom_sets.size() - 1, -1, -1):
		if str(custom_sets[i]["set_id"]) == set_id:
			custom_sets.remove_at(i)
	return true

## Used by EnemyEditorModal (T02-10) to warn user before deleting an Enemy referenced by an Enemy Set!
func find_sets_referencing_enemy(enemy_id: String) -> Array[String]:
	var refs: Array[String] = []
	for s in get_all_sets():
		var entries: Array = s.get("entries", [])
		for ev in entries:
			if ev is Dictionary and str((ev as Dictionary).get("enemy_id", "")) == enemy_id:
				refs.append(str(s.get("display_name", s.get("set_id", "Set"))))
				break
	return refs

## Hook for T02-12 StageConfigManager to warn user before deleting an Enemy Set referenced by a Stage.
func find_stages_referencing_set(set_id: String, stage_manager: Object) -> Array[String]:
	if stage_manager != null and stage_manager.has_method("find_stages_referencing_set"):
		return stage_manager.call("find_stages_referencing_set", set_id)
	return []

func export_set_json(set_dict: Dictionary, registry: GameDataRegistry, export_path: String = "") -> Dictionary:
	if set_dict.is_empty():
		return { "ok": false, "error": "No Enemy Set selected." }
	var errs := validate_set(set_dict, registry, true)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }
	_ensure_storage_dir()
	var target_path := export_path.strip_edges()
	if target_path.is_empty():
		target_path = storage_dir.path_join("exports/%s_export.json" % str(set_dict.get("set_id", "enemy_set")))
	var json_text := JSON.stringify(set_dict, "\t")
	var f := FileAccess.open(target_path, FileAccess.WRITE)
	if f == null:
		return { "ok": false, "error": "Cannot write export file: %s" % target_path }
	f.store_string(json_text)
	f.close()
	return { "ok": true, "path": target_path, "global_path": ProjectSettings.globalize_path(target_path), "json": json_text }

func import_set_json(path_or_json: String, registry: GameDataRegistry) -> Dictionary:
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
	var sid: String = str(d.get("set_id", "")).strip_edges()
	if sid.is_empty() or is_builtin_set_id(sid) or custom_by_id.has(sid):
		sid = _make_unique_set_id(sid if not sid.is_empty() else str(d.get("display_name", "imported_set")))
	d["set_id"] = sid
	d["config_type"] = "CUSTOM"
	return save_set(d, registry)
