class_name EnemyEditorModal
extends Control
## Enemy Editor & Enemy Library Modal (T02-10 — Core Development Tool on develop-2D).
## - Left Panel: Enemy Library (All / Original / Custom + Tier Symbol Filter) + Create Enemy + Import JSON
## - Right Panel: General, Active Combat Stats, Combat Attributes (Read-Only for Original, Editable for Custom)
## - Supports Create, View, Edit, Duplicate, Rename, Save, Save As, Delete w/ Confirm & Enemy Set ref check, Export/Import JSON.

signal enemy_library_changed()

enum SourceFilter { ALL, ORIGINAL, CUSTOM }

var registry: GameDataRegistry
var enemy_config_manager: EnemyConfigManager
var enemy_set_manager: Object = null ## Optional hook for T02-11 Delete reference warning

var _source_filter: SourceFilter = SourceFilter.ALL
var _tier_filter: int = -1 ## -1 = All
var _selected_enemy: UnitData = null
var _working_enemy: UnitData = null
var _has_unsaved: bool = false

# UI refs
var _src_filter_btns: Dictionary = {}
var _tier_filter_btns: Dictionary = {}
var _lib_list_vbox: VBoxContainer
var _header_title_lbl: Label
var _header_meta_lbl: Label
var _unsaved_lbl: Label
var _status_lbl: Label

var _dup_btn: Button
var _save_btn: Button
var _save_as_btn: Button
var _load_btn: Button
var _export_btn: Button
var _del_btn: Button

var _name_input: LineEdit
var _tier_opt: OptionButton
var _apply_tier_btn: Button
var _shape_opt: OptionButton
var _sprite_dir_input: LineEdit
var _class_opt: OptionButton
var _pos_opt: OptionButton
var _atk_opt: OptionButton
var _def_opt: OptionButton
var _target_opt: OptionButton
var _ranged_chk: CheckBox
var _num_fields: Dictionary = {}
var _boss_skills_vbox: VBoxContainer
var _add_boss_skill_btn: Button

# Sub-dialogs
var _delete_overlay: Control
var _delete_msg_lbl: Label
var _import_overlay: Control
var _import_text: TextEdit
var _export_overlay: Control
var _export_path_lbl: Label
var _export_text: TextEdit

func setup(p_registry: GameDataRegistry, p_enemy_config_manager: EnemyConfigManager, p_enemy_set_manager: Object = null) -> void:
	registry = p_registry
	enemy_config_manager = p_enemy_config_manager
	enemy_set_manager = p_enemy_set_manager
	_build_ui()

func set_enemy_set_manager(p_esm: Object) -> void:
	enemy_set_manager = p_esm

func open_for_enemy(enemy: UnitData = null) -> void:
	var target: UnitData = enemy
	if target == null and registry != null:
		var all := registry.get_all_enemies()
		if not all.is_empty():
			target = all[0]
	_select_enemy(target)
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
	mst.bg_color = Color("#1A1520")
	mst.set_border_width_all(2)
	mst.border_color = Color("#D65A6E")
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
	title.text = "Enemy Editor & Config Library (T02-10)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color("#F8F8F5"))
	top.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(90, 32)
	close_btn.pressed.connect(func(): visible = false)
	top.add_child(close_btn)

	# --- BODY ---
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	outer.add_child(body)

	# LEFT: ENEMY LIBRARY
	var left_panel := _make_sub_panel(Color(0.10, 0.09, 0.14, 0.96), Color("#3B2C3E"))
	left_panel.custom_minimum_size = Vector2(315, 0)
	body.add_child(left_panel)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 7)
	left_panel.add_child(left_v)

	var lib_hdr := Label.new()
	lib_hdr.text = "Enemy Library (● Small • ◉ Med • ♛ Boss)"
	lib_hdr.add_theme_font_size_override("font_size", 12)
	lib_hdr.add_theme_color_override("font_color", Color("#F2A8B5"))
	left_v.add_child(lib_hdr)

	var f_row := HBoxContainer.new()
	f_row.add_theme_constant_override("separation", 4)
	left_v.add_child(f_row)
	for entry in [
		[SourceFilter.ALL, "All"],
		[SourceFilter.ORIGINAL, "Original"],
		[SourceFilter.CUSTOM, "Custom"],
	]:
		var f_val: SourceFilter = entry[0]
		var fb := Button.new()
		fb.text = str(entry[1])
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size = Vector2(0, 26)
		fb.add_theme_font_size_override("font_size", 11)
		fb.pressed.connect(func():
			_source_filter = f_val
			_refresh_library_list()
		)
		f_row.add_child(fb)
		_src_filter_btns[f_val] = fb

	var t_row := HBoxContainer.new()
	t_row.add_theme_constant_override("separation", 4)
	left_v.add_child(t_row)
	for entry in [
		[-1, "All Tiers"],
		[int(CombatEnums.EnemyTier.SMALL), "● Small"],
		[int(CombatEnums.EnemyTier.MEDIUM), "◉ Med"],
		[int(CombatEnums.EnemyTier.BOSS), "♛ Boss"],
	]:
		var tv: int = entry[0]
		var tb := Button.new()
		tb.text = str(entry[1])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 25)
		tb.add_theme_font_size_override("font_size", 10)
		tb.pressed.connect(func():
			_tier_filter = tv
			_refresh_library_list()
		)
		t_row.add_child(tb)
		_tier_filter_btns[tv] = tb

	var lib_scroll := ScrollContainer.new()
	lib_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lib_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_v.add_child(lib_scroll)

	_lib_list_vbox = VBoxContainer.new()
	_lib_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lib_list_vbox.add_theme_constant_override("separation", 5)
	lib_scroll.add_child(_lib_list_vbox)

	var left_act := HBoxContainer.new()
	left_act.add_theme_constant_override("separation", 6)
	left_v.add_child(left_act)

	var create_btn := Button.new()
	create_btn.text = "+ Create Enemy"
	create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_btn.custom_minimum_size = Vector2(0, 32)
	var cst := StyleBoxFlat.new()
	cst.bg_color = Color("#25966B")
	cst.set_corner_radius_all(6)
	create_btn.add_theme_stylebox_override("normal", cst)
	create_btn.pressed.connect(_on_create_enemy_pressed)
	left_act.add_child(create_btn)

	var imp_btn := Button.new()
	imp_btn.text = "Import JSON"
	imp_btn.custom_minimum_size = Vector2(108, 32)
	var ist := StyleBoxFlat.new()
	ist.bg_color = Color("#2D4A5E")
	ist.set_corner_radius_all(6)
	imp_btn.add_theme_stylebox_override("normal", ist)
	imp_btn.pressed.connect(func():
		_import_text.text = ""
		_import_overlay.visible = true
	)
	left_act.add_child(imp_btn)

	# RIGHT: ENEMY CONFIG EDITOR
	var right_panel := _make_sub_panel(Color(0.11, 0.09, 0.15, 0.96), Color("#463148"))
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right_panel)

	var right_v := VBoxContainer.new()
	right_v.add_theme_constant_override("separation", 8)
	right_panel.add_child(right_v)

	var hdr_row := HBoxContainer.new()
	right_v.add_child(hdr_row)

	var hdr_l := VBoxContainer.new()
	hdr_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(hdr_l)

	_header_title_lbl = Label.new()
	_header_title_lbl.add_theme_font_size_override("font_size", 16)
	_header_title_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	hdr_l.add_child(_header_title_lbl)

	_header_meta_lbl = Label.new()
	_header_meta_lbl.add_theme_font_size_override("font_size", 11)
	_header_meta_lbl.add_theme_color_override("font_color", Color("#C9B2C8"))
	hdr_l.add_child(_header_meta_lbl)

	_unsaved_lbl = Label.new()
	_unsaved_lbl.text = "● Unsaved Changes"
	_unsaved_lbl.visible = false
	_unsaved_lbl.add_theme_font_size_override("font_size", 12)
	_unsaved_lbl.add_theme_color_override("font_color", Color("#F5C249"))
	hdr_row.add_child(_unsaved_lbl)

	# Action Toolbar
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	right_v.add_child(act_row)

	_dup_btn = _make_action_btn("Duplicate", Color("#4B3675"), _on_duplicate_pressed)
	_save_btn = _make_action_btn("Save", Color("#25966B"), _on_save_pressed)
	_save_as_btn = _make_action_btn("Save As New", Color("#2F7D6D"), _on_save_as_pressed)
	_load_btn = _make_action_btn("Reload", Color("#3C455C"), _on_reload_pressed)
	_export_btn = _make_action_btn("Export JSON", Color("#2D4A5E"), _on_export_pressed)
	_del_btn = _make_action_btn("Delete", Color("#9E3444"), _on_delete_pressed)
	for b in [_dup_btn, _save_btn, _save_as_btn, _load_btn, _export_btn, _del_btn]:
		act_row.add_child(b)

	# Scrollable Form
	var form_scroll := ScrollContainer.new()
	form_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	form_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_v.add_child(form_scroll)

	var form_vbox := VBoxContainer.new()
	form_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_vbox.add_theme_constant_override("separation", 10)
	form_scroll.add_child(form_vbox)

	# --- GENERAL ---
	_add_section_header(form_vbox, "General & Visuals")
	var gen_grid := GridContainer.new()
	gen_grid.columns = 4
	gen_grid.add_theme_constant_override("h_separation", 10)
	gen_grid.add_theme_constant_override("v_separation", 6)
	form_vbox.add_child(gen_grid)

	gen_grid.add_child(_make_field_label("Display Name"))
	_name_input = LineEdit.new()
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.text_changed.connect(func(_v: String): _mark_unsaved())
	gen_grid.add_child(_name_input)

	gen_grid.add_child(_make_field_label("Enemy Tier"))
	var tier_box := HBoxContainer.new()
	tier_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tier_box.add_theme_constant_override("separation", 4)
	_tier_opt = OptionButton.new()
	_tier_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t in [CombatEnums.EnemyTier.SMALL, CombatEnums.EnemyTier.MEDIUM, CombatEnums.EnemyTier.BOSS]:
		_tier_opt.add_item("%s %s" % [CombatEnums.enemy_tier_symbol(t), CombatEnums.enemy_tier_name(t)], int(t))
	_tier_opt.item_selected.connect(func(_s: int): _mark_unsaved())
	tier_box.add_child(_tier_opt)
	_apply_tier_btn = Button.new()
	_apply_tier_btn.text = "Tier Defaults"
	_apply_tier_btn.add_theme_font_size_override("font_size", 10)
	_apply_tier_btn.pressed.connect(_on_apply_tier_defaults)
	tier_box.add_child(_apply_tier_btn)
	gen_grid.add_child(tier_box)

	gen_grid.add_child(_make_field_label("Visual Placeholder"))
	_shape_opt = OptionButton.new()
	_shape_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for sh in [
		["chibi", "Standard Chibi"],
		["slime_green", "Green Slime"],
		["slime_blue", "Blue Slime"],
		["orc", "Orc"],
		["slime_boss", "Giant Slime (Boss Crown)"],
	]:
		_shape_opt.add_item(str(sh[1]))
		_shape_opt.set_item_metadata(_shape_opt.item_count - 1, str(sh[0]))
	_shape_opt.item_selected.connect(func(_s: int): _mark_unsaved())
	gen_grid.add_child(_shape_opt)

	gen_grid.add_child(_make_field_label("Sprite Dir (Optional)"))
	_sprite_dir_input = LineEdit.new()
	_sprite_dir_input.placeholder_text = "res://assets/sprites/..."
	_sprite_dir_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sprite_dir_input.text_changed.connect(func(_v: String): _mark_unsaved())
	gen_grid.add_child(_sprite_dir_input)

	_add_num_field(gen_grid, "Visual Scale", "visual_scale")
	_add_num_field(gen_grid, "Collision Radius (px)", "collision_radius_px")

	# --- ACTIVE COMBAT STATS ---
	_add_section_header(form_vbox, "Basic Combat Stats (Active Runtime Attributes)")
	var st_grid := GridContainer.new()
	st_grid.columns = 4
	st_grid.add_theme_constant_override("h_separation", 10)
	st_grid.add_theme_constant_override("v_separation", 6)
	form_vbox.add_child(st_grid)

	_add_num_field(st_grid, "Max HP", "max_hp")
	_add_num_field(st_grid, "ATK", "atk")
	_add_num_field(st_grid, "Attack Range (Units)", "attack_range")
	_add_num_field(st_grid, "Attack Interval (s)", "attack_interval")
	_add_num_field(st_grid, "Move Speed (Units/s)", "move_speed")
	_add_num_field(st_grid, "Projectile Speed", "projectile_speed")
	_add_num_field(st_grid, "Windup Time (s)", "attack_windup_time")
	_add_num_field(st_grid, "Recovery Time (s)", "attack_recovery_time")

	# --- COMBAT ATTRIBUTES ---
	_add_section_header(form_vbox, "Combat Attributes")
	var at_grid := GridContainer.new()
	at_grid.columns = 4
	at_grid.add_theme_constant_override("h_separation", 10)
	at_grid.add_theme_constant_override("v_separation", 6)
	form_vbox.add_child(at_grid)

	at_grid.add_child(_make_field_label("Unit Class"))
	_class_opt = OptionButton.new()
	_class_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in [
		CombatEnums.UnitClass.FIGHTER,
		CombatEnums.UnitClass.ARCHER,
		CombatEnums.UnitClass.MAGE,
		CombatEnums.UnitClass.GUARDIAN,
		CombatEnums.UnitClass.ASSASSIN,
		CombatEnums.UnitClass.BOSS,
	]:
		_class_opt.add_item(CombatEnums.unit_class_name(c), int(c))
	_class_opt.item_selected.connect(func(_s: int): _mark_unsaved())
	at_grid.add_child(_class_opt)

	at_grid.add_child(_make_field_label("Attack Type"))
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
	_atk_opt.item_selected.connect(func(_s: int): _mark_unsaved())
	at_grid.add_child(_atk_opt)

	at_grid.add_child(_make_field_label("Defense Type"))
	_def_opt = OptionButton.new()
	_def_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for d in [
		CombatEnums.DefenseType.LIGHT,
		CombatEnums.DefenseType.MEDIUM,
		CombatEnums.DefenseType.HEAVY,
		CombatEnums.DefenseType.ARCANE,
	]:
		_def_opt.add_item(CombatEnums.defense_type_name(d), int(d))
	_def_opt.item_selected.connect(func(_s: int): _mark_unsaved())
	at_grid.add_child(_def_opt)

	at_grid.add_child(_make_field_label("Preferred Position"))
	_pos_opt = OptionButton.new()
	_pos_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pos_opt.add_item("Front", int(CombatEnums.CombatPosition.FRONT))
	_pos_opt.add_item("Middle", int(CombatEnums.CombatPosition.MIDDLE))
	_pos_opt.add_item("Back", int(CombatEnums.CombatPosition.BACK))
	_pos_opt.item_selected.connect(func(_s: int): _mark_unsaved())
	at_grid.add_child(_pos_opt)

	at_grid.add_child(_make_field_label("Target Selection"))
	_target_opt = OptionButton.new()
	_target_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_opt.add_item("Nearest Opponent (Universal AI)")
	_target_opt.set_item_metadata(0, "NEAREST")
	_target_opt.item_selected.connect(func(_s: int): _mark_unsaved())
	at_grid.add_child(_target_opt)

	at_grid.add_child(_make_field_label("Ranged Projectile"))
	_ranged_chk = CheckBox.new()
	_ranged_chk.text = "Fires Projectile"
	_ranged_chk.toggled.connect(func(_on: bool): _mark_unsaved())
	at_grid.add_child(_ranged_chk)

	# --- BOSS SKILLS & CONDITIONAL ROTATION (T03-01) ---
	var bs_hdr_row := HBoxContainer.new()
	form_vbox.add_child(bs_hdr_row)
	var bs_hdr := Label.new()
	bs_hdr.text = "Boss Skills & Conditional Rotation (T03-01)"
	bs_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bs_hdr.add_theme_font_size_override("font_size", 13)
	bs_hdr.add_theme_color_override("font_color", Color("#F5C249"))
	bs_hdr_row.add_child(bs_hdr)
	_add_boss_skill_btn = _make_action_btn("+ Add Boss Skill", Color("#25966B"), _on_add_boss_skill)
	_add_boss_skill_btn.custom_minimum_size = Vector2(126, 26)
	bs_hdr_row.add_child(_add_boss_skill_btn)

	_boss_skills_vbox = VBoxContainer.new()
	_boss_skills_vbox.add_theme_constant_override("separation", 6)
	form_vbox.add_child(_boss_skills_vbox)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color("#67D6A3"))
	right_v.add_child(_status_lbl)

	_build_sub_dialogs()

func _make_sub_panel(bg: Color, border: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_border_width_all(1)
	st.border_color = border
	st.set_corner_radius_all(8)
	st.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", st)
	return p

func _make_action_btn(txt: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(92, 30)
	b.add_theme_font_size_override("font_size", 11)
	var st := StyleBoxFlat.new()
	st.bg_color = col
	st.set_corner_radius_all(6)
	b.add_theme_stylebox_override("normal", st)
	b.pressed.connect(cb)
	return b

func _add_section_header(parent: VBoxContainer, txt: String) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color("#F2A8B5"))
	parent.add_child(lbl)

func _make_field_label(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color("#DDD6E8"))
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

func _select_enemy(e: UnitData) -> void:
	_selected_enemy = e
	_working_enemy = e.clone_unit_data() if e != null else null
	_has_unsaved = false
	_populate_form()

func _populate_form() -> void:
	if _working_enemy == null:
		return
	var u: UnitData = _working_enemy
	var editable: bool = u.is_custom_config
	var sym: String = CombatEnums.enemy_tier_symbol(u.enemy_tier)
	var type_tag := "CUSTOM (Editable)" if editable else "ORIGINAL (Read-Only — Click Duplicate to Edit)"
	_header_title_lbl.text = "%s %s" % [sym, u.display_name]
	_header_meta_lbl.text = "Enemy ID: %s  •  Tier: %s  •  %s" % [u.unit_id, CombatEnums.enemy_tier_name(u.enemy_tier), type_tag]
	_unsaved_lbl.visible = false

	_save_btn.disabled = not editable
	_load_btn.disabled = not editable
	_del_btn.disabled = not editable
	_apply_tier_btn.disabled = not editable

	_name_input.text = u.display_name
	_name_input.editable = editable
	_select_opt_by_id(_tier_opt, int(u.enemy_tier))
	_tier_opt.disabled = not editable

	var sh_id := u.visual_shape_id if not u.visual_shape_id.is_empty() else "chibi"
	var sh_sel := 0
	for i in range(_shape_opt.item_count):
		if str(_shape_opt.get_item_metadata(i)) == sh_id:
			sh_sel = i
			break
	_shape_opt.select(sh_sel)
	_shape_opt.disabled = not editable

	_sprite_dir_input.text = u.sprite_frames_dir
	_sprite_dir_input.editable = editable

	_select_opt_by_id(_class_opt, int(u.unit_class))
	_class_opt.disabled = not editable
	_select_opt_by_id(_atk_opt, int(u.attack_type))
	_atk_opt.disabled = not editable
	_select_opt_by_id(_def_opt, int(u.defense_type))
	_def_opt.disabled = not editable
	_select_opt_by_id(_pos_opt, int(u.combat_position))
	_pos_opt.disabled = not editable
	_target_opt.select(0)
	_target_opt.disabled = not editable
	_ranged_chk.button_pressed = u.is_ranged_projectile
	_ranged_chk.disabled = not editable

	var col_r: float = u.collision_radius_px if u.collision_radius_px > 0.0 else 38.0
	var interval: float = 1.0 / maxf(0.05, u.attack_speed)
	_set_num("visual_scale", "%.2f" % u.visual_scale, editable)
	_set_num("collision_radius_px", "%.1f" % col_r, editable)
	_set_num("max_hp", "%.0f" % u.max_hp, editable)
	_set_num("atk", "%.1f" % u.atk, editable)
	_set_num("attack_range", "%.2f" % u.attack_range, editable)
	_set_num("attack_interval", "%.2f" % interval, editable)
	_set_num("move_speed", "%.2f" % u.move_speed, editable)
	_set_num("projectile_speed", "%.1f" % u.projectile_speed, editable)
	_set_num("attack_windup_time", "%.2f" % u.attack_windup_time, editable)
	_set_num("attack_recovery_time", "%.2f" % u.attack_recovery_time, editable)
	if _add_boss_skill_btn != null:
		_add_boss_skill_btn.disabled = not editable
	_rebuild_boss_skills_list()

func _on_add_boss_skill() -> void:
	if _working_enemy == null or not _working_enemy.is_custom_config:
		return
	var sk := BossSkillData.new()
	var n := _working_enemy.boss_skills.size() + 1
	sk.skill_id = "boss_skill_%02d" % n
	sk.skill_name = "Boss Skill %d" % n
	sk.rotation_order = n
	_working_enemy.boss_skills.append(sk)
	_mark_unsaved()
	_rebuild_boss_skills_list()

func _rebuild_boss_skills_list() -> void:
	if _boss_skills_vbox == null or _working_enemy == null:
		return
	for c in _boss_skills_vbox.get_children():
		_boss_skills_vbox.remove_child(c)
		c.queue_free()
	var editable: bool = _working_enemy.is_custom_config
	var skills: Array[BossSkillData] = _working_enemy.boss_skills
	if skills.is_empty():
		var empty_l := Label.new()
		empty_l.text = "No Boss Skills configured (standard enemy uses Normal Attack only)."
		empty_l.add_theme_font_size_override("font_size", 11)
		empty_l.add_theme_color_override("font_color", Color("#9B95AB"))
		_boss_skills_vbox.add_child(empty_l)
		return

	for idx in range(skills.size()):
		var sk: BossSkillData = skills[idx]
		var s_idx := idx
		var card := _make_sub_panel(Color(0.16, 0.13, 0.22, 0.96), Color("#6E4B64"))
		_boss_skills_vbox.add_child(card)
		var cv := VBoxContainer.new(); cv.add_theme_constant_override("separation", 4); card.add_child(cv)

		# Row 1: Enabled, Name, ID, Reorder, Duplicate, Remove
		var r1 := HBoxContainer.new(); r1.add_theme_constant_override("separation", 6); cv.add_child(r1)
		var en_chk := CheckBox.new(); en_chk.button_pressed = sk.enabled; en_chk.disabled = not editable
		en_chk.toggled.connect(func(on: bool): skills[s_idx].enabled = on; _mark_unsaved()); r1.add_child(en_chk)
		var name_in := LineEdit.new(); name_in.text = sk.skill_name; name_in.custom_minimum_size = Vector2(150, 24); name_in.editable = editable
		name_in.text_changed.connect(func(v: String): skills[s_idx].skill_name = v; _mark_unsaved()); r1.add_child(name_in)
		var id_in := LineEdit.new(); id_in.text = sk.skill_id; id_in.custom_minimum_size = Vector2(126, 24); id_in.editable = editable
		id_in.text_changed.connect(func(v: String): skills[s_idx].skill_id = v.strip_edges(); _mark_unsaved()); r1.add_child(id_in)
		var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r1.add_child(sp)
		if editable:
			var up_b := Button.new(); up_b.text = "▲"; up_b.custom_minimum_size = Vector2(24, 22); up_b.disabled = (idx == 0)
			up_b.pressed.connect(func():
				var tmp := skills[s_idx]; skills[s_idx] = skills[s_idx - 1]; skills[s_idx - 1] = tmp
				for k in range(skills.size()): skills[k].rotation_order = k + 1
				_mark_unsaved(); _rebuild_boss_skills_list()
			); r1.add_child(up_b)
			var dn_b := Button.new(); dn_b.text = "▼"; dn_b.custom_minimum_size = Vector2(24, 22); dn_b.disabled = (idx == skills.size() - 1)
			dn_b.pressed.connect(func():
				var tmp := skills[s_idx]; skills[s_idx] = skills[s_idx + 1]; skills[s_idx + 1] = tmp
				for k in range(skills.size()): skills[k].rotation_order = k + 1
				_mark_unsaved(); _rebuild_boss_skills_list()
			); r1.add_child(dn_b)
			var dup_b := Button.new(); dup_b.text = "+Copy"; dup_b.custom_minimum_size = Vector2(46, 22); dup_b.add_theme_font_size_override("font_size", 10)
			dup_b.pressed.connect(func():
				var cp := skills[s_idx].clone()
				cp.skill_id = "%s_copy_%d" % [cp.skill_id, skills.size() + 1]
				cp.skill_name = "%s (Copy)" % cp.skill_name
				skills.insert(s_idx + 1, cp)
				_mark_unsaved(); _rebuild_boss_skills_list()
			); r1.add_child(dup_b)
			var rm_b := Button.new(); rm_b.text = "✕"; rm_b.custom_minimum_size = Vector2(24, 22)
			rm_b.pressed.connect(func():
				skills.remove_at(s_idx); _mark_unsaved(); _rebuild_boss_skills_list()
			); r1.add_child(rm_b)

		# Row 2: Trigger Type, Trigger Value, Priority, Area Type, Target Policy
		var r2 := HBoxContainer.new(); r2.add_theme_constant_override("separation", 6); cv.add_child(r2)
		var tr_opt := OptionButton.new(); tr_opt.custom_minimum_size = Vector2(106, 24)
		for tt in [CombatEnums.BossTriggerType.ROTATION, CombatEnums.BossTriggerType.HP_THRESHOLD, CombatEnums.BossTriggerType.TIMER]:
			tr_opt.add_item(CombatEnums.boss_trigger_name(tt), int(tt))
		tr_opt.select(maxi(0, tr_opt.get_item_index(int(sk.trigger_type)))); tr_opt.disabled = not editable
		tr_opt.item_selected.connect(func(s: int): skills[s_idx].trigger_type = tr_opt.get_item_id(s) as CombatEnums.BossTriggerType; _mark_unsaved()); r2.add_child(tr_opt)

		r2.add_child(_make_field_label("Val:"))
		var tv_in := LineEdit.new(); tv_in.text = "%.2f" % sk.trigger_value; tv_in.custom_minimum_size = Vector2(48, 24); tv_in.editable = editable
		tv_in.text_changed.connect(func(v: String): if v.is_valid_float(): skills[s_idx].trigger_value = float(v); _mark_unsaved()); r2.add_child(tv_in)

		r2.add_child(_make_field_label("Prio:"))
		var pr_in := LineEdit.new(); pr_in.text = str(sk.priority); pr_in.custom_minimum_size = Vector2(40, 24); pr_in.editable = editable
		pr_in.text_changed.connect(func(v: String): if v.is_valid_int(): skills[s_idx].priority = int(v); _mark_unsaved()); r2.add_child(pr_in)

		var ar_opt := OptionButton.new(); ar_opt.custom_minimum_size = Vector2(118, 24)
		for at in [CombatEnums.BossAreaType.CIRCLE, CombatEnums.BossAreaType.LINE, CombatEnums.BossAreaType.MULTI_CIRCLE, CombatEnums.BossAreaType.FULL_BATTLEFIELD]:
			ar_opt.add_item(CombatEnums.boss_area_name(at), int(at))
		ar_opt.select(maxi(0, ar_opt.get_item_index(int(sk.attack_area_type)))); ar_opt.disabled = not editable
		ar_opt.item_selected.connect(func(s: int): skills[s_idx].attack_area_type = ar_opt.get_item_id(s) as CombatEnums.BossAreaType; _mark_unsaved()); r2.add_child(ar_opt)

		var tp_opt := OptionButton.new(); tp_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for tp in [CombatEnums.BossTargetPolicy.SELF_AROUND, CombatEnums.BossTargetPolicy.PRIMARY_TARGET, CombatEnums.BossTargetPolicy.BACKLINE_PRIORITY, CombatEnums.BossTargetPolicy.ALL_OPPONENTS]:
			tp_opt.add_item(CombatEnums.boss_target_policy_name(tp), int(tp))
		tp_opt.select(maxi(0, tp_opt.get_item_index(int(sk.target_selection)))); tp_opt.disabled = not editable
		tp_opt.item_selected.connect(func(s: int): skills[s_idx].target_selection = tp_opt.get_item_id(s) as CombatEnums.BossTargetPolicy; _mark_unsaved()); r2.add_child(tp_opt)

		# Row 3: Cast, Recov, Mult, Size, Repeat, Interruptible
		var r3 := HBoxContainer.new(); r3.add_theme_constant_override("separation", 6); cv.add_child(r3)
		r3.add_child(_make_field_label("Cast:"))
		var cs_in := LineEdit.new(); cs_in.text = "%.1f" % sk.cast_time; cs_in.custom_minimum_size = Vector2(42, 22); cs_in.editable = editable
		cs_in.text_changed.connect(func(v: String): if v.is_valid_float(): skills[s_idx].cast_time = maxf(0.2, float(v)); _mark_unsaved()); r3.add_child(cs_in)
		r3.add_child(_make_field_label("Rec:"))
		var rc_in := LineEdit.new(); rc_in.text = "%.1f" % sk.recovery_time; rc_in.custom_minimum_size = Vector2(42, 22); rc_in.editable = editable
		rc_in.text_changed.connect(func(v: String): if v.is_valid_float(): skills[s_idx].recovery_time = maxf(0.1, float(v)); _mark_unsaved()); r3.add_child(rc_in)
		r3.add_child(_make_field_label("DmgX:"))
		var dm_in := LineEdit.new(); dm_in.text = "%.2f" % sk.damage_multiplier; dm_in.custom_minimum_size = Vector2(46, 22); dm_in.editable = editable
		dm_in.text_changed.connect(func(v: String): if v.is_valid_float(): skills[s_idx].damage_multiplier = maxf(0.0, float(v)); _mark_unsaved()); r3.add_child(dm_in)
		r3.add_child(_make_field_label("Size:"))
		var sz_in := LineEdit.new(); sz_in.text = "%.1f" % sk.attack_area_size; sz_in.custom_minimum_size = Vector2(44, 22); sz_in.editable = editable
		sz_in.text_changed.connect(func(v: String): if v.is_valid_float(): skills[s_idx].attack_area_size = maxf(0.4, float(v)); _mark_unsaved()); r3.add_child(sz_in)
		var rep_chk := CheckBox.new(); rep_chk.text = "Repeat"; rep_chk.button_pressed = sk.repeat_condition; rep_chk.disabled = not editable
		rep_chk.toggled.connect(func(on: bool): skills[s_idx].repeat_condition = on; _mark_unsaved()); r3.add_child(rep_chk)
		var int_chk := CheckBox.new(); int_chk.text = "Interruptible"; int_chk.button_pressed = sk.interruptible; int_chk.disabled = not editable
		int_chk.toggled.connect(func(on: bool): skills[s_idx].interruptible = on; _mark_unsaved()); r3.add_child(int_chk)

func _select_opt_by_id(opt: OptionButton, id_val: int) -> void:
	var idx := opt.get_item_index(id_val)
	opt.select(idx if idx >= 0 else 0)

func _set_num(key: String, txt: String, editable: bool) -> void:
	if _num_fields.has(key):
		var le: LineEdit = _num_fields[key]
		le.text = txt
		le.editable = editable

func _mark_unsaved() -> void:
	if _working_enemy != null and _working_enemy.is_custom_config:
		_has_unsaved = true
		_unsaved_lbl.visible = true

func _read_form_into_working() -> Dictionary:
	if _working_enemy == null:
		return { "ok": false, "error": "No enemy selected." }
	for k in _num_fields.keys():
		var le: LineEdit = _num_fields[k]
		if le.editable and not le.text.strip_edges().is_valid_float():
			return { "ok": false, "error": "Invalid number in field '%s'." % k }

	var u: UnitData = _working_enemy
	u.display_name = _name_input.text.strip_edges()
	u.enemy_tier = _tier_opt.get_selected_id() as CombatEnums.EnemyTier
	var sh_meta := str(_shape_opt.get_item_metadata(_shape_opt.selected))
	u.visual_shape_id = "" if sh_meta == "chibi" else sh_meta
	u.sprite_frames_dir = _sprite_dir_input.text.strip_edges()
	u.visual_scale = float((_num_fields["visual_scale"] as LineEdit).text)
	u.collision_radius_px = float((_num_fields["collision_radius_px"] as LineEdit).text)
	u.max_hp = float((_num_fields["max_hp"] as LineEdit).text)
	u.atk = float((_num_fields["atk"] as LineEdit).text)
	u.attack_range = float((_num_fields["attack_range"] as LineEdit).text)
	var interval: float = float((_num_fields["attack_interval"] as LineEdit).text)
	if interval <= 0.05:
		return { "ok": false, "error": "Attack Interval must be > 0.05s." }
	u.attack_speed = 1.0 / interval
	u.move_speed = float((_num_fields["move_speed"] as LineEdit).text)
	u.projectile_speed = float((_num_fields["projectile_speed"] as LineEdit).text)
	u.attack_windup_time = float((_num_fields["attack_windup_time"] as LineEdit).text)
	u.attack_recovery_time = float((_num_fields["attack_recovery_time"] as LineEdit).text)
	u.unit_class = _class_opt.get_selected_id() as CombatEnums.UnitClass
	u.attack_type = _atk_opt.get_selected_id() as CombatEnums.AttackType
	u.defense_type = _def_opt.get_selected_id() as CombatEnums.DefenseType
	u.combat_position = _pos_opt.get_selected_id() as CombatEnums.CombatPosition
	u.target_behavior = str(_target_opt.get_item_metadata(_target_opt.selected))
	u.is_ranged_projectile = _ranged_chk.button_pressed

	var errs := enemy_config_manager.validate_enemy_dict(enemy_config_manager.serialize_enemy(u), registry, not u.is_custom_config)
	if not errs.is_empty():
		return { "ok": false, "error": " | ".join(errs) }
	return { "ok": true }

func _set_status(msg: String, is_error: bool = false) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", Color("#FF7B7B") if is_error else Color("#67D6A3"))

func _refresh_library_list() -> void:
	for k in _src_filter_btns.keys():
		var b: Button = _src_filter_btns[k]
		var st := StyleBoxFlat.new()
		st.bg_color = Color("#593246") if k == _source_filter else Color(0.14, 0.12, 0.19, 0.9)
		st.set_corner_radius_all(5)
		b.add_theme_stylebox_override("normal", st)
	for k in _tier_filter_btns.keys():
		var b: Button = _tier_filter_btns[k]
		var st := StyleBoxFlat.new()
		st.bg_color = Color("#46356B") if k == _tier_filter else Color(0.14, 0.12, 0.19, 0.9)
		st.set_corner_radius_all(5)
		b.add_theme_stylebox_override("normal", st)

	for c in _lib_list_vbox.get_children():
		c.queue_free()
	if registry == null:
		return

	for e in registry.get_all_enemies():
		if _source_filter == SourceFilter.ORIGINAL and e.is_custom_config:
			continue
		if _source_filter == SourceFilter.CUSTOM and not e.is_custom_config:
			continue
		if _tier_filter >= 0 and int(e.enemy_tier) != _tier_filter:
			continue

		var is_sel := (_selected_enemy != null and _selected_enemy.unit_id == e.unit_id)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 46)
		btn.text = ""
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.24, 0.16, 0.28, 0.96) if is_sel else Color(0.14, 0.11, 0.18, 0.94)
		st.set_border_width_all(2 if is_sel else 1)
		st.border_color = Color("#FFFFFF") if is_sel else (Color("#E06C88") if e.is_custom_config else Color("#3E5468"))
		st.set_corner_radius_all(6)
		btn.add_theme_stylebox_override("normal", st)

		var h := HBoxContainer.new()
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 8; h.offset_right = -8; h.offset_top = 4; h.offset_bottom = -4
		h.add_theme_constant_override("separation", 8)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(h)

		var sym_lbl := Label.new()
		sym_lbl.text = CombatEnums.enemy_tier_symbol(e.enemy_tier)
		sym_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sym_lbl.add_theme_font_size_override("font_size", 18 if e.enemy_tier == CombatEnums.EnemyTier.BOSS else (14 if e.enemy_tier == CombatEnums.EnemyTier.MEDIUM else 11))
		sym_lbl.add_theme_color_override("font_color", CombatEnums.enemy_tier_color(e.enemy_tier))
		sym_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(sym_lbl)

		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(tv)

		var n_lbl := Label.new()
		n_lbl.text = e.display_name
		n_lbl.add_theme_font_size_override("font_size", 12)
		n_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
		n_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(n_lbl)

		var sub := Label.new()
		sub.text = "[%s] %s • HP %.0f • ATK %.0f • R %.1f" % [
			"CUSTOM" if e.is_custom_config else "ORIG",
			CombatEnums.enemy_tier_name(e.enemy_tier),
			e.max_hp,
			e.atk,
			e.attack_range,
		]
		sub.add_theme_font_size_override("font_size", 10)
		sub.add_theme_color_override("font_color", Color("#F5B8C8") if e.is_custom_config else Color("#A5C5DB"))
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(sub)

		btn.pressed.connect(func():
			_select_enemy(e)
			_refresh_library_list()
		)
		_lib_list_vbox.add_child(btn)

func _on_create_enemy_pressed() -> void:
	var tier: CombatEnums.EnemyTier = (_tier_filter as CombatEnums.EnemyTier) if _tier_filter >= 0 else CombatEnums.EnemyTier.SMALL
	var res := enemy_config_manager.create_new_enemy("Custom %s" % CombatEnums.enemy_tier_name(tier), tier, registry)
	if res.get("ok", false):
		var nu: UnitData = res["enemy"]
		_select_enemy(nu)
		_refresh_library_list()
		enemy_library_changed.emit()
		_set_status("Created Custom Enemy '%s' (%s)." % [nu.display_name, nu.unit_id], false)
	else:
		_set_status(str(res.get("error", "Create failed")), true)

func _on_apply_tier_defaults() -> void:
	if _working_enemy == null or not _working_enemy.is_custom_config:
		return
	var tier: CombatEnums.EnemyTier = _tier_opt.get_selected_id() as CombatEnums.EnemyTier
	EnemyConfigManager.apply_tier_defaults(_working_enemy, tier)
	_populate_form()
	_mark_unsaved()
	_set_status("Applied %s Tier defaults (you can customize any stat freely)." % CombatEnums.enemy_tier_name(tier), false)

func _on_duplicate_pressed() -> void:
	if _working_enemy == null:
		return
	var res := enemy_config_manager.duplicate_enemy(_working_enemy, registry)
	if res.get("ok", false):
		var nu: UnitData = res["enemy"]
		_select_enemy(nu)
		_refresh_library_list()
		enemy_library_changed.emit()
		_set_status("Duplicated as Custom Enemy '%s' (%s)." % [nu.display_name, nu.unit_id], false)
	else:
		_set_status(str(res.get("error", "Duplicate failed")), true)

func _on_save_pressed() -> void:
	var rr := _read_form_into_working()
	if not rr.get("ok", false):
		_set_status(str(rr.get("error", "Validation failed")), true)
		return
	var sr := enemy_config_manager.save_enemy(_working_enemy, registry)
	if sr.get("ok", false):
		_selected_enemy = _working_enemy.clone_unit_data()
		registry.register_custom_enemy(_selected_enemy)
		_has_unsaved = false
		_unsaved_lbl.visible = false
		_populate_form()
		_refresh_library_list()
		enemy_library_changed.emit()
		_set_status("Saved Custom Enemy '%s' to user://enemy_configs/." % _selected_enemy.unit_id, false)
	else:
		_set_status(str(sr.get("error", "Save failed")), true)

func _on_save_as_pressed() -> void:
	var rr := _read_form_into_working()
	if not rr.get("ok", false):
		_set_status(str(rr.get("error", "Validation failed")), true)
		return
	var new_name: String = _working_enemy.display_name.strip_edges() + " (Copy)"
	var sr := enemy_config_manager.save_as_new(_working_enemy, new_name, registry)
	if sr.get("ok", false):
		var nu: UnitData = sr["enemy"]
		_select_enemy(nu)
		_refresh_library_list()
		enemy_library_changed.emit()
		_set_status("Saved As new Custom Enemy '%s' (%s)." % [nu.display_name, nu.unit_id], false)
	else:
		_set_status(str(sr.get("error", "Save As failed")), true)

func _on_reload_pressed() -> void:
	if _working_enemy == null or not _working_enemy.is_custom_config:
		return
	var lr := enemy_config_manager.load_enemy_by_id(_working_enemy.unit_id, registry)
	if lr.get("ok", false):
		_select_enemy(lr["enemy"])
		_refresh_library_list()
		_set_status("Reloaded saved config from disk.", false)
	else:
		_set_status(str(lr.get("error", "Reload failed")), true)

func _on_export_pressed() -> void:
	if _working_enemy == null:
		return
	var er := enemy_config_manager.export_enemy_json(_working_enemy, registry)
	if er.get("ok", false):
		_export_path_lbl.text = "Exported to: %s" % str(er.get("global_path", er.get("path", "")))
		_export_text.text = str(er.get("json", ""))
		_export_overlay.visible = true
		_set_status("Exported Enemy JSON cleanly.", false)
	else:
		_set_status(str(er.get("error", "Export failed")), true)

func _on_delete_pressed() -> void:
	if _selected_enemy == null or not _selected_enemy.is_custom_config:
		return
	var refs: Array[String] = enemy_config_manager.find_referencing_enemy_sets(_selected_enemy.unit_id, enemy_set_manager)
	if refs.is_empty():
		_delete_msg_lbl.text = "Delete Custom Enemy '%s' (%s)?\nThis action cannot be undone." % [_selected_enemy.display_name, _selected_enemy.unit_id]
	else:
		_delete_msg_lbl.text = "WARNING: '%s' is referenced by Enemy Set(s):\n%s\n\nDelete anyway?" % [_selected_enemy.display_name, ", ".join(refs)]
	_delete_overlay.visible = true

func _on_confirm_delete() -> void:
	_delete_overlay.visible = false
	if _selected_enemy == null:
		return
	var del_id := _selected_enemy.unit_id
	if enemy_config_manager.delete_enemy(del_id, registry):
		var all := registry.get_all_enemies()
		_select_enemy(all[0] if not all.is_empty() else null)
		_refresh_library_list()
		enemy_library_changed.emit()
		_set_status("Deleted Custom Enemy '%s'." % del_id, false)

func _on_confirm_import() -> void:
	var res := enemy_config_manager.import_enemy_json(_import_text.text, registry)
	if res.get("ok", false):
		_import_overlay.visible = false
		var nu: UnitData = res["enemy"]
		_select_enemy(nu)
		_refresh_library_list()
		enemy_library_changed.emit()
		_set_status("Imported Custom Enemy '%s' (%s)." % [nu.display_name, nu.unit_id], false)
	else:
		_set_status(str(res.get("error", "Import failed")), true)

func _build_sub_dialogs() -> void:
	# Delete Confirmation
	_delete_overlay = Control.new()
	_delete_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_delete_overlay.visible = false
	add_child(_delete_overlay)
	var d_dim := ColorRect.new()
	d_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d_dim.color = Color(0, 0, 0, 0.68)
	_delete_overlay.add_child(d_dim)
	var d_c := CenterContainer.new()
	d_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_delete_overlay.add_child(d_c)
	var d_card := _make_sub_panel(Color("#241B2E"), Color("#E05A5A"))
	d_card.custom_minimum_size = Vector2(440, 175)
	d_c.add_child(d_card)
	var dv := VBoxContainer.new()
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	dv.add_theme_constant_override("separation", 12)
	d_card.add_child(dv)
	_delete_msg_lbl = Label.new()
	_delete_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_delete_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_delete_msg_lbl)
	var dbtns := HBoxContainer.new()
	dbtns.alignment = BoxContainer.ALIGNMENT_CENTER
	dbtns.add_theme_constant_override("separation", 12)
	dv.add_child(dbtns)
	dbtns.add_child(_make_action_btn("Cancel", Color("#3C455C"), func(): _delete_overlay.visible = false))
	dbtns.add_child(_make_action_btn("Confirm Delete", Color("#C84B5A"), _on_confirm_delete))

	# Import Dialog
	_import_overlay = Control.new()
	_import_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_import_overlay.visible = false
	add_child(_import_overlay)
	var i_dim := ColorRect.new()
	i_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	i_dim.color = Color(0, 0, 0, 0.68)
	_import_overlay.add_child(i_dim)
	var i_c := CenterContainer.new()
	i_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_import_overlay.add_child(i_c)
	var i_card := _make_sub_panel(Color("#1D192B"), Color("#63B2D6"))
	i_card.custom_minimum_size = Vector2(580, 380)
	i_c.add_child(i_card)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 8)
	i_card.add_child(iv)
	var ilbl := Label.new()
	ilbl.text = "Import Custom Enemy JSON (File Path OR Paste JSON)"
	iv.add_child(ilbl)
	_import_text = TextEdit.new()
	_import_text.placeholder_text = "user://enemy_configs/exports/green_slime_export.json  OR  paste JSON..."
	_import_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	iv.add_child(_import_text)
	var ibtns := HBoxContainer.new()
	ibtns.alignment = BoxContainer.ALIGNMENT_END
	ibtns.add_theme_constant_override("separation", 10)
	iv.add_child(ibtns)
	ibtns.add_child(_make_action_btn("Cancel", Color("#3C455C"), func(): _import_overlay.visible = false))
	ibtns.add_child(_make_action_btn("Import Enemy", Color("#25966B"), _on_confirm_import))

	# Export Preview
	_export_overlay = Control.new()
	_export_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_export_overlay.visible = false
	add_child(_export_overlay)
	var e_dim := ColorRect.new()
	e_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	e_dim.color = Color(0, 0, 0, 0.68)
	_export_overlay.add_child(e_dim)
	var e_c := CenterContainer.new()
	e_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_export_overlay.add_child(e_c)
	var e_card := _make_sub_panel(Color("#1D192B"), Color("#25966B"))
	e_card.custom_minimum_size = Vector2(600, 420)
	e_c.add_child(e_card)
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 8)
	e_card.add_child(ev)
	_export_path_lbl = Label.new()
	_export_path_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_export_path_lbl.add_theme_color_override("font_color", Color("#67D6A3"))
	ev.add_child(_export_path_lbl)
	_export_text = TextEdit.new()
	_export_text.editable = false
	_export_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ev.add_child(_export_text)
	ev.add_child(_make_action_btn("Done", Color("#25966B"), func(): _export_overlay.visible = false))
