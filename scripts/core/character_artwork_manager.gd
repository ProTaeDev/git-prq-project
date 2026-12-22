class_name CharacterArtworkManager
extends RefCounted
## Persistent Character Artwork Manager (T03-06 — Player Editor: Character Artwork Integration).
## Supports 4 Artwork Slots per Character ID (both Original and Custom Characters):
## - hero_pose          (Recommended 1024x1536, 2:3) -> Character Editor / Detail View
## - hero_card_selector (Recommended 512x640, 4:5)   -> Character Library & Party Setup Slots
## - ex_skill_artwork   (Recommended 1920x1080, 16:9)-> EX Skill Cut-in Scene
## - skill_card         (Recommended 512x512, 1:1)   -> Battle HUD Skill Cards & Skill Order Modal
## Falls back cleanly to existing Placeholders whenever a slot is empty or missing!

const SCHEMA_VERSION: int = 1
const DEFAULT_STORAGE_DIR: String = "user://character_artwork"

const SLOT_SPECS: Array[Dictionary] = [
	{ "key": "hero_pose", "label": "Hero Pose", "rec_w": 1024, "rec_h": 1536, "ratio_label": "2:3", "rec_ratio": 2.0 / 3.0, "preview_size": Vector2(76, 114) },
	{ "key": "hero_card_selector", "label": "Hero Card Selector", "rec_w": 512, "rec_h": 640, "ratio_label": "4:5", "rec_ratio": 4.0 / 5.0, "preview_size": Vector2(80, 100) },
	{ "key": "ex_skill_artwork", "label": "EX Skill Artwork", "rec_w": 1920, "rec_h": 1080, "ratio_label": "16:9", "rec_ratio": 16.0 / 9.0, "preview_size": Vector2(144, 81) },
	{ "key": "skill_card", "label": "Skill Card", "rec_w": 512, "rec_h": 512, "ratio_label": "1:1", "rec_ratio": 1.0, "preview_size": Vector2(88, 88) },
]

var storage_dir: String = DEFAULT_STORAGE_DIR
var _manifest: Dictionary = {} ## char_id -> { slot_key: path }
var _tex_cache: Dictionary = {} ## path -> Texture2D
var _size_cache: Dictionary = {} ## path -> Vector2i

func _init(p_storage_dir: String = DEFAULT_STORAGE_DIR) -> void:
	storage_dir = p_storage_dir
	_ensure_dirs()

func _ensure_dirs() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(storage_dir.path_join("files")))

func _manifest_path() -> String:
	return storage_dir.path_join("artwork_manifest.json")

static func get_slot_spec(slot_key: String) -> Dictionary:
	for s in SLOT_SPECS:
		if str(s["key"]) == slot_key:
			return s
	return {}

func load_manifest() -> void:
	_ensure_dirs()
	_manifest.clear()
	var path := _manifest_path()
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) == OK and json.data is Dictionary:
		var root: Dictionary = json.data
		var chars_v = root.get("characters", {})
		if chars_v is Dictionary:
			_manifest = (chars_v as Dictionary).duplicate(true)

func save_manifest() -> bool:
	_ensure_dirs()
	var payload := {
		"schema_version": SCHEMA_VERSION,
		"characters": _manifest,
	}
	var f := FileAccess.open(_manifest_path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true

func set_slot_artwork(char_id: String, slot_key: String, source_path: String) -> Dictionary:
	var cid := char_id.strip_edges()
	var spec := get_slot_spec(slot_key)
	if cid.is_empty() or spec.is_empty():
		return { "ok": false, "error": "Invalid character_id or artwork slot." }
	var raw := source_path.strip_edges()
	if raw.is_empty():
		return { "ok": false, "error": "Empty image path." }

	var img := _load_image_from_any_path(raw)
	if img == null or img.is_empty():
		return { "ok": false, "error": "Failed to load image: %s (use PNG, JPG, or WebP)." % raw }

	var actual_w: int = img.get_width()
	var actual_h: int = img.get_height()
	var stored_path: String = raw
	# Copy external OS images into user://character_artwork/files/ so artwork persists reliably!
	if not raw.begins_with("res://"):
		var ext := raw.get_extension().to_lower()
		if ext not in ["png", "jpg", "jpeg", "webp"]:
			ext = "png"
		var safe_cid := cid.replace("/", "_").replace("\\", "_").replace("..", "_")
		stored_path = storage_dir.path_join("files/%s_%s.png" % [safe_cid, slot_key])
		var err := img.save_png(ProjectSettings.globalize_path(stored_path))
		if err != OK:
			return { "ok": false, "error": "Failed to save copied artwork to %s." % stored_path }

	if not _manifest.has(cid):
		_manifest[cid] = {}
	(_manifest[cid] as Dictionary)[slot_key] = stored_path
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[stored_path] = tex
	_size_cache[stored_path] = Vector2i(actual_w, actual_h)
	save_manifest()

	var val := validate_aspect_ratio(slot_key, actual_w, actual_h)
	return {
		"ok": true,
		"path": stored_path,
		"width": actual_w,
		"height": actual_h,
		"aspect_ok": bool(val["ok"]),
		"warning": str(val["warning"]),
		"texture": tex,
	}

func remove_slot_artwork(char_id: String, slot_key: String) -> bool:
	var cid := char_id.strip_edges()
	if not _manifest.has(cid):
		return false
	var slots: Dictionary = _manifest[cid]
	if not slots.has(slot_key):
		return false
	var old_path: String = str(slots[slot_key])
	slots.erase(slot_key)
	_tex_cache.erase(old_path)
	_size_cache.erase(old_path)
	if slots.is_empty():
		_manifest.erase(cid)
	save_manifest()
	return true

func get_slot_path(char_id: String, slot_key: String, fallback_base_id: String = "") -> String:
	if _manifest.has(char_id):
		var slots: Dictionary = _manifest[char_id]
		if slots.has(slot_key) and not str(slots[slot_key]).is_empty():
			return str(slots[slot_key])
	if not fallback_base_id.is_empty() and fallback_base_id != char_id and _manifest.has(fallback_base_id):
		var bslots: Dictionary = _manifest[fallback_base_id]
		if bslots.has(slot_key) and not str(bslots[slot_key]).is_empty():
			return str(bslots[slot_key])
	return ""

func get_slot_texture(char_id: String, slot_key: String, fallback_base_id: String = "") -> Texture2D:
	var path := get_slot_path(char_id, slot_key, fallback_base_id)
	if path.is_empty():
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var res := ResourceLoader.load(path) as Texture2D
		if res != null:
			_tex_cache[path] = res
			_size_cache[path] = Vector2i(int(res.get_width()), int(res.get_height()))
			return res
	var img := _load_image_from_any_path(path)
	if img != null and not img.is_empty():
		var tex := ImageTexture.create_from_image(img)
		_tex_cache[path] = tex
		_size_cache[path] = Vector2i(img.get_width(), img.get_height())
		return tex
	return null

func get_slot_info(char_id: String, slot_key: String, fallback_base_id: String = "") -> Dictionary:
	var spec := get_slot_spec(slot_key)
	var path := get_slot_path(char_id, slot_key, fallback_base_id)
	var tex := get_slot_texture(char_id, slot_key, fallback_base_id)
	var sz: Vector2i = _size_cache.get(path, Vector2i.ZERO)
	if sz == Vector2i.ZERO and tex != null:
		sz = Vector2i(int(tex.get_width()), int(tex.get_height()))
	var val := validate_aspect_ratio(slot_key, sz.x, sz.y) if sz.x > 0 and sz.y > 0 else { "ok": true, "warning": "" }
	return {
		"slot_key": slot_key,
		"label": str(spec.get("label", slot_key)),
		"path": path,
		"has_artwork": tex != null,
		"texture": tex,
		"actual_w": sz.x,
		"actual_h": sz.y,
		"rec_w": int(spec.get("rec_w", 512)),
		"rec_h": int(spec.get("rec_h", 512)),
		"ratio_label": str(spec.get("ratio_label", "1:1")),
		"aspect_ok": bool(val["ok"]),
		"warning": str(val["warning"]),
	}

static func validate_aspect_ratio(slot_key: String, width: int, height: int) -> Dictionary:
	var spec := get_slot_spec(slot_key)
	if spec.is_empty() or width <= 0 or height <= 0:
		return { "ok": true, "warning": "" }
	var rec_ratio: float = float(spec["rec_ratio"])
	var actual_ratio: float = float(width) / float(height)
	var rel_diff: float = absf(actual_ratio - rec_ratio) / maxf(0.01, rec_ratio)
	if rel_diff > 0.08:
		return {
			"ok": false,
			"warning": "⚠ Aspect mismatch: %dx%d (%.2f) vs Recommended %dx%d (%s)" % [
				width, height, actual_ratio, int(spec["rec_w"]), int(spec["rec_h"]), str(spec["ratio_label"])
			],
		}
	return { "ok": true, "warning": "" }

func _load_image_from_any_path(path: String) -> Image:
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			return (res as Texture2D).get_image()
	var abs_path := ProjectSettings.globalize_path(path) if (path.begins_with("user://") or path.begins_with("res://")) else path
	if not FileAccess.file_exists(abs_path):
		return null
	var img := Image.new()
	if img.load(abs_path) == OK:
		return img
	return null
