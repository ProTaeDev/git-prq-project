class_name StageEditorModal
extends Control
## PvE Stage & Wave Editor Modal (T02-12 — Core Development Tool on develop-2D).
## - Left Panel: Stage Library (Built-in `test_slime_invasion_01` + Custom Stages) + Create + Import JSON/Bundle
## - Right Panel: General Config, Carry Over Rules (HP / Cost / Dead Revival / Buff-Debuff / Transition Delay),
##   Top-to-Bottom Sequential Wave List with Tier Symbols, Enemy Counts, Add/Remove/Duplicate/Reorder Wave,
##   Direct "Edit Enemy Set" jump, "▶ Test Selected Wave", "▶ Play Test Stage", Individual & Complete Bundle Export!

signal stage_library_changed()
signal play_stage_requested(stage_dict: Dictionary, single_wave_index: int)
signal open_enemy_set_requested(set_id: String)

var registry: GameDataRegistry
var enemy_config_manager: EnemyConfigManager
var enemy_set_manager: EnemySetManager
var stage_config_manager: StageConfigManager

var _selected_stage_id: String = ""
var _working_stage: Dictionary = {}
var _has_unsaved: bool = false

var _lib_list_vbox: VBoxContainer
var _hdr_title_lbl: Label
var _hdr_meta_lbl: Label
var _unsaved_lbl: Label
var _summary_lbl: Label
var _status_lbl: Label

var _dup_btn: Button
var _save_btn: Button
var _exp_stage_btn: Button
var _exp_bundle_btn: Button
var _del_btn: Button
var _play_btn: Button

var _name_input: LineEdit
var _stage_type_opt: OptionButton
var _desc_input: LineEdit
var _dur_input: LineEdit
var _px_input: LineEdit
var _cont_blocks_chk: CheckBox
var _block_gap_input: LineEdit
var _travel_spd_input: LineEdit
var _co_hp_chk: CheckBox
var _co_cost_chk: CheckBox
var _co_revive_chk: CheckBox
var _co_buff_chk: CheckBox
var _co_delay_input: LineEdit
var _ovr_move_chk: CheckBox
var _ovr_atk_chk: CheckBox
var _ovr_skill_chk: CheckBox
var _ovr_inf_hp_chk: CheckBox

var _waves_vbox: VBoxContainer
var _add_wave_btn: Button

var _delete_overlay: Control
var _delete_msg_lbl: Label
var _import_overlay: Control
var _import_text: TextEdit
var _import_err_lbl: Label
var _export_overlay: Control
var _export_path_lbl: Label
var _export_text: TextEdit

func setup(
	p_registry: GameDataRegistry,
	p_enemy_cfg: EnemyConfigManager,
	p_set_mgr: EnemySetManager,
	p_stage_mgr: StageConfigManager
) -> void:
	registry = p_registry
	enemy_config_manager = p_enemy_cfg
	enemy_set_manager = p_set_mgr
	stage_config_manager = p_stage_mgr
	_build_ui()

func open_for_stage(stage_id: String = "") -> void:
	var target: Dictionary = {}
	if not stage_id.is_empty():
		target = stage_config_manager.get_stage_by_id(stage_id)
	if target.is_empty():
		var all := stage_config_manager.get_all_stages()
		if not all.is_empty():
			target = all[0]
	_select_stage(target)
	_refresh_library_list()
	_set_status("", false)
	visible = true

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new(); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); dim.color = Color(0.02, 0.02, 0.05, 0.84); add_child(dim)
	var center := CenterContainer.new(); center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(center)

	var modal := PanelContainer.new()
	modal.custom_minimum_size = Vector2(1150, 640)
	var mst := StyleBoxFlat.new()
	mst.bg_color = Color("#171422")
	mst.set_border_width_all(2)
	mst.border_color = Color("#8E5CD6")
	mst.set_corner_radius_all(12)
	mst.set_content_margin_all(14)
	modal.add_theme_stylebox_override("panel", mst)
	center.add_child(modal)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	modal.add_child(outer)

	# TOP BAR
	var top := HBoxContainer.new()
	outer.add_child(top)
	var title := Label.new()
	title.text = "PvE Stage & Wave Editor (T02-12)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color("#F8F8F5"))
	top.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(90, 32)
	close_btn.pressed.connect(func(): visible = false)
	top.add_child(close_btn)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	outer.add_child(body)

	# LEFT: STAGE LIBRARY
	var left_p := _make_panel(Color(0.09, 0.08, 0.14, 0.96), Color("#3F315A"))
	left_p.custom_minimum_size = Vector2(285, 0)
	body.add_child(left_p)
	var lv := VBoxContainer.new(); lv.add_theme_constant_override("separation", 7); left_p.add_child(lv)

	var lh := Label.new()
	lh.text = "PvE Stage Library"
	lh.add_theme_font_size_override("font_size", 13)
	lh.add_theme_color_override("font_color", Color("#D2B4FF"))
	lv.add_child(lh)

	var lscroll := ScrollContainer.new(); lscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; lv.add_child(lscroll)
	_lib_list_vbox = VBoxContainer.new(); _lib_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _lib_list_vbox.add_theme_constant_override("separation", 5); lscroll.add_child(_lib_list_vbox)

	var l_act := HBoxContainer.new(); l_act.add_theme_constant_override("separation", 6); lv.add_child(l_act)
	l_act.add_child(_make_btn("+ Create Stage", Color("#25966B"), _on_create_stage, true))
	l_act.add_child(_make_btn("Import", Color("#2D4A5E"), func():
		_import_text.text = ""
		_import_err_lbl.text = ""
		_import_overlay.visible = true
	, false, 84))

	# RIGHT: STAGE & WAVE EDITOR
	var right_p := _make_panel(Color(0.10, 0.09, 0.16, 0.96), Color("#46356B"))
	right_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right_p)
	var rv := VBoxContainer.new(); rv.add_theme_constant_override("separation", 8); right_p.add_child(rv)

	var hr := HBoxContainer.new(); rv.add_child(hr)
	var hl := VBoxContainer.new(); hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hr.add_child(hl)
	_hdr_title_lbl = Label.new(); _hdr_title_lbl.add_theme_font_size_override("font_size", 16); _hdr_title_lbl.add_theme_color_override("font_color", Color.WHITE); hl.add_child(_hdr_title_lbl)
	_hdr_meta_lbl = Label.new(); _hdr_meta_lbl.add_theme_font_size_override("font_size", 11); _hdr_meta_lbl.add_theme_color_override("font_color", Color("#C4B4E3")); hl.add_child(_hdr_meta_lbl)
	_unsaved_lbl = Label.new(); _unsaved_lbl.text = "● Unsaved Changes"; _unsaved_lbl.visible = false; _unsaved_lbl.add_theme_font_size_override("font_size", 12); _unsaved_lbl.add_theme_color_override("font_color", Color("#F5C249")); hr.add_child(_unsaved_lbl)

	# Action Row
	var act := HBoxContainer.new(); act.add_theme_constant_override("separation", 6); rv.add_child(act)
	_dup_btn = _make_btn("Duplicate", Color("#4B3675"), _on_duplicate_stage)
	_save_btn = _make_btn("Save", Color("#25966B"), _on_save_stage)
	_exp_stage_btn = _make_btn("Export Stage", Color("#2D4A5E"), _on_export_stage, false, 104)
	_exp_bundle_btn = _make_btn("Export Bundle", Color("#245966"), _on_export_bundle, false, 110)
	_del_btn = _make_btn("Delete", Color("#9E3444"), _on_delete_stage, false, 78)
	_play_btn = _make_btn("▶ Play Test Stage", Color("#7953B5"), _on_play_stage, false, 146)
	for b in [_dup_btn, _save_btn, _exp_stage_btn, _exp_bundle_btn, _del_btn, _play_btn]:
		act.add_child(b)

	# General Row
	var g1 := HBoxContainer.new(); g1.add_theme_constant_override("separation", 8); rv.add_child(g1)
	g1.add_child(_lbl("Stage Name:")); _name_input = LineEdit.new(); _name_input.custom_minimum_size = Vector2(180, 26)
	_name_input.text_changed.connect(func(v: String): _working_stage["stage_name"] = v; _mark_unsaved()); g1.add_child(_name_input)
	g1.add_child(_lbl("Type:"))
	_stage_type_opt = OptionButton.new(); _stage_type_opt.custom_minimum_size = Vector2(114, 26)
	for st_t in [CombatEnums.StageType.ADVENTURE, CombatEnums.StageType.EXP_FARM, CombatEnums.StageType.MONEY_FARM]:
		_stage_type_opt.add_item(CombatEnums.stage_type_name(st_t), int(st_t))
	_stage_type_opt.item_selected.connect(func(sel: int):
		_working_stage["stage_type"] = _stage_type_opt.get_item_id(sel)
		_mark_unsaved()
	); g1.add_child(_stage_type_opt)
	g1.add_child(_lbl("Desc:")); _desc_input = LineEdit.new(); _desc_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc_input.text_changed.connect(func(v: String): _working_stage["description"] = v; _mark_unsaved()); g1.add_child(_desc_input)
	g1.add_child(_lbl("Timer(s):")); _dur_input = LineEdit.new(); _dur_input.custom_minimum_size = Vector2(52, 26)
	_dur_input.text_changed.connect(func(v: String):
		if v.strip_edges().is_valid_float():
			_working_stage["battle_duration"] = maxf(15.0, float(v.strip_edges()))
			_mark_unsaved()
	); g1.add_child(_dur_input)
	g1.add_child(_lbl("Player X:")); _px_input = LineEdit.new(); _px_input.custom_minimum_size = Vector2(56, 26)
	_px_input.text_changed.connect(func(v: String):
		if v.strip_edges().is_valid_float():
			_working_stage["player_spawn_x"] = float(v.strip_edges())
			_mark_unsaved()
	); g1.add_child(_px_input)

	# Continuous Battlefield & Travel Row (T03-02)
	var bf_row := HBoxContainer.new(); bf_row.add_theme_constant_override("separation", 10); rv.add_child(bf_row)
	_cont_blocks_chk = CheckBox.new(); _cont_blocks_chk.text = "Continuous Battle Blocks (Scroll Camera + Party Travel)"
	_cont_blocks_chk.toggled.connect(func(on: bool):
		_working_stage["use_continuous_blocks"] = on
		_mark_unsaved(); _rebuild_waves_list()
	); bf_row.add_child(_cont_blocks_chk)
	bf_row.add_child(_lbl("Block Gap(px):"))
	_block_gap_input = LineEdit.new(); _block_gap_input.custom_minimum_size = Vector2(56, 24)
	_block_gap_input.text_changed.connect(func(v: String):
		if v.strip_edges().is_valid_float():
			_working_stage["block_spacing"] = maxf(0.0, float(v.strip_edges()))
			_mark_unsaved(); _rebuild_waves_list()
	); bf_row.add_child(_block_gap_input)
	bf_row.add_child(_lbl("Travel Spd:"))
	_travel_spd_input = LineEdit.new(); _travel_spd_input.custom_minimum_size = Vector2(46, 24)
	_travel_spd_input.text_changed.connect(func(v: String):
		if v.strip_edges().is_valid_float():
			_working_stage["party_travel_speed"] = maxf(0.5, float(v.strip_edges()))
			_mark_unsaved()
	); bf_row.add_child(_travel_spd_input)

	# Carry Over Rules Row
	var co_panel := _make_panel(Color(0.13, 0.11, 0.20, 0.94), Color("#463865"))
	rv.add_child(co_panel)
	var co_row := HBoxContainer.new(); co_row.add_theme_constant_override("separation", 10); co_panel.add_child(co_row)
	co_row.add_child(_lbl("Carry Over:"))
	_co_hp_chk = CheckBox.new(); _co_hp_chk.text = "HP"; _co_hp_chk.toggled.connect(func(on: bool): _set_co("hp_carry_over", on)); co_row.add_child(_co_hp_chk)
	_co_cost_chk = CheckBox.new(); _co_cost_chk.text = "Cost"; _co_cost_chk.toggled.connect(func(on: bool): _set_co("cost_carry_over", on)); co_row.add_child(_co_cost_chk)
	_co_revive_chk = CheckBox.new(); _co_revive_chk.text = "Dead Revival"; _co_revive_chk.toggled.connect(func(on: bool): _set_co("dead_revival", on)); co_row.add_child(_co_revive_chk)
	_co_buff_chk = CheckBox.new(); _co_buff_chk.text = "Buff/Debuff"; _co_buff_chk.toggled.connect(func(on: bool): _set_co("buff_debuff_carry_over", on)); co_row.add_child(_co_buff_chk)
	co_row.add_child(_lbl("Trans Delay(s):"))
	_co_delay_input = LineEdit.new(); _co_delay_input.custom_minimum_size = Vector2(50, 24)
	_co_delay_input.text_changed.connect(func(v: String):
		if v.strip_edges().is_valid_float():
			_set_co("wave_transition_delay", maxf(0.0, float(v.strip_edges())))
	); co_row.add_child(_co_delay_input)

	# T03-04 Enemy Behavior Override & Time Attack Presets Row
	var ovr_row := HBoxContainer.new(); ovr_row.add_theme_constant_override("separation", 8); rv.add_child(ovr_row)
	ovr_row.add_child(_lbl("Enemy Behavior:"))
	_ovr_move_chk = CheckBox.new(); _ovr_move_chk.text = "Move"; _ovr_move_chk.toggled.connect(func(on: bool): _set_ovr("movement_enabled", on)); ovr_row.add_child(_ovr_move_chk)
	_ovr_atk_chk = CheckBox.new(); _ovr_atk_chk.text = "Normal Atk"; _ovr_atk_chk.toggled.connect(func(on: bool): _set_ovr("normal_attack_enabled", on)); ovr_row.add_child(_ovr_atk_chk)
	_ovr_skill_chk = CheckBox.new(); _ovr_skill_chk.text = "Skills"; _ovr_skill_chk.toggled.connect(func(on: bool): _set_ovr("skill_enabled", on)); ovr_row.add_child(_ovr_skill_chk)
	_ovr_inf_hp_chk = CheckBox.new(); _ovr_inf_hp_chk.text = "Infinite HP"; _ovr_inf_hp_chk.toggled.connect(func(on: bool): _set_ovr("hp_mode", "INFINITE" if on else "NORMAL")); ovr_row.add_child(_ovr_inf_hp_chk)
	ovr_row.add_child(_lbl("Time:"))
	for tsec in [30, 60, 90]:
		var s_val: int = tsec
		var tb := Button.new(); tb.text = "%ds" % s_val; tb.custom_minimum_size = Vector2(36, 22); tb.add_theme_font_size_override("font_size", 10)
		tb.pressed.connect(func():
			if _is_editable():
				_working_stage["battle_duration"] = float(s_val)
				_dur_input.text = str(s_val)
				_mark_unsaved()
		); ovr_row.add_child(tb)

	# Summary + Waves Header
	var wh := HBoxContainer.new(); rv.add_child(wh)
	_summary_lbl = Label.new(); _summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _summary_lbl.add_theme_font_size_override("font_size", 12); wh.add_child(_summary_lbl)
	_add_wave_btn = _make_btn("+ Add Wave", Color("#25966B"), _on_add_wave, false, 108)
	wh.add_child(_add_wave_btn)

	# Sequential Waves List (Top-to-Bottom)
	var wscroll := ScrollContainer.new(); wscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; wscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; rv.add_child(wscroll)
	_waves_vbox = VBoxContainer.new(); _waves_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _waves_vbox.add_theme_constant_override("separation", 8); wscroll.add_child(_waves_vbox)

	_status_lbl = Label.new(); _status_lbl.add_theme_font_size_override("font_size", 11); _status_lbl.add_theme_color_override("font_color", Color("#67D6A3")); rv.add_child(_status_lbl)

	_build_sub_dialogs()

func _lbl(txt: String) -> Label:
	var l := Label.new(); l.text = txt; l.add_theme_font_size_override("font_size", 11); l.add_theme_color_override("font_color", Color("#D8D4E6")); return l

func _make_panel(bg: Color, border: Color) -> PanelContainer:
	var p := PanelContainer.new(); var st := StyleBoxFlat.new(); st.bg_color = bg; st.set_border_width_all(1); st.border_color = border; st.set_corner_radius_all(8); st.set_content_margin_all(8); p.add_theme_stylebox_override("panel", st); return p

func _make_btn(txt: String, col: Color, cb: Callable, expand: bool = false, min_w: float = 88.0) -> Button:
	var b := Button.new(); b.text = txt; b.custom_minimum_size = Vector2(min_w, 30)
	if expand: b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 11)
	var st := StyleBoxFlat.new(); st.bg_color = col; st.set_corner_radius_all(6); b.add_theme_stylebox_override("normal", st)
	b.pressed.connect(cb); return b

func _set_co(key: String, val) -> void:
	if _working_stage.is_empty():
		return
	var co: Dictionary = _working_stage.get("carry_over", StageConfigManager.default_carry_over())
	co[key] = val
	_working_stage["carry_over"] = co
	_mark_unsaved()

func _set_ovr(key: String, val) -> void:
	if _working_stage.is_empty():
		return
	var ovr: Dictionary = _working_stage.get("enemy_behavior_override", {
		"movement_enabled": true, "normal_attack_enabled": true, "skill_enabled": true,
		"targetable": true, "damageable": true, "hp_mode": "NORMAL",
	})
	ovr[key] = val
	_working_stage["enemy_behavior_override"] = ovr
	_mark_unsaved()

func _is_editable() -> bool:
	return not _selected_stage_id.is_empty() and not stage_config_manager.is_builtin_stage_id(_selected_stage_id)

func _mark_unsaved() -> void:
	if _is_editable():
		_has_unsaved = true
		_unsaved_lbl.visible = true

func _select_stage(d: Dictionary) -> void:
	_working_stage = d.duplicate(true)
	_selected_stage_id = str(_working_stage.get("stage_id", ""))
	_has_unsaved = false
	_refresh_editor()

func _refresh_editor() -> void:
	if _working_stage.is_empty():
		return
	var editable := _is_editable()
	var tag := "CUSTOM (Editable)" if editable else "BUILT-IN (Read-Only — Click Duplicate to Edit)"
	_hdr_title_lbl.text = str(_working_stage.get("stage_name", "Stage"))
	_hdr_meta_lbl.text = "Stage ID: %s  •  %s" % [_selected_stage_id, tag]
	_unsaved_lbl.visible = _has_unsaved
	_save_btn.disabled = not editable
	_del_btn.disabled = not editable
	_add_wave_btn.disabled = not editable

	_name_input.text = str(_working_stage.get("stage_name", "")); _name_input.editable = editable
	var st_t_idx := _stage_type_opt.get_item_index(int(_working_stage.get("stage_type", 0)))
	_stage_type_opt.select(maxi(0, st_t_idx)); _stage_type_opt.disabled = not editable
	_desc_input.text = str(_working_stage.get("description", "")); _desc_input.editable = editable
	_dur_input.text = "%.0f" % float(_working_stage.get("battle_duration", 180.0)); _dur_input.editable = editable
	_px_input.text = "%.0f" % float(_working_stage.get("player_spawn_x", -335.0)); _px_input.editable = editable
	_cont_blocks_chk.button_pressed = bool(_working_stage.get("use_continuous_blocks", false)); _cont_blocks_chk.disabled = not editable
	_block_gap_input.text = "%.0f" % float(_working_stage.get("block_spacing", 480.0)); _block_gap_input.editable = editable
	_travel_spd_input.text = "%.1f" % float(_working_stage.get("party_travel_speed", 2.3)); _travel_spd_input.editable = editable

	var co: Dictionary = _working_stage.get("carry_over", StageConfigManager.default_carry_over())
	_co_hp_chk.button_pressed = bool(co.get("hp_carry_over", true)); _co_hp_chk.disabled = not editable
	_co_cost_chk.button_pressed = bool(co.get("cost_carry_over", true)); _co_cost_chk.disabled = not editable
	_co_revive_chk.button_pressed = bool(co.get("dead_revival", false)); _co_revive_chk.disabled = not editable
	_co_buff_chk.button_pressed = bool(co.get("buff_debuff_carry_over", true)); _co_buff_chk.disabled = not editable
	_co_delay_input.text = "%.1f" % float(co.get("wave_transition_delay", 1.5)); _co_delay_input.editable = editable

	var ovr: Dictionary = _working_stage.get("enemy_behavior_override", {})
	_ovr_move_chk.button_pressed = bool(ovr.get("movement_enabled", true)); _ovr_move_chk.disabled = not editable
	_ovr_atk_chk.button_pressed = bool(ovr.get("normal_attack_enabled", true)); _ovr_atk_chk.disabled = not editable
	_ovr_skill_chk.button_pressed = bool(ovr.get("skill_enabled", true)); _ovr_skill_chk.disabled = not editable
	_ovr_inf_hp_chk.button_pressed = str(ovr.get("hp_mode", "NORMAL")).to_upper() == "INFINITE"; _ovr_inf_hp_chk.disabled = not editable

	_rebuild_waves_list()
	_refresh_summary()

func _refresh_summary() -> void:
	var s := stage_config_manager.get_stage_summary(_working_stage, enemy_set_manager, registry)
	if bool(s["valid"]):
		_summary_lbl.text = "Waves: %d  |  Total Enemies: %d  (● %d  •  ◉ %d  •  ♛ %d)" % [
			int(s["wave_count"]), int(s["total_enemies"]), int(s["small"]), int(s["medium"]), int(s["boss"])
		]
		_summary_lbl.add_theme_color_override("font_color", Color("#9AF0CF"))
	else:
		_summary_lbl.text = "VALIDATION ERROR: %s" % " | ".join(s["errors"])
		_summary_lbl.add_theme_color_override("font_color", Color("#FF7B7B"))
	_play_btn.disabled = not bool(s["valid"])

func _rebuild_waves_list() -> void:
	for c in _waves_vbox.get_children():
		c.queue_free()
	var editable := _is_editable()
	var waves: Array = _working_stage.get("waves", [])
	var all_sets := enemy_set_manager.get_all_sets()
	var layout := StageConfigManager.compute_battlefield_layout(_working_stage)
	var layout_blocks: Array = layout.get("blocks", [])

	for idx in range(waves.size()):
		var w: Dictionary = waves[idx]
		var w_idx := idx
		var card := _make_panel(Color(0.14, 0.12, 0.21, 0.96), Color("#594480"))
		_waves_vbox.add_child(card)
		var cv := VBoxContainer.new(); cv.add_theme_constant_override("separation", 5); card.add_child(cv)

		# Row 1: Wave # + Name + Enemy Set Picker + Edit Set + Test Selected Wave + Reorder/Dup/Remove
		var r1 := HBoxContainer.new(); r1.add_theme_constant_override("separation", 6); cv.add_child(r1)
		var wnum := Label.new(); wnum.text = "Wave %d" % (idx + 1); wnum.custom_minimum_size = Vector2(56, 0)
		wnum.add_theme_font_size_override("font_size", 12); wnum.add_theme_color_override("font_color", Color("#D2B4FF")); r1.add_child(wnum)

		var wn_in := LineEdit.new(); wn_in.text = str(w.get("wave_name", "Wave %d" % (idx + 1))); wn_in.custom_minimum_size = Vector2(150, 26); wn_in.editable = editable
		wn_in.text_changed.connect(func(v: String): waves[w_idx]["wave_name"] = v; _mark_unsaved())
		r1.add_child(wn_in)

		var set_opt := OptionButton.new(); set_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL; set_opt.custom_minimum_size = Vector2(180, 26)
		var cur_sid: String = str(w.get("enemy_set_id", ""))
		var sel_i := -1
		for si in range(all_sets.size()):
			var sd: Dictionary = all_sets[si]
			var s_sum := enemy_set_manager.get_set_summary(sd, registry)
			set_opt.add_item("%s (%d)" % [str(sd.get("display_name", sd["set_id"])), int(s_sum["total"])])
			set_opt.set_item_metadata(si, str(sd["set_id"]))
			if str(sd["set_id"]) == cur_sid:
				sel_i = si
		if sel_i >= 0:
			set_opt.select(sel_i)
		else:
			set_opt.add_item("[MISSING SET] %s" % cur_sid); set_opt.set_item_metadata(set_opt.item_count - 1, cur_sid); set_opt.select(set_opt.item_count - 1)
		set_opt.disabled = not editable
		set_opt.item_selected.connect(func(s: int):
			waves[w_idx]["enemy_set_id"] = str(set_opt.get_item_metadata(s))
			_mark_unsaved(); _rebuild_waves_list(); _refresh_summary()
		)
		r1.add_child(set_opt)

		var edit_set_b := _make_btn("Edit Set", Color("#1F4D40"), func():
			open_enemy_set_requested.emit(str(waves[w_idx].get("enemy_set_id", "")))
		, false, 68)
		r1.add_child(edit_set_b)

		var test_w_b := _make_btn("▶ Test Wave", Color("#5A3E8F"), func():
			_launch_stage_test(w_idx)
		, false, 92)
		r1.add_child(test_w_b)

		if editable:
			var up_b := Button.new(); up_b.text = "▲"; up_b.custom_minimum_size = Vector2(24, 24); up_b.disabled = (idx == 0)
			up_b.pressed.connect(func():
				var tmp = waves[w_idx]; waves[w_idx] = waves[w_idx - 1]; waves[w_idx - 1] = tmp
				_mark_unsaved(); _rebuild_waves_list()
			); r1.add_child(up_b)
			var dn_b := Button.new(); dn_b.text = "▼"; dn_b.custom_minimum_size = Vector2(24, 24); dn_b.disabled = (idx == waves.size() - 1)
			dn_b.pressed.connect(func():
				var tmp = waves[w_idx]; waves[w_idx] = waves[w_idx + 1]; waves[w_idx + 1] = tmp
				_mark_unsaved(); _rebuild_waves_list()
			); r1.add_child(dn_b)
			var dup_w := Button.new(); dup_w.text = "+Copy"; dup_w.custom_minimum_size = Vector2(46, 24); dup_w.add_theme_font_size_override("font_size", 10)
			dup_w.pressed.connect(func():
				var copy_w: Dictionary = (waves[w_idx] as Dictionary).duplicate(true)
				copy_w["wave_name"] = "%s (Copy)" % str(copy_w.get("wave_name", "Wave"))
				copy_w["spawn_condition"] = "PREVIOUS_WAVE_CLEARED"
				waves.insert(w_idx + 1, copy_w)
				_mark_unsaved(); _rebuild_waves_list(); _refresh_summary()
			); r1.add_child(dup_w)
			var rm_w := Button.new(); rm_w.text = "✕"; rm_w.custom_minimum_size = Vector2(24, 24); rm_w.disabled = (waves.size() <= 1)
			rm_w.pressed.connect(func():
				waves.remove_at(w_idx)
				_mark_unsaved(); _rebuild_waves_list(); _refresh_summary()
			); r1.add_child(rm_w)

		# Row 2: Wave Composition Preview (Tier Symbols + Counts) + Spawn Delay / Transition Delay
		var r2 := HBoxContainer.new(); r2.add_theme_constant_override("separation", 10); cv.add_child(r2)
		var es_cur := enemy_set_manager.get_set_by_id(cur_sid)
		var comp_txt := "Unresolved Enemy Set!"
		if not es_cur.is_empty():
			var parts: Array[String] = []
			for ev in es_cur.get("entries", []):
				var eu := registry.find_enemy_by_id(str((ev as Dictionary).get("enemy_id", "")))
				if eu != null:
					parts.append("%s %s ×%d" % [CombatEnums.enemy_tier_symbol(eu.enemy_tier), eu.display_name, int((ev as Dictionary).get("quantity", 1))])
			var ssum := enemy_set_manager.get_set_summary(es_cur, registry)
			comp_txt = "%s   |   Total: %d  •  Spawn: %s" % [", ".join(parts), int(ssum["total"]), "Stage Start" if idx == 0 else "Previous Wave Cleared"]
		var comp_l := Label.new(); comp_l.text = comp_txt; comp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		comp_l.add_theme_font_size_override("font_size", 10); comp_l.add_theme_color_override("font_color", Color("#A7E0CB") if not es_cur.is_empty() else Color("#FF7B7B"))
		r2.add_child(comp_l)

		r2.add_child(_lbl("Block W:"))
		var bw_in := LineEdit.new(); bw_in.text = "%.0f" % float(w.get("block_width", 1200.0)); bw_in.custom_minimum_size = Vector2(54, 22); bw_in.editable = editable
		bw_in.text_changed.connect(func(v: String):
			if v.strip_edges().is_valid_float():
				waves[w_idx]["block_width"] = maxf(960.0, float(v.strip_edges())); _mark_unsaved()
		); r2.add_child(bw_in)
		if idx < layout_blocks.size():
			var lb: Dictionary = layout_blocks[idx]
			r2.add_child(_lbl("[X:%.0f..%.0f]" % [float(lb["start_x"]), float(lb["end_x"])]))
		r2.add_child(_lbl("Delay:"))
		var sd_in := LineEdit.new(); sd_in.text = "%.1f" % float(w.get("spawn_delay", 0.0)); sd_in.custom_minimum_size = Vector2(40, 22); sd_in.editable = editable
		sd_in.text_changed.connect(func(v: String):
			if v.strip_edges().is_valid_float():
				waves[w_idx]["spawn_delay"] = maxf(0.0, float(v.strip_edges())); _mark_unsaved()
		); r2.add_child(sd_in)
		r2.add_child(_lbl("Trans:"))
		var td_in := LineEdit.new(); td_in.text = "%.1f" % float(w.get("transition_delay", 1.5)); td_in.custom_minimum_size = Vector2(40, 22); td_in.editable = editable
		td_in.text_changed.connect(func(v: String):
			if v.strip_edges().is_valid_float():
				waves[w_idx]["transition_delay"] = maxf(0.0, float(v.strip_edges())); _mark_unsaved()
		); r2.add_child(td_in)

		# Row 3 (T03-03): Spawn Groups inside Block (SPAWN_ALL / SEQUENTIAL_GROUPS / DELAYED_GROUPS)
		var r3 := HBoxContainer.new(); r3.add_theme_constant_override("separation", 6); cv.add_child(r3)
		r3.add_child(_lbl("Spawn Mode:"))
		var sm_opt := OptionButton.new(); sm_opt.custom_minimum_size = Vector2(146, 22); sm_opt.disabled = not editable
		var smodes: Array[String] = ["SPAWN_ALL", "SEQUENTIAL_GROUPS", "DELAYED_GROUPS"]
		var cur_sm: String = str(w.get("spawn_mode", "SPAWN_ALL"))
		for smi in range(smodes.size()):
			sm_opt.add_item(smodes[smi], smi)
			if smodes[smi] == cur_sm:
				sm_opt.select(smi)
		sm_opt.item_selected.connect(func(sel_sm: int):
			waves[w_idx]["spawn_mode"] = smodes[sel_sm]; _mark_unsaved()
		); r3.add_child(sm_opt)
		var sgroups: Array = w.get("spawn_groups", []) if (w.get("spawn_groups", null) is Array) else []
		var g_lbl := _lbl("Groups: %d" % sgroups.size()); r3.add_child(g_lbl)
		if editable:
			var add_g_b := Button.new(); add_g_b.text = "+ Spawn Group"; add_g_b.custom_minimum_size = Vector2(98, 22); add_g_b.add_theme_font_size_override("font_size", 10)
			add_g_b.pressed.connect(func():
				if not (waves[w_idx].get("spawn_groups", null) is Array):
					waves[w_idx]["spawn_groups"] = []
				var arr_g: Array = waves[w_idx]["spawn_groups"]
				arr_g.append(StageConfigManager.make_spawn_group("Group %d" % (arr_g.size() + 1), cur_sid if not cur_sid.is_empty() else "set_slime_swarm", float(arr_g.size()) * 3.0, 10, ""))
				_mark_unsaved(); _rebuild_waves_list(); _refresh_summary()
			); r3.add_child(add_g_b)
		for gi in range(sgroups.size()):
			var gd: Dictionary = sgroups[gi]
			var g_idx := gi
			var gr := HBoxContainer.new(); gr.add_theme_constant_override("separation", 6); cv.add_child(gr)
			gr.add_child(_lbl("  ↳ G%d:" % (gi + 1)))
			var gn_in := LineEdit.new(); gn_in.text = str(gd.get("group_name", "Group %d" % (gi + 1))); gn_in.custom_minimum_size = Vector2(130, 22); gn_in.editable = editable
			gn_in.text_changed.connect(func(v: String): sgroups[g_idx]["group_name"] = v; _mark_unsaved()); gr.add_child(gn_in)
			gr.add_child(_lbl("Set: %s" % str(gd.get("enemy_set_id", ""))))
			gr.add_child(_lbl("Qty:"))
			var gq_in := LineEdit.new(); gq_in.text = "%d" % int(gd.get("quantity_override", 0)); gq_in.custom_minimum_size = Vector2(38, 22); gq_in.editable = editable
			gq_in.text_changed.connect(func(v: String): if v.strip_edges().is_valid_int(): sgroups[g_idx]["quantity_override"] = maxi(0, int(v.strip_edges())); _mark_unsaved(); _refresh_summary()); gr.add_child(gq_in)
			gr.add_child(_lbl("Delay(s):"))
			var gd_in := LineEdit.new(); gd_in.text = "%.1f" % float(gd.get("spawn_delay", 0.0)); gd_in.custom_minimum_size = Vector2(40, 22); gd_in.editable = editable
			gd_in.text_changed.connect(func(v: String): if v.strip_edges().is_valid_float(): sgroups[g_idx]["spawn_delay"] = maxf(0.0, float(v.strip_edges())); _mark_unsaved()); gr.add_child(gd_in)
			if editable:
				var g_rm := Button.new(); g_rm.text = "✕"; g_rm.custom_minimum_size = Vector2(22, 22)
				g_rm.pressed.connect(func(): sgroups.remove_at(g_idx); _mark_unsaved(); _rebuild_waves_list(); _refresh_summary()); gr.add_child(g_rm)

func _refresh_library_list() -> void:
	for c in _lib_list_vbox.get_children():
		c.queue_free()
	for st_d in stage_config_manager.get_all_stages():
		var sid: String = str(st_d["stage_id"])
		var is_bi := stage_config_manager.is_builtin_stage_id(sid)
		var is_sel := (sid == _selected_stage_id)
		var sum := stage_config_manager.get_stage_summary(st_d, enemy_set_manager, registry)

		var btn := Button.new(); btn.custom_minimum_size = Vector2(0, 52); btn.text = ""
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.24, 0.17, 0.35, 0.96) if is_sel else Color(0.12, 0.11, 0.18, 0.94)
		st.set_border_width_all(2 if is_sel else 1)
		st.border_color = Color.WHITE if is_sel else (Color("#9B6FE3") if not is_bi else Color("#3E5468"))
		st.set_corner_radius_all(6); btn.add_theme_stylebox_override("normal", st)

		var vb := VBoxContainer.new(); vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.offset_left = 8; vb.offset_right = -8; vb.offset_top = 4; vb.offset_bottom = -4; vb.mouse_filter = Control.MOUSE_FILTER_IGNORE; btn.add_child(vb)

		var n := Label.new(); n.text = str(st_d.get("stage_name", sid)); n.add_theme_font_size_override("font_size", 12); n.add_theme_color_override("font_color", Color.WHITE); n.mouse_filter = Control.MOUSE_FILTER_IGNORE; vb.add_child(n)
		var sub := Label.new(); sub.text = "[%s] %d Waves • %d Enemies (●%d ◉%d ♛%d)" % ["BUILT-IN" if is_bi else "CUSTOM", int(sum["wave_count"]), int(sum["total_enemies"]), int(sum["small"]), int(sum["medium"]), int(sum["boss"])]
		sub.add_theme_font_size_override("font_size", 10); sub.add_theme_color_override("font_color", Color("#D2B4FF") if not is_bi else Color("#A5C5DB")); sub.mouse_filter = Control.MOUSE_FILTER_IGNORE; vb.add_child(sub)

		var copy_d: Dictionary = st_d
		btn.pressed.connect(func(): _select_stage(copy_d); _refresh_library_list())
		_lib_list_vbox.add_child(btn)

func _set_status(msg: String, is_err: bool = false) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", Color("#FF7B7B") if is_err else Color("#67D6A3"))

func _on_create_stage() -> void:
	var res := stage_config_manager.create_new_stage("Custom Stage", enemy_set_manager, registry)
	if res.get("ok", false):
		_select_stage(res["stage"]); _refresh_library_list(); stage_library_changed.emit()
		_set_status("Created Stage '%s'." % str((res["stage"] as Dictionary)["stage_name"]), false)
	else:
		_set_status(str(res.get("error", "Create failed")), true)

func _on_duplicate_stage() -> void:
	var res := stage_config_manager.duplicate_stage(_working_stage, enemy_set_manager, registry)
	if res.get("ok", false):
		_select_stage(res["stage"]); _refresh_library_list(); stage_library_changed.emit()
		_set_status("Duplicated Stage as '%s'." % str((res["stage"] as Dictionary)["stage_name"]), false)
	else:
		_set_status(str(res.get("error", "Duplicate failed")), true)

func _on_save_stage() -> void:
	var res := stage_config_manager.save_stage(_working_stage, enemy_set_manager, registry)
	if res.get("ok", false):
		_has_unsaved = false; _unsaved_lbl.visible = false
		_refresh_library_list(); _refresh_editor(); stage_library_changed.emit()
		_set_status("Saved Stage '%s' to user://stage_configs/." % _selected_stage_id, false)
	else:
		_set_status(str(res.get("error", "Save failed")), true)

func _on_add_wave() -> void:
	if not _is_editable():
		return
	var waves: Array = _working_stage.get("waves", [])
	waves.append(StageConfigManager.make_wave(waves.size() + 1, "Wave %d" % (waves.size() + 1), "set_slime_swarm", "PREVIOUS_WAVE_CLEARED", 0.0, 1.5))
	_working_stage["waves"] = waves
	_mark_unsaved(); _rebuild_waves_list(); _refresh_summary()

func _on_export_stage() -> void:
	var res := stage_config_manager.export_stage_json(_working_stage, enemy_set_manager, registry)
	if res.get("ok", false):
		_export_path_lbl.text = "Exported Individual Stage JSON to: %s" % str(res.get("global_path", res.get("path", "")))
		_export_text.text = str(res.get("json", ""))
		_export_overlay.visible = true
		_set_status("Exported Individual Stage JSON.", false)
	else:
		_set_status(str(res.get("error", "Export failed")), true)

func _on_export_bundle() -> void:
	var res := stage_config_manager.export_stage_bundle_json(_working_stage, enemy_set_manager, enemy_config_manager, registry)
	if res.get("ok", false):
		_export_path_lbl.text = "Exported Complete Stage Bundle (Stage + Enemy Sets + Enemies) to:\n%s" % str(res.get("global_path", res.get("path", "")))
		_export_text.text = str(res.get("json", ""))
		_export_overlay.visible = true
		_set_status("Exported Complete Stage Bundle cleanly.", false)
	else:
		_set_status(str(res.get("error", "Export Bundle failed")), true)

func _on_delete_stage() -> void:
	if not _is_editable():
		return
	_delete_msg_lbl.text = "Delete Custom Stage '%s'?" % str(_working_stage.get("stage_name", _selected_stage_id))
	_delete_overlay.visible = true

func _on_confirm_delete() -> void:
	_delete_overlay.visible = false
	if stage_config_manager.delete_stage(_selected_stage_id):
		var all := stage_config_manager.get_all_stages()
		_select_stage(all[0] if not all.is_empty() else {})
		_refresh_library_list(); stage_library_changed.emit()
		_set_status("Deleted Custom Stage.", false)

func _on_confirm_import(remap_conflicts: bool) -> void:
	var res := stage_config_manager.import_stage_or_bundle_json(_import_text.text, enemy_set_manager, enemy_config_manager, registry, remap_conflicts)
	if res.get("ok", false):
		_import_overlay.visible = false
		_select_stage(res["stage"]); _refresh_library_list(); stage_library_changed.emit()
		_set_status("Imported Stage '%s' cleanly." % str((res["stage"] as Dictionary)["stage_name"]), false)
	else:
		_import_err_lbl.text = str(res.get("error", "Import failed"))

func _on_play_stage() -> void:
	_launch_stage_test(-1)

func _launch_stage_test(single_wave_idx: int) -> void:
	var errs := stage_config_manager.validate_stage(_working_stage, enemy_set_manager, registry, true)
	if not errs.is_empty():
		_set_status("Cannot start Stage: %s" % " | ".join(errs), true)
		return
	visible = false
	play_stage_requested.emit(_working_stage.duplicate(true), single_wave_idx)

func _build_sub_dialogs() -> void:
	_delete_overlay = Control.new(); _delete_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _delete_overlay.visible = false; add_child(_delete_overlay)
	var d_dim := ColorRect.new(); d_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); d_dim.color = Color(0, 0, 0, 0.68); _delete_overlay.add_child(d_dim)
	var d_c := CenterContainer.new(); d_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _delete_overlay.add_child(d_c)
	var d_card := _make_panel(Color("#241B2E"), Color("#E05A5A")); d_card.custom_minimum_size = Vector2(420, 160); d_c.add_child(d_card)
	var dv := VBoxContainer.new(); dv.alignment = BoxContainer.ALIGNMENT_CENTER; dv.add_theme_constant_override("separation", 12); d_card.add_child(dv)
	_delete_msg_lbl = Label.new(); _delete_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _delete_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; dv.add_child(_delete_msg_lbl)
	var db := HBoxContainer.new(); db.alignment = BoxContainer.ALIGNMENT_CENTER; db.add_theme_constant_override("separation", 12); dv.add_child(db)
	db.add_child(_make_btn("Cancel", Color("#3C455C"), func(): _delete_overlay.visible = false))
	db.add_child(_make_btn("Confirm Delete", Color("#C84B5A"), _on_confirm_delete))

	_import_overlay = Control.new(); _import_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _import_overlay.visible = false; add_child(_import_overlay)
	var i_dim := ColorRect.new(); i_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); i_dim.color = Color(0, 0, 0, 0.68); _import_overlay.add_child(i_dim)
	var i_c := CenterContainer.new(); i_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _import_overlay.add_child(i_c)
	var i_card := _make_panel(Color("#1D192B"), Color("#8E5CD6")); i_card.custom_minimum_size = Vector2(620, 410); i_c.add_child(i_card)
	var iv := VBoxContainer.new(); iv.add_theme_constant_override("separation", 8); i_card.add_child(iv)
	iv.add_child(_lbl("Import Stage JSON OR Complete Stage Bundle (File Path OR Paste JSON)"))
	_import_text = TextEdit.new(); _import_text.size_flags_vertical = Control.SIZE_EXPAND_FILL; iv.add_child(_import_text)
	_import_err_lbl = Label.new(); _import_err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _import_err_lbl.add_theme_color_override("font_color", Color("#FF7B7B")); iv.add_child(_import_err_lbl)
	var ib := HBoxContainer.new(); ib.alignment = BoxContainer.ALIGNMENT_END; ib.add_theme_constant_override("separation", 8); iv.add_child(ib)
	ib.add_child(_make_btn("Cancel", Color("#3C455C"), func(): _import_overlay.visible = false))
	ib.add_child(_make_btn("Import (Check Conflicts)", Color("#2D4A5E"), func(): _on_confirm_import(false), false, 160))
	ib.add_child(_make_btn("Import as Copy (Remap IDs)", Color("#25966B"), func(): _on_confirm_import(true), false, 178))

	_export_overlay = Control.new(); _export_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _export_overlay.visible = false; add_child(_export_overlay)
	var e_dim := ColorRect.new(); e_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); e_dim.color = Color(0, 0, 0, 0.68); _export_overlay.add_child(e_dim)
	var e_c := CenterContainer.new(); e_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _export_overlay.add_child(e_c)
	var e_card := _make_panel(Color("#1D192B"), Color("#25966B")); e_card.custom_minimum_size = Vector2(620, 430); e_c.add_child(e_card)
	var ev := VBoxContainer.new(); ev.add_theme_constant_override("separation", 8); e_card.add_child(ev)
	_export_path_lbl = Label.new(); _export_path_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _export_path_lbl.add_theme_color_override("font_color", Color("#67D6A3")); ev.add_child(_export_path_lbl)
	_export_text = TextEdit.new(); _export_text.editable = false; _export_text.size_flags_vertical = Control.SIZE_EXPAND_FILL; ev.add_child(_export_text)
	ev.add_child(_make_btn("Done", Color("#25966B"), func(): _export_overlay.visible = false))
