class_name CharacterEditorModal
extends Control
## Playable Character Editor & Config Library Modal (T02-08 — 2D v1.1 Test Round 02).
## - Left Panel: Character Config Library (All / Original / Custom) + Import JSON
## - Right Panel: General, Combat Stats, and EX Skill Editor (Read-Only for Original, Editable for Custom)
## - Full lifecycle: View, Duplicate, Apply & Test, Save, Save As New, Load, Reset to Original,
##   Rename, Delete (with Confirmation + Enemy Preset reference check), Export JSON, Import JSON.

signal library_changed()
signal character_applied(unit: UnitData)

enum LibraryFilter { ALL, ORIGINAL, CUSTOM }

var registry: GameDataRegistry
var config_manager: CharacterConfigManager
var party_setup: PartySetupManager
var preset_manager: EnemyPresetManager

var _filter: LibraryFilter = LibraryFilter.ALL
var _selected_unit: UnitData = null ## Actual registry UnitData (Original or Custom)
var _working_unit: UnitData = null  ## Detached deep clone edited in the form
var _has_unsaved: bool = false

# UI refs
var _filter_btns: Dictionary = {}
var _lib_list_vbox: VBoxContainer
var _header_title_lbl: Label
var _header_meta_lbl: Label
var _unsaved_lbl: Label
var _status_lbl: Label

var _dup_btn: Button
var _apply_btn: Button
var _save_btn: Button
var _save_as_btn: Button
var _load_btn: Button
var _reset_orig_btn: Button
var _export_btn: Button
var _del_btn: Button

var _form_vbox: VBoxContainer
var _name_input: LineEdit
var _class_opt: OptionButton
var _pos_opt: OptionButton
var _atk_opt: OptionButton
var _def_opt: OptionButton
var _ranged_chk: CheckBox
var _weapon_opt: OptionButton
var _apply_weapon_default_btn: Button
var _pattern_opt: OptionButton
var _pattern_rows: Dictionary = {} ## key -> Array[Control] for dynamic visibility per pattern
var _num_fields: Dictionary = {} ## key -> LineEdit

# Sub-dialogs
var _delete_overlay: Control
var _delete_msg_lbl: Label
var _import_overlay: Control
var _import_text: TextEdit
var _export_overlay: Control
var _export_path_lbl: Label
var _export_text: TextEdit

func setup(
	p_registry: GameDataRegistry,
	p_config_manager: CharacterConfigManager,
	p_party_setup: PartySetupManager,
	p_preset_manager: EnemyPresetManager
) -> void:
	registry = p_registry
	config_manager = p_config_manager
	party_setup = p_party_setup
	preset_manager = p_preset_manager
	_build_ui()

func open_for_character(unit: UnitData = null) -> void:
	var target: UnitData = unit
	if target == null and registry != null and not registry.wildflowers.is_empty():
		target = registry.wildflowers[0]
	_select_character(target)
	_refresh_library_list()
	_set_status("", false)
	visible = true

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.05, 0.84)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var modal := PanelContainer.new()
	modal.custom_minimum_size = Vector2(1110, 610)
	var mst := StyleBoxFlat.new()
	mst.bg_color = Color("#181422")
	mst.set_border_width_all(2)
	mst.border_color = Color("#7953B5")
	mst.set_corner_radius_all(12)
	mst.set_content_margin_all(14)
	modal.add_theme_stylebox_override("panel", mst)
	center.add_child(modal)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	modal.add_child(outer)

	# --- TOP BAR ---
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	outer.add_child(top)

	var title := Label.new()
	title.text = "Playable Character Editor & Config Library (T02-08)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color("#F8F8F5"))
	top.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(84, 30)
	close_btn.pressed.connect(func():
		visible = false
		library_changed.emit()
	)
	top.add_child(close_btn)

	# --- TWO-COLUMN BODY ---
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	outer.add_child(body)

	# ==================== LEFT: CHARACTER CONFIG LIBRARY (32%) ====================
	var left_p := PanelContainer.new()
	left_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_p.size_flags_stretch_ratio = 3.3
	var lp_st := StyleBoxFlat.new()
	lp_st.bg_color = Color(0.10, 0.09, 0.15, 0.96)
	lp_st.set_border_width_all(1)
	lp_st.border_color = Color("#3D3552")
	lp_st.set_corner_radius_all(8)
	lp_st.set_content_margin_all(10)
	left_p.add_theme_stylebox_override("panel", lp_st)
	body.add_child(left_p)

	var lp_v := VBoxContainer.new()
	lp_v.add_theme_constant_override("separation", 8)
	left_p.add_child(lp_v)

	var lib_lbl := Label.new()
	lib_lbl.text = "Character Config Library"
	lib_lbl.add_theme_font_size_override("font_size", 14)
	lib_lbl.add_theme_color_override("font_color", Color("#C9B6F2"))
	lp_v.add_child(lib_lbl)

	var filt_row := HBoxContainer.new()
	filt_row.add_theme_constant_override("separation", 6)
	lp_v.add_child(filt_row)

	for pair in [[LibraryFilter.ALL, "All"], [LibraryFilter.ORIGINAL, "Original"], [LibraryFilter.CUSTOM, "Custom"]]:
		var fkey: LibraryFilter = pair[0]
		var fb := Button.new()
		fb.text = pair[1]
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size = Vector2(0, 26)
		fb.pressed.connect(func():
			_filter = fkey
			_refresh_library_list()
		)
		filt_row.add_child(fb)
		_filter_btns[fkey] = fb

	var lib_scroll := ScrollContainer.new()
	lib_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lp_v.add_child(lib_scroll)

	_lib_list_vbox = VBoxContainer.new()
	_lib_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lib_list_vbox.add_theme_constant_override("separation", 6)
	lib_scroll.add_child(_lib_list_vbox)

	var import_btn := Button.new()
	import_btn.text = "Import Config JSON..."
	import_btn.custom_minimum_size = Vector2(0, 32)
	import_btn.pressed.connect(_open_import_dialog)
	lp_v.add_child(import_btn)

	# ==================== RIGHT: CHARACTER CONFIGURATION EDITOR (68%) ====================
	var right_p := PanelContainer.new()
	right_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_p.size_flags_stretch_ratio = 6.7
	var rp_st := StyleBoxFlat.new()
	rp_st.bg_color = Color(0.11, 0.09, 0.16, 0.96)
	rp_st.set_border_width_all(1)
	rp_st.border_color = Color("#3D3552")
	rp_st.set_corner_radius_all(8)
	rp_st.set_content_margin_all(12)
	right_p.add_theme_stylebox_override("panel", rp_st)
	body.add_child(right_p)

	var rp_v := VBoxContainer.new()
	rp_v.add_theme_constant_override("separation", 8)
	right_p.add_child(rp_v)

	# Character Identity Header + Unsaved Indicator
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 10)
	rp_v.add_child(id_row)

	var id_v := VBoxContainer.new()
	id_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_v.add_theme_constant_override("separation", 2)
	id_row.add_child(id_v)

	_header_title_lbl = Label.new()
	_header_title_lbl.text = "Select a character"
	_header_title_lbl.add_theme_font_size_override("font_size", 16)
	_header_title_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	id_v.add_child(_header_title_lbl)

	_header_meta_lbl = Label.new()
	_header_meta_lbl.text = ""
	_header_meta_lbl.add_theme_font_size_override("font_size", 11)
	_header_meta_lbl.add_theme_color_override("font_color", Color("#B9B0CF"))
	id_v.add_child(_header_meta_lbl)

	_unsaved_lbl = Label.new()
	_unsaved_lbl.text = "● Unsaved Changes"
	_unsaved_lbl.add_theme_font_size_override("font_size", 12)
	_unsaved_lbl.add_theme_color_override("font_color", Color("#FFB84D"))
	_unsaved_lbl.visible = false
	id_row.add_child(_unsaved_lbl)

	# Action Buttons Row
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	rp_v.add_child(act_row)

	_dup_btn = _make_action_btn("Duplicate", Color("#7953B5"), _on_duplicate_pressed)
	act_row.add_child(_dup_btn)

	_apply_btn = _make_action_btn("Apply & Test", Color("#25966B"), _on_apply_pressed)
	act_row.add_child(_apply_btn)

	_save_btn = _make_action_btn("Save", Color("#2E7D60"), _on_save_pressed)
	act_row.add_child(_save_btn)

	_save_as_btn = _make_action_btn("Save As New", Color("#3E3459"), _on_save_as_pressed)
	act_row.add_child(_save_as_btn)

	_load_btn = _make_action_btn("Reload", Color("#342E47"), _on_reload_pressed)
	act_row.add_child(_load_btn)

	_reset_orig_btn = _make_action_btn("Reset Orig", Color("#4A3A52"), _on_reset_original_pressed)
	act_row.add_child(_reset_orig_btn)

	_export_btn = _make_action_btn("Export JSON", Color("#35445E"), _on_export_pressed)
	act_row.add_child(_export_btn)

	_del_btn = _make_action_btn("Delete", Color("#9E3446"), _on_delete_pressed)
	act_row.add_child(_del_btn)

	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 11)
	rp_v.add_child(_status_lbl)

	# Scrollable Form
	var form_scroll := ScrollContainer.new()
	form_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rp_v.add_child(form_scroll)

	_form_vbox = VBoxContainer.new()
	_form_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form_vbox.add_theme_constant_override("separation", 8)
	form_scroll.add_child(_form_vbox)

	_build_editor_form()
	_build_sub_dialogs()

func _make_action_btn(txt: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 28)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 11)
	var st := StyleBoxFlat.new()
	st.bg_color = col
	st.set_corner_radius_all(5)
	b.add_theme_stylebox_override("normal", st)
	b.pressed.connect(cb)
	return b

func _build_editor_form() -> void:
	# --- SECTION 1: GENERAL ---
	_add_section_header("General")

	var gen_grid := GridContainer.new()
	gen_grid.columns = 4
	gen_grid.add_theme_constant_override("h_separation", 10)
	gen_grid.add_theme_constant_override("v_separation", 6)
	_form_vbox.add_child(gen_grid)

	gen_grid.add_child(_make_field_label("Display Name"))
	_name_input = LineEdit.new()
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.text_changed.connect(func(v: String):
		if _working_unit != null:
			_working_unit.display_name = v
			_mark_unsaved()
	)
	gen_grid.add_child(_name_input)

	gen_grid.add_child(_make_field_label("Class"))
	_class_opt = OptionButton.new()
	_class_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in [
		CombatEnums.UnitClass.FIGHTER,
		CombatEnums.UnitClass.ARCHER,
		CombatEnums.UnitClass.PRIEST,
		CombatEnums.UnitClass.MAGE,
		CombatEnums.UnitClass.GUARDIAN,
		CombatEnums.UnitClass.ASSASSIN,
	]:
		_class_opt.add_item(CombatEnums.unit_class_name(c), int(c))
	_class_opt.item_selected.connect(func(sel: int):
		if _working_unit != null:
			_working_unit.unit_class = _class_opt.get_item_id(sel) as CombatEnums.UnitClass
			_mark_unsaved()
	)
	gen_grid.add_child(_class_opt)

	gen_grid.add_child(_make_field_label("Preferred Position"))
	_pos_opt = OptionButton.new()
	_pos_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pos_opt.add_item("Front", int(CombatEnums.CombatPosition.FRONT))
	_pos_opt.add_item("Middle", int(CombatEnums.CombatPosition.MIDDLE))
	_pos_opt.add_item("Back", int(CombatEnums.CombatPosition.BACK))
	_pos_opt.item_selected.connect(func(sel: int):
		if _working_unit != null:
			_working_unit.combat_position = _pos_opt.get_item_id(sel) as CombatEnums.CombatPosition
			_mark_unsaved()
	)
	gen_grid.add_child(_pos_opt)

	gen_grid.add_child(_make_field_label("Attack Type"))
	_atk_opt = OptionButton.new()
	_atk_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for a in [
		CombatEnums.AttackType.NONE,
		CombatEnums.AttackType.SLASH,
		CombatEnums.AttackType.PIERCE,
		CombatEnums.AttackType.STRIKE,
		CombatEnums.AttackType.MAGIC,
	]:
		_atk_opt.add_item(CombatEnums.attack_type_name(a), int(a))
	_atk_opt.item_selected.connect(func(sel: int):
		if _working_unit != null:
			_working_unit.attack_type = _atk_opt.get_item_id(sel) as CombatEnums.AttackType
			_mark_unsaved()
	)
	gen_grid.add_child(_atk_opt)

	gen_grid.add_child(_make_field_label("Defense Type"))
	_def_opt = OptionButton.new()
	_def_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for d in [
		CombatEnums.DefenseType.LIGHT,
		CombatEnums.DefenseType.MEDIUM,
		CombatEnums.DefenseType.HEAVY,
		CombatEnums.DefenseType.ARCANE,
	]:
		_def_opt.add_item(CombatEnums.defense_type_name(d), int(d))
	_def_opt.item_selected.connect(func(sel: int):
		if _working_unit != null:
			_working_unit.defense_type = _def_opt.get_item_id(sel) as CombatEnums.DefenseType
			_mark_unsaved()
	)
	gen_grid.add_child(_def_opt)

	gen_grid.add_child(_make_field_label("Ranged Projectile"))
	_ranged_chk = CheckBox.new()
	_ranged_chk.text = "Fires Projectile"
	_ranged_chk.toggled.connect(func(on: bool):
		if _working_unit != null:
			_working_unit.is_ranged_projectile = on
			_mark_unsaved()
	)
	gen_grid.add_child(_ranged_chk)

	# --- SECTION 2: COMBAT STATS ---
	_add_section_header("Combat Stats (Active Engine Attributes)")
	var stats_grid := GridContainer.new()
	stats_grid.columns = 4
	stats_grid.add_theme_constant_override("h_separation", 10)
	stats_grid.add_theme_constant_override("v_separation", 6)
	_form_vbox.add_child(stats_grid)

	_add_num_field(stats_grid, "Max HP", "max_hp")
	_add_num_field(stats_grid, "ATK", "atk")
	_add_num_field(stats_grid, "Attack Range (Units)", "attack_range")
	_add_num_field(stats_grid, "Attack Speed (/s)", "attack_speed")
	_add_num_field(stats_grid, "Move Speed (Units/s)", "move_speed")
	_add_num_field(stats_grid, "Projectile Speed", "projectile_speed")
	_add_num_field(stats_grid, "Attack Windup (s)", "attack_windup_time")
	_add_num_field(stats_grid, "Attack Recovery (s)", "attack_recovery_time")

	# --- SECTION 2B: NORMAL ATTACK PATTERN (T02-09 Experimental — No Max Targets) ---
	_add_section_header("Normal Attack Pattern (Spatial Hit Detection — Unlimited Targets)")
	var pat_top := HBoxContainer.new()
	pat_top.add_theme_constant_override("separation", 8)
	_form_vbox.add_child(pat_top)

	pat_top.add_child(_make_field_label("Weapon Type"))
	_weapon_opt = OptionButton.new()
	_weapon_opt.custom_minimum_size = Vector2(118, 28)
	for wt in [
		CombatEnums.WeaponType.NONE,
		CombatEnums.WeaponType.SWORD,
		CombatEnums.WeaponType.RAPIER,
		CombatEnums.WeaponType.SPEAR,
		CombatEnums.WeaponType.BOW,
		CombatEnums.WeaponType.FIST,
		CombatEnums.WeaponType.HAMMER,
		CombatEnums.WeaponType.STAFF,
		CombatEnums.WeaponType.SHIELD,
	]:
		_weapon_opt.add_item(CombatEnums.weapon_type_name(wt), int(wt))
	_weapon_opt.item_selected.connect(func(sel: int):
		if _working_unit != null:
			_working_unit.weapon_type = _weapon_opt.get_item_id(sel) as CombatEnums.WeaponType
			_mark_unsaved()
	)
	pat_top.add_child(_weapon_opt)

	_apply_weapon_default_btn = Button.new()
	_apply_weapon_default_btn.text = "Use Weapon Default"
	_apply_weapon_default_btn.custom_minimum_size = Vector2(138, 28)
	_apply_weapon_default_btn.add_theme_font_size_override("font_size", 11)
	_apply_weapon_default_btn.pressed.connect(_on_apply_weapon_default_pressed)
	pat_top.add_child(_apply_weapon_default_btn)

	pat_top.add_child(_make_field_label("Attack Pattern"))
	_pattern_opt = OptionButton.new()
	_pattern_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pattern_opt.custom_minimum_size = Vector2(130, 28)
	for ap in [
		CombatEnums.AttackPattern.SINGLE,
		CombatEnums.AttackPattern.ARC,
		CombatEnums.AttackPattern.LINE,
		CombatEnums.AttackPattern.SPLASH,
	]:
		_pattern_opt.add_item(CombatEnums.attack_pattern_name(ap), int(ap))
	_pattern_opt.item_selected.connect(_on_pattern_selected)
	pat_top.add_child(_pattern_opt)

	var pat_grid := GridContainer.new()
	pat_grid.columns = 4
	pat_grid.add_theme_constant_override("h_separation", 10)
	pat_grid.add_theme_constant_override("v_separation", 6)
	_form_vbox.add_child(pat_grid)

	_add_pattern_num_field(pat_grid, "Primary Dmg Mult", "nap_primary_mult", "common")
	_add_pattern_num_field(pat_grid, "Secondary Dmg Mult", "nap_secondary_mult", "secondary")
	_add_pattern_num_field(pat_grid, "Arc Angle (deg)", "nap_arc_angle", "arc")
	_add_pattern_num_field(pat_grid, "Arc Range (Units)", "nap_arc_range", "arc")
	_add_pattern_num_field(pat_grid, "Line Length (Units)", "nap_line_length", "line")
	_add_pattern_num_field(pat_grid, "Line Width (Units)", "nap_line_width", "line")
	_add_pattern_num_field(pat_grid, "Splash Radius (Units)", "nap_splash_radius", "splash")

	# --- SECTION 3: EX SKILL ---
	_add_section_header("EX Skill Configuration")
	var ex_grid := GridContainer.new()
	ex_grid.columns = 4
	ex_grid.add_theme_constant_override("h_separation", 10)
	ex_grid.add_theme_constant_override("v_separation", 6)
	_form_vbox.add_child(ex_grid)

	_add_num_field(ex_grid, "EX Cost (0-10)", "ex_cost")
	_add_num_field(ex_grid, "Damage Multiplier", "ex_dmg_mult")
	_add_num_field(ex_grid, "Heal Multiplier", "ex_heal_mult")
	_add_num_field(ex_grid, "Cast Range (Units)", "ex_cast_range")
	_add_num_field(ex_grid, "Cone Reach (Units)", "ex_skill_reach")
	_add_num_field(ex_grid, "AoE Radius (Units)", "ex_effect_radius")
	_add_num_field(ex_grid, "Cone Angle (deg)", "ex_effect_angle")
	_add_num_field(ex_grid, "Shield Ratio (MaxHP)", "ex_shield_ratio")
	_add_num_field(ex_grid, "Shield Duration (s)", "ex_shield_dur")
	_add_num_field(ex_grid, "Prep Time (s)", "ex_prep_time")
	_add_num_field(ex_grid, "Recovery Time (s)", "ex_recov_time")
	_add_num_field(ex_grid, "Status Duration (s)", "ex_status_dur")

func _add_section_header(txt: String) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color("#9BD4B8"))
	_form_vbox.add_child(lbl)

func _make_field_label(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color("#D8D4E6"))
	return l

func _add_num_field(grid: GridContainer, label_txt: String, key: String) -> void:
	grid.add_child(_make_field_label(label_txt))
	var le := LineEdit.new()
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.custom_minimum_size = Vector2(0, 26)
	le.add_theme_font_size_override("font_size", 12)
	le.text_changed.connect(func(_v: String): _mark_unsaved())
	grid.add_child(le)
	_num_fields[key] = le

func _add_pattern_num_field(grid: GridContainer, label_txt: String, key: String, group_tag: String) -> void:
	var lbl := _make_field_label(label_txt)
	grid.add_child(lbl)
	var le := LineEdit.new()
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.custom_minimum_size = Vector2(0, 26)
	le.add_theme_font_size_override("font_size", 12)
	le.text_changed.connect(func(_v: String): _mark_unsaved())
	grid.add_child(le)
	_num_fields[key] = le
	if not _pattern_rows.has(group_tag):
		_pattern_rows[group_tag] = []
	var arr: Array = _pattern_rows[group_tag]
	arr.append(lbl)
	arr.append(le)

func _update_pattern_field_visibility(pat: CombatEnums.AttackPattern) -> void:
	var vis_map := {
		"common": true,
		"secondary": pat != CombatEnums.AttackPattern.SINGLE,
		"arc": pat == CombatEnums.AttackPattern.ARC,
		"line": pat == CombatEnums.AttackPattern.LINE,
		"splash": pat == CombatEnums.AttackPattern.SPLASH,
	}
	for grp in _pattern_rows.keys():
		var show_grp: bool = bool(vis_map.get(grp, false))
		for ctrl in _pattern_rows[grp]:
			(ctrl as Control).visible = show_grp

func _on_pattern_selected(sel: int) -> void:
	if _working_unit == null:
		return
	var pat: CombatEnums.AttackPattern = _pattern_opt.get_item_id(sel) as CombatEnums.AttackPattern
	_working_unit.attack_pattern = pat
	_working_unit.normal_secondary_dmg_mult = CombatEnums.default_secondary_mult_for_pattern(pat)
	_set_num_field("nap_secondary_mult", "%.2f" % _working_unit.normal_secondary_dmg_mult, _working_unit.is_custom_config)
	_update_pattern_field_visibility(pat)
	_mark_unsaved()

func _on_apply_weapon_default_pressed() -> void:
	if _working_unit == null or not _working_unit.is_custom_config:
		return
	var wt: CombatEnums.WeaponType = _weapon_opt.get_selected_id() as CombatEnums.WeaponType
	var pat: CombatEnums.AttackPattern = CombatEnums.default_pattern_for_weapon(wt)
	_working_unit.weapon_type = wt
	_working_unit.attack_pattern = pat
	_working_unit.normal_primary_dmg_mult = 1.0
	_working_unit.normal_secondary_dmg_mult = CombatEnums.default_secondary_mult_for_pattern(pat)
	_select_option_by_id(_pattern_opt, int(pat))
	_set_num_field("nap_primary_mult", "%.2f" % _working_unit.normal_primary_dmg_mult, true)
	_set_num_field("nap_secondary_mult", "%.2f" % _working_unit.normal_secondary_dmg_mult, true)
	_update_pattern_field_visibility(pat)
	_mark_unsaved()
	_set_status("Applied experimental default for %s -> %s (secondary %.0f%%)." % [
		CombatEnums.weapon_type_name(wt),
		CombatEnums.attack_pattern_name(pat),
		_working_unit.normal_secondary_dmg_mult * 100.0
	], false)

func _build_sub_dialogs() -> void:
	# --- DELETE CONFIRMATION ---
	_delete_overlay = Control.new()
	_delete_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_delete_overlay.visible = false
	add_child(_delete_overlay)

	var d_dim := ColorRect.new()
	d_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d_dim.color = Color(0.0, 0.0, 0.0, 0.68)
	_delete_overlay.add_child(d_dim)

	var d_c := CenterContainer.new()
	d_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_delete_overlay.add_child(d_c)

	var d_card := PanelContainer.new()
	d_card.custom_minimum_size = Vector2(440, 180)
	var dc_st := StyleBoxFlat.new()
	dc_st.bg_color = Color("#241B2E")
	dc_st.set_border_width_all(2)
	dc_st.border_color = Color("#E05A5A")
	dc_st.set_corner_radius_all(10)
	dc_st.set_content_margin_all(16)
	d_card.add_theme_stylebox_override("panel", dc_st)
	d_c.add_child(d_card)

	var dv := VBoxContainer.new()
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	dv.add_theme_constant_override("separation", 14)
	d_card.add_child(dv)

	_delete_msg_lbl = Label.new()
	_delete_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_delete_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_delete_msg_lbl)

	var dbtns := HBoxContainer.new()
	dbtns.alignment = BoxContainer.ALIGNMENT_CENTER
	dbtns.add_theme_constant_override("separation", 12)
	dv.add_child(dbtns)

	var dc_btn := Button.new()
	dc_btn.text = "Cancel"
	dc_btn.custom_minimum_size = Vector2(100, 34)
	dc_btn.pressed.connect(func(): _delete_overlay.visible = false)
	dbtns.add_child(dc_btn)

	var dok_btn := Button.new()
	dok_btn.text = "Delete Custom Config"
	dok_btn.custom_minimum_size = Vector2(160, 34)
	var dok_st := StyleBoxFlat.new()
	dok_st.bg_color = Color("#C84B5A")
	dok_st.set_corner_radius_all(6)
	dok_btn.add_theme_stylebox_override("normal", dok_st)
	dok_btn.pressed.connect(_on_confirm_delete)
	dbtns.add_child(dok_btn)

	# --- IMPORT JSON DIALOG ---
	_import_overlay = Control.new()
	_import_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_import_overlay.visible = false
	add_child(_import_overlay)

	var i_dim := ColorRect.new()
	i_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	i_dim.color = Color(0.0, 0.0, 0.0, 0.68)
	_import_overlay.add_child(i_dim)

	var i_c := CenterContainer.new()
	i_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_import_overlay.add_child(i_c)

	var i_card := PanelContainer.new()
	i_card.custom_minimum_size = Vector2(580, 360)
	var ic_st := StyleBoxFlat.new()
	ic_st.bg_color = Color("#1D192B")
	ic_st.set_border_width_all(2)
	ic_st.border_color = Color("#7953B5")
	ic_st.set_corner_radius_all(10)
	ic_st.set_content_margin_all(14)
	i_card.add_theme_stylebox_override("panel", ic_st)
	i_c.add_child(i_card)

	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 8)
	i_card.add_child(iv)

	var ilbl := Label.new()
	ilbl.text = "Import Custom Character JSON (Enter File Path OR Paste JSON)"
	ilbl.add_theme_font_size_override("font_size", 14)
	iv.add_child(ilbl)

	_import_text = TextEdit.new()
	_import_text.placeholder_text = "user://character_configs/exports/nazuna_export.json  OR  paste raw JSON here..."
	_import_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	iv.add_child(_import_text)

	var ibtns := HBoxContainer.new()
	ibtns.alignment = BoxContainer.ALIGNMENT_END
	ibtns.add_theme_constant_override("separation", 10)
	iv.add_child(ibtns)

	var icancel := Button.new()
	icancel.text = "Cancel"
	icancel.custom_minimum_size = Vector2(90, 32)
	icancel.pressed.connect(func(): _import_overlay.visible = false)
	ibtns.add_child(icancel)

	var iok := Button.new()
	iok.text = "Import as Custom"
	iok.custom_minimum_size = Vector2(148, 32)
	iok.pressed.connect(_on_confirm_import)
	ibtns.add_child(iok)

	# --- EXPORT JSON PREVIEW DIALOG ---
	_export_overlay = Control.new()
	_export_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_export_overlay.visible = false
	add_child(_export_overlay)

	var e_dim := ColorRect.new()
	e_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	e_dim.color = Color(0.0, 0.0, 0.0, 0.68)
	_export_overlay.add_child(e_dim)

	var e_c := CenterContainer.new()
	e_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_export_overlay.add_child(e_c)

	var e_card := PanelContainer.new()
	e_card.custom_minimum_size = Vector2(600, 420)
	var ec_st := StyleBoxFlat.new()
	ec_st.bg_color = Color("#1D192B")
	ec_st.set_border_width_all(2)
	ec_st.border_color = Color("#25966B")
	ec_st.set_corner_radius_all(10)
	ec_st.set_content_margin_all(14)
	e_card.add_theme_stylebox_override("panel", ec_st)
	e_c.add_child(e_card)

	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 8)
	e_card.add_child(ev)

	_export_path_lbl = Label.new()
	_export_path_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_export_path_lbl.add_theme_font_size_override("font_size", 12)
	_export_path_lbl.add_theme_color_override("font_color", Color("#67D6A3"))
	ev.add_child(_export_path_lbl)

	_export_text = TextEdit.new()
	_export_text.editable = false
	_export_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ev.add_child(_export_text)

	var eclose := Button.new()
	eclose.text = "Done"
	eclose.custom_minimum_size = Vector2(96, 32)
	eclose.pressed.connect(func(): _export_overlay.visible = false)
	ev.add_child(eclose)

func _select_character(u: UnitData) -> void:
	_selected_unit = u
	_working_unit = u.clone_unit_data() if u != null else null
	_has_unsaved = false
	_populate_form_from_working()

func _populate_form_from_working() -> void:
	if _working_unit == null:
		return
	var u: UnitData = _working_unit
	var editable: bool = u.is_custom_config

	var type_tag := "CUSTOM (Editable)" if editable else "ORIGINAL (Read-Only — Click Duplicate to Edit)"
	_header_title_lbl.text = u.display_name
	_header_meta_lbl.text = "Base: %s  •  Config ID: %s  •  %s" % [u.get_asset_character_id(), u.unit_id, type_tag]
	_unsaved_lbl.visible = _has_unsaved

	_apply_btn.disabled = not editable
	_save_btn.disabled = not editable
	_load_btn.disabled = not editable
	_reset_orig_btn.disabled = not editable
	_del_btn.disabled = not editable

	_name_input.text = u.display_name
	_name_input.editable = editable
	_select_option_by_id(_class_opt, int(u.unit_class))
	_class_opt.disabled = not editable
	_select_option_by_id(_pos_opt, int(u.combat_position))
	_pos_opt.disabled = not editable
	_select_option_by_id(_atk_opt, int(u.attack_type))
	_atk_opt.disabled = not editable
	_select_option_by_id(_def_opt, int(u.defense_type))
	_def_opt.disabled = not editable
	_ranged_chk.button_pressed = u.is_ranged_projectile
	_ranged_chk.disabled = not editable

	_set_num_field("max_hp", "%.0f" % u.max_hp, editable)
	_set_num_field("atk", "%.1f" % u.atk, editable)
	_set_num_field("attack_range", "%.2f" % u.attack_range, editable)
	_set_num_field("attack_speed", "%.2f" % u.attack_speed, editable)
	_set_num_field("move_speed", "%.2f" % u.move_speed, editable)
	_set_num_field("projectile_speed", "%.1f" % u.projectile_speed, editable)
	_set_num_field("attack_windup_time", "%.2f" % u.attack_windup_time, editable)
	_set_num_field("attack_recovery_time", "%.2f" % u.attack_recovery_time, editable)

	_select_option_by_id(_weapon_opt, int(u.weapon_type))
	_weapon_opt.disabled = not editable
	_apply_weapon_default_btn.disabled = not editable
	_select_option_by_id(_pattern_opt, int(u.attack_pattern))
	_pattern_opt.disabled = not editable
	_set_num_field("nap_primary_mult", "%.2f" % u.normal_primary_dmg_mult, editable)
	_set_num_field("nap_secondary_mult", "%.2f" % u.normal_secondary_dmg_mult, editable)
	_set_num_field("nap_arc_angle", "%.1f" % u.normal_arc_angle_deg, editable)
	_set_num_field("nap_arc_range", "%.2f" % u.normal_arc_range, editable)
	_set_num_field("nap_line_length", "%.2f" % u.normal_line_length, editable)
	_set_num_field("nap_line_width", "%.2f" % u.normal_line_width, editable)
	_set_num_field("nap_splash_radius", "%.2f" % u.normal_splash_radius, editable)
	_update_pattern_field_visibility(u.attack_pattern)

	var sk: SkillData = u.ex_skill
	var has_sk := (sk != null)
	_set_num_field("ex_cost", "%.1f" % (sk.cost if has_sk else 0.0), editable and has_sk)
	_set_num_field("ex_dmg_mult", "%.2f" % (sk.damage_multiplier if has_sk else 0.0), editable and has_sk)
	_set_num_field("ex_heal_mult", "%.2f" % (sk.heal_multiplier if has_sk else 0.0), editable and has_sk)
	_set_num_field("ex_cast_range", "%.2f" % (sk.cast_range if has_sk else 0.0), editable and has_sk)
	_set_num_field("ex_skill_reach", "%.2f" % (sk.skill_reach if has_sk else 0.0), editable and has_sk)
	_set_num_field("ex_effect_radius", "%.2f" % (sk.effect_radius if has_sk else 0.0), editable and has_sk)
	_set_num_field("ex_effect_angle", "%.1f" % (sk.effect_angle_deg if has_sk else 0.0), editable and has_sk)
	_set_num_field("ex_shield_ratio", "%.2f" % (sk.shield_max_hp_ratio if has_sk else 0.0), editable and has_sk)
	_set_num_field("ex_shield_dur", "%.1f" % (sk.shield_duration if has_sk else 0.0), editable and has_sk)
	_set_num_field("ex_prep_time", "%.2f" % (sk.preparation_time if has_sk else 0.0), editable and has_sk)
	_set_num_field("ex_recov_time", "%.2f" % (sk.recovery_time if has_sk else 0.0), editable and has_sk)
	var has_eff := has_sk and not sk.status_effects.is_empty() and sk.status_effects[0] != null
	_set_num_field("ex_status_dur", "%.1f" % (sk.status_effects[0].duration if has_eff else 0.0), editable and has_eff)

	_has_unsaved = false
	_unsaved_lbl.visible = false

func _select_option_by_id(opt: OptionButton, id_val: int) -> void:
	var idx := opt.get_item_index(id_val)
	opt.select(idx if idx >= 0 else 0)

func _set_num_field(key: String, text_val: String, editable: bool) -> void:
	if _num_fields.has(key):
		var le: LineEdit = _num_fields[key]
		le.text = text_val
		le.editable = editable

func _mark_unsaved() -> void:
	if _working_unit != null and _working_unit.is_custom_config:
		_has_unsaved = true
		_unsaved_lbl.visible = true

func _read_form_into_working() -> Dictionary:
	if _working_unit == null:
		return { "ok": false, "error": "No character loaded." }
	var u: UnitData = _working_unit
	u.display_name = _name_input.text.strip_edges()
	u.unit_class = _class_opt.get_selected_id() as CombatEnums.UnitClass
	u.combat_position = _pos_opt.get_selected_id() as CombatEnums.CombatPosition
	u.attack_type = _atk_opt.get_selected_id() as CombatEnums.AttackType
	u.defense_type = _def_opt.get_selected_id() as CombatEnums.DefenseType
	u.is_ranged_projectile = _ranged_chk.button_pressed

	for k in _num_fields.keys():
		var le: LineEdit = _num_fields[k]
		if le.visible and le.editable and not le.text.strip_edges().is_valid_float():
			return { "ok": false, "error": "Invalid number in field '%s'." % k }

	u.max_hp = float((_num_fields["max_hp"] as LineEdit).text)
	u.atk = float((_num_fields["atk"] as LineEdit).text)
	u.attack_range = float((_num_fields["attack_range"] as LineEdit).text)
	u.attack_speed = float((_num_fields["attack_speed"] as LineEdit).text)
	u.move_speed = float((_num_fields["move_speed"] as LineEdit).text)
	u.projectile_speed = float((_num_fields["projectile_speed"] as LineEdit).text)
	u.attack_windup_time = float((_num_fields["attack_windup_time"] as LineEdit).text)
	u.attack_recovery_time = float((_num_fields["attack_recovery_time"] as LineEdit).text)

	u.weapon_type = _weapon_opt.get_selected_id() as CombatEnums.WeaponType
	u.attack_pattern = _pattern_opt.get_selected_id() as CombatEnums.AttackPattern
	u.normal_primary_dmg_mult = float((_num_fields["nap_primary_mult"] as LineEdit).text)
	u.normal_secondary_dmg_mult = 0.0 if u.attack_pattern == CombatEnums.AttackPattern.SINGLE else float((_num_fields["nap_secondary_mult"] as LineEdit).text)
	u.normal_arc_angle_deg = float((_num_fields["nap_arc_angle"] as LineEdit).text)
	u.normal_arc_range = float((_num_fields["nap_arc_range"] as LineEdit).text)
	u.normal_line_length = float((_num_fields["nap_line_length"] as LineEdit).text)
	u.normal_line_width = float((_num_fields["nap_line_width"] as LineEdit).text)
	u.normal_splash_radius = float((_num_fields["nap_splash_radius"] as LineEdit).text)

	if u.ex_skill != null:
		var sk: SkillData = u.ex_skill
		sk.cost = float((_num_fields["ex_cost"] as LineEdit).text)
		sk.damage_multiplier = float((_num_fields["ex_dmg_mult"] as LineEdit).text)
		sk.heal_multiplier = float((_num_fields["ex_heal_mult"] as LineEdit).text)
		sk.cast_range = float((_num_fields["ex_cast_range"] as LineEdit).text)
		sk.skill_reach = float((_num_fields["ex_skill_reach"] as LineEdit).text)
		sk.effect_radius = float((_num_fields["ex_effect_radius"] as LineEdit).text)
		sk.effect_angle_deg = float((_num_fields["ex_effect_angle"] as LineEdit).text)
		sk.shield_max_hp_ratio = float((_num_fields["ex_shield_ratio"] as LineEdit).text)
		sk.shield_duration = float((_num_fields["ex_shield_dur"] as LineEdit).text)
		sk.preparation_time = float((_num_fields["ex_prep_time"] as LineEdit).text)
		sk.recovery_time = float((_num_fields["ex_recov_time"] as LineEdit).text)
		if not sk.status_effects.is_empty() and sk.status_effects[0] != null:
			sk.status_effects[0].duration = float((_num_fields["ex_status_dur"] as LineEdit).text)

	var errs := config_manager.validate_config_dict(config_manager.serialize_unit(u), registry, not u.is_custom_config)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }
	return { "ok": true }

func _set_status(msg: String, is_error: bool = false) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", Color("#FF7B7B") if is_error else Color("#67D6A3"))

func _refresh_library_list() -> void:
	for k in _filter_btns.keys():
		var b: Button = _filter_btns[k]
		var st := StyleBoxFlat.new()
		st.bg_color = Color("#46356B") if k == _filter else Color(0.14, 0.12, 0.20, 0.9)
		st.set_corner_radius_all(5)
		b.add_theme_stylebox_override("normal", st)

	for c in _lib_list_vbox.get_children():
		c.queue_free()

	if registry == null:
		return

	var all_chars := registry.get_all_playable_characters()
	for u in all_chars:
		if _filter == LibraryFilter.ORIGINAL and u.is_custom_config:
			continue
		if _filter == LibraryFilter.CUSTOM and not u.is_custom_config:
			continue

		var is_sel := (_selected_unit != null and _selected_unit.unit_id == u.unit_id)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 48)
		btn.text = ""
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.22, 0.17, 0.32, 0.96) if is_sel else Color(0.14, 0.12, 0.20, 0.94)
		st.set_border_width_all(2 if is_sel else 1)
		st.border_color = Color("#FFFFFF") if is_sel else (Color("#9B6FE3") if u.is_custom_config else Color("#3E5468"))
		st.set_corner_radius_all(6)
		btn.add_theme_stylebox_override("normal", st)

		var h := HBoxContainer.new()
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 6; h.offset_right = -6; h.offset_top = 4; h.offset_bottom = -4
		h.add_theme_constant_override("separation", 8)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(h)

		var av := PortraitAvatar.new()
		av.custom_minimum_size = Vector2(34, 34)
		av.setup(u.primary_color, u.secondary_color, false)
		h.add_child(av)

		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(tv)

		var n_lbl := Label.new()
		n_lbl.text = u.display_name
		n_lbl.add_theme_font_size_override("font_size", 12)
		n_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
		n_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(n_lbl)

		var tag_txt := "CUSTOM" if u.is_custom_config else "ORIG"
		var sub_lbl := Label.new()
		sub_lbl.text = "[%s] %s • %s • %s • %s/%s" % [
			tag_txt,
			CombatEnums.unit_class_name(u.unit_class),
			CombatEnums.attack_pattern_name(u.attack_pattern),
			CombatEnums.combat_position_name(u.combat_position),
			CombatEnums.attack_type_icon(u.attack_type),
			CombatEnums.defense_type_name(u.defense_type).left(3).to_upper(),
		]
		sub_lbl.add_theme_font_size_override("font_size", 10)
		sub_lbl.add_theme_color_override("font_color", Color("#D2B4FF") if u.is_custom_config else Color("#9BC8E8"))
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(sub_lbl)

		btn.pressed.connect(func():
			_select_character(u)
			_refresh_library_list()
		)
		_lib_list_vbox.add_child(btn)

func _on_duplicate_pressed() -> void:
	if _working_unit == null:
		return
	var res := config_manager.duplicate_character(_working_unit, registry)
	if res.get("ok", false):
		var new_u: UnitData = res["unit"]
		_select_character(new_u)
		_refresh_library_list()
		library_changed.emit()
		_set_status("Duplicated as Custom Character '%s' (%s)." % [new_u.display_name, new_u.unit_id], false)
	else:
		_set_status(str(res.get("error", "Duplicate failed")), true)

func _on_save_pressed() -> void:
	var read_res := _read_form_into_working()
	if not read_res.get("ok", false):
		_set_status(str(read_res.get("error", "Validation failed")), true)
		return
	var save_res := config_manager.save_config(_working_unit, registry)
	if save_res.get("ok", false):
		_selected_unit = _working_unit.clone_unit_data()
		registry.register_custom_character(_selected_unit)
		if party_setup != null:
			party_setup.sync_updated_unit(_selected_unit, registry)
		_has_unsaved = false
		_unsaved_lbl.visible = false
		_header_title_lbl.text = _selected_unit.display_name
		_refresh_library_list()
		library_changed.emit()
		_set_status("Saved Custom Config '%s' to user://character_configs/." % _selected_unit.unit_id, false)
	else:
		_set_status(str(save_res.get("error", "Save failed")), true)

func _on_apply_pressed() -> void:
	var read_res := _read_form_into_working()
	if not read_res.get("ok", false):
		_set_status(str(read_res.get("error", "Validation failed")), true)
		return
	var applied: UnitData = _working_unit.clone_unit_data()
	registry.register_custom_character(applied)
	_selected_unit = applied
	if party_setup != null:
		party_setup.sync_updated_unit(applied, registry)
	character_applied.emit(applied)
	library_changed.emit()
	_set_status("Applied '%s' for next battle! (Click Save to persist to disk)" % applied.display_name, false)

func _on_save_as_pressed() -> void:
	var read_res := _read_form_into_working()
	if not read_res.get("ok", false):
		_set_status(str(read_res.get("error", "Validation failed")), true)
		return
	var new_name := _working_unit.display_name
	if _selected_unit != null and new_name == _selected_unit.display_name:
		new_name = "%s (Copy)" % new_name
	var res := config_manager.save_as_new(_working_unit, new_name, registry)
	if res.get("ok", false):
		var new_u: UnitData = res["unit"]
		_select_character(new_u)
		_refresh_library_list()
		library_changed.emit()
		_set_status("Saved As New Custom Config '%s' (%s)." % [new_u.display_name, new_u.unit_id], false)
	else:
		_set_status(str(res.get("error", "Save As failed")), true)

func _on_reload_pressed() -> void:
	if _selected_unit == null or not _selected_unit.is_custom_config:
		return
	var res := config_manager.load_config_by_id(_selected_unit.unit_id, registry)
	if res.get("ok", false):
		var u: UnitData = res["unit"]
		if party_setup != null:
			party_setup.sync_updated_unit(u, registry)
		_select_character(u)
		_refresh_library_list()
		library_changed.emit()
		_set_status("Reloaded saved config '%s' from disk." % u.display_name, false)
	else:
		_set_status(str(res.get("error", "Reload failed")), true)

func _on_reset_original_pressed() -> void:
	if _working_unit == null or not _working_unit.is_custom_config:
		return
	if config_manager.reset_to_original(_working_unit, registry):
		_populate_form_from_working()
		_mark_unsaved()
		_set_status("Reset values to Original '%s' (click Save or Apply to confirm)." % _working_unit.get_asset_character_id(), false)

func _on_delete_pressed() -> void:
	if _selected_unit == null or not _selected_unit.is_custom_config:
		return
	var refs := config_manager.find_referencing_enemy_presets(_selected_unit.unit_id, preset_manager)
	var warn := ""
	if not refs.is_empty():
		warn = "\n\nWARNING: Referenced by Enemy Preset(s): %s" % ", ".join(refs)
	_delete_msg_lbl.text = "Delete Custom Character '%s' (%s)?%s" % [_selected_unit.display_name, _selected_unit.unit_id, warn]
	_delete_overlay.visible = true

func _on_confirm_delete() -> void:
	_delete_overlay.visible = false
	if _selected_unit == null or not _selected_unit.is_custom_config:
		return
	var cid := _selected_unit.unit_id
	if config_manager.delete_config(cid, registry):
		if party_setup != null:
			party_setup.remove_deleted_unit(cid)
		var fallback: UnitData = registry.wildflowers[0] if not registry.wildflowers.is_empty() else null
		_select_character(fallback)
		_refresh_library_list()
		library_changed.emit()
		_set_status("Deleted Custom Character '%s'." % cid, false)

func _on_export_pressed() -> void:
	if _working_unit == null:
		return
	var read_res := _read_form_into_working()
	if not read_res.get("ok", false):
		_set_status(str(read_res.get("error", "Validation failed")), true)
		return
	var res := config_manager.export_config_json(_working_unit, registry)
	if res.get("ok", false):
		_export_path_lbl.text = "Exported JSON to: %s" % str(res.get("global_path", res.get("path", "")))
		_export_text.text = str(res.get("json", ""))
		_export_overlay.visible = true
		_set_status("Exported '%s' JSON." % _working_unit.unit_id, false)
	else:
		_set_status(str(res.get("error", "Export failed")), true)

func _open_import_dialog() -> void:
	_import_text.text = ""
	_import_overlay.visible = true

func _on_confirm_import() -> void:
	var res := config_manager.import_config_json(_import_text.text, registry)
	if res.get("ok", false):
		_import_overlay.visible = false
		var imported: UnitData = res["unit"]
		_select_character(imported)
		_refresh_library_list()
		library_changed.emit()
		_set_status("Imported Custom Character '%s' (%s)." % [imported.display_name, imported.unit_id], false)
	else:
		_set_status(str(res.get("error", "Import failed")), true)
