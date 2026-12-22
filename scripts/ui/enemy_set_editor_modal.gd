class_name EnemySetEditorModal
extends Control
## Enemy Set Library & Formation Preview Modal (T02-11 — Core Development Tool on develop-2D).
## - Left Panel: Enemy Set Library (Built-in + Custom, Total & Tier Symbols) + Create Set + Import JSON
## - Right Panel: General Info, Enemy Entries (Enemy Picker, Quantity + Quick 5/10/20/30, Formation, Zone, Spacing, Manual X/Y),
##   Live 2D Battlefield Formation Preview Canvas, Tier Summary & Validation, Save/Duplicate/Rename/Delete/Import/Export/Test Set!

signal enemy_set_library_changed()
signal test_enemy_set_requested(set_dict: Dictionary)

var registry: GameDataRegistry
var enemy_set_manager: EnemySetManager
var config: BattleConfig
var stage_manager: Object = null ## Hook for T02-12 delete reference warning

var _selected_set_id: String = ""
var _working_set: Dictionary = {}
var _has_unsaved: bool = false

var _lib_list_vbox: VBoxContainer
var _hdr_title_lbl: Label
var _hdr_meta_lbl: Label
var _unsaved_lbl: Label
var _summary_lbl: Label
var _status_lbl: Label

var _dup_btn: Button
var _save_btn: Button
var _export_btn: Button
var _del_btn: Button
var _test_btn: Button

var _name_input: LineEdit
var _desc_input: LineEdit
var _entries_vbox: VBoxContainer
var _add_entry_btn: Button
var _preview_canvas: _FormationPreviewCanvas2D

var _delete_overlay: Control
var _delete_msg_lbl: Label
var _import_overlay: Control
var _import_text: TextEdit
var _export_overlay: Control
var _export_path_lbl: Label
var _export_text: TextEdit

func setup(p_registry: GameDataRegistry, p_set_manager: EnemySetManager, p_config: BattleConfig, p_stage_manager: Object = null) -> void:
	registry = p_registry
	enemy_set_manager = p_set_manager
	config = p_config
	stage_manager = p_stage_manager
	_build_ui()

func set_stage_manager(p_sm: Object) -> void:
	stage_manager = p_sm

func open_for_set(set_id: String = "") -> void:
	var target: Dictionary = {}
	if not set_id.is_empty():
		target = enemy_set_manager.get_set_by_id(set_id)
	if target.is_empty():
		var all := enemy_set_manager.get_all_sets()
		if not all.is_empty():
			target = all[0]
	_select_set(target)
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
	modal.custom_minimum_size = Vector2(1140, 630)
	var mst := StyleBoxFlat.new()
	mst.bg_color = Color("#161822")
	mst.set_border_width_all(2)
	mst.border_color = Color("#25966B")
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
	title.text = "Enemy Set Library & Formation Preview (T02-11)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color("#F8F8F5"))
	top.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(90, 32)
	close_btn.pressed.connect(func(): visible = false)
	top.add_child(close_btn)

	# BODY
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	outer.add_child(body)

	# LEFT: SET LIBRARY
	var left_p := _make_panel(Color(0.09, 0.10, 0.14, 0.96), Color("#2B4942"))
	left_p.custom_minimum_size = Vector2(290, 0)
	body.add_child(left_p)
	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 7)
	left_p.add_child(left_v)

	var lh := Label.new()
	lh.text = "Saved Enemy Sets"
	lh.add_theme_font_size_override("font_size", 13)
	lh.add_theme_color_override("font_color", Color("#9AF0CF"))
	left_v.add_child(lh)

	var lscroll := ScrollContainer.new()
	lscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_v.add_child(lscroll)
	_lib_list_vbox = VBoxContainer.new()
	_lib_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lib_list_vbox.add_theme_constant_override("separation", 5)
	lscroll.add_child(_lib_list_vbox)

	var l_act := HBoxContainer.new()
	l_act.add_theme_constant_override("separation", 6)
	left_v.add_child(l_act)
	l_act.add_child(_make_btn("+ Create Set", Color("#25966B"), _on_create_set, true))
	l_act.add_child(_make_btn("Import JSON", Color("#2D4A5E"), func():
		_import_text.text = ""
		_import_overlay.visible = true
	, false, 104))

	# RIGHT: SET EDITOR + LIVE PREVIEW
	var right_p := _make_panel(Color(0.10, 0.11, 0.16, 0.96), Color("#304F49"))
	right_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right_p)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right_p.add_child(rv)

	var hr := HBoxContainer.new()
	rv.add_child(hr)
	var hl := VBoxContainer.new()
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hr.add_child(hl)
	_hdr_title_lbl = Label.new()
	_hdr_title_lbl.add_theme_font_size_override("font_size", 16)
	_hdr_title_lbl.add_theme_color_override("font_color", Color.WHITE)
	hl.add_child(_hdr_title_lbl)
	_hdr_meta_lbl = Label.new()
	_hdr_meta_lbl.add_theme_font_size_override("font_size", 11)
	_hdr_meta_lbl.add_theme_color_override("font_color", Color("#A7D4C5"))
	hl.add_child(_hdr_meta_lbl)
	_unsaved_lbl = Label.new()
	_unsaved_lbl.text = "● Unsaved Changes"
	_unsaved_lbl.visible = false
	_unsaved_lbl.add_theme_font_size_override("font_size", 12)
	_unsaved_lbl.add_theme_color_override("font_color", Color("#F5C249"))
	hr.add_child(_unsaved_lbl)

	# Action Row
	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 6)
	rv.add_child(act)
	_dup_btn = _make_btn("Duplicate", Color("#4B3675"), _on_duplicate_set)
	_save_btn = _make_btn("Save", Color("#25966B"), _on_save_set)
	_export_btn = _make_btn("Export JSON", Color("#2D4A5E"), _on_export_set)
	_del_btn = _make_btn("Delete", Color("#9E3444"), _on_delete_set)
	_test_btn = _make_btn("▶ Test Set in Battle", Color("#7953B5"), _on_test_set, false, 152)
	for b in [_dup_btn, _save_btn, _export_btn, _del_btn, _test_btn]:
		act.add_child(b)

	# Name & Desc
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 8)
	rv.add_child(meta_row)
	var nl := Label.new(); nl.text = "Name:"; nl.add_theme_font_size_override("font_size", 11); meta_row.add_child(nl)
	_name_input = LineEdit.new()
	_name_input.custom_minimum_size = Vector2(220, 28)
	_name_input.text_changed.connect(func(v: String):
		_working_set["display_name"] = v
		_mark_unsaved()
	)
	meta_row.add_child(_name_input)
	var dl := Label.new(); dl.text = "Desc:"; dl.add_theme_font_size_override("font_size", 11); meta_row.add_child(dl)
	_desc_input = LineEdit.new()
	_desc_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc_input.text_changed.connect(func(v: String):
		_working_set["description"] = v
		_mark_unsaved()
	)
	meta_row.add_child(_desc_input)

	# Summary Bar (Total + Tier Breakdown)
	_summary_lbl = Label.new()
	_summary_lbl.add_theme_font_size_override("font_size", 12)
	_summary_lbl.add_theme_color_override("font_color", Color("#9AF0CF"))
	rv.add_child(_summary_lbl)

	# Live Battlefield Formation Preview Canvas
	var prev_box := _make_panel(Color(0.06, 0.06, 0.09, 0.96), Color("#36455E"))
	prev_box.custom_minimum_size = Vector2(0, 148)
	rv.add_child(prev_box)
	_preview_canvas = _FormationPreviewCanvas2D.new()
	_preview_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prev_box.add_child(_preview_canvas)

	# Entries Header + Add Button
	var eh := HBoxContainer.new()
	rv.add_child(eh)
	var ehl := Label.new()
	ehl.text = "Enemy Entries (References Enemy Library IDs — Auto-inherits latest Stats)"
	ehl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ehl.add_theme_font_size_override("font_size", 12)
	ehl.add_theme_color_override("font_color", Color("#D2B4FF"))
	eh.add_child(ehl)
	_add_entry_btn = _make_btn("+ Add Entry", Color("#25966B"), _on_add_entry, false, 108)
	eh.add_child(_add_entry_btn)

	var escroll := ScrollContainer.new()
	escroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	escroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rv.add_child(escroll)
	_entries_vbox = VBoxContainer.new()
	_entries_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entries_vbox.add_theme_constant_override("separation", 6)
	escroll.add_child(_entries_vbox)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color("#67D6A3"))
	rv.add_child(_status_lbl)

	_build_sub_dialogs()

func _make_panel(bg: Color, border: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_border_width_all(1)
	st.border_color = border
	st.set_corner_radius_all(8)
	st.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", st)
	return p

func _make_btn(txt: String, col: Color, cb: Callable, expand: bool = false, min_w: float = 92.0) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(min_w, 30)
	if expand:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 11)
	var st := StyleBoxFlat.new()
	st.bg_color = col
	st.set_corner_radius_all(6)
	b.add_theme_stylebox_override("normal", st)
	b.pressed.connect(cb)
	return b

func _select_set(d: Dictionary) -> void:
	_working_set = d.duplicate(true)
	_selected_set_id = str(_working_set.get("set_id", ""))
	_has_unsaved = false
	_refresh_editor()

func _is_editable() -> bool:
	return not _selected_set_id.is_empty() and not enemy_set_manager.is_builtin_set_id(_selected_set_id)

func _mark_unsaved() -> void:
	if _is_editable():
		_has_unsaved = true
		_unsaved_lbl.visible = true

func _refresh_editor() -> void:
	if _working_set.is_empty():
		return
	var editable := _is_editable()
	var tag := "CUSTOM (Editable)" if editable else "BUILT-IN (Read-Only — Click Duplicate to Edit)"
	_hdr_title_lbl.text = str(_working_set.get("display_name", "Enemy Set"))
	_hdr_meta_lbl.text = "Set ID: %s  •  %s" % [_selected_set_id, tag]
	_unsaved_lbl.visible = _has_unsaved
	_save_btn.disabled = not editable
	_del_btn.disabled = not editable
	_add_entry_btn.disabled = not editable
	_name_input.text = str(_working_set.get("display_name", ""))
	_name_input.editable = editable
	_desc_input.text = str(_working_set.get("description", ""))
	_desc_input.editable = editable
	_rebuild_entries_list()
	_refresh_preview_and_summary()

func _refresh_preview_and_summary() -> void:
	if _working_set.is_empty():
		return
	var summary := enemy_set_manager.get_set_summary(_working_set, registry)
	if bool(summary["valid"]):
		_summary_lbl.text = "Total Enemies: %d   |   ● Small: %d   •   ◉ Medium: %d   •   ♛ Boss: %d" % [
			int(summary["total"]), int(summary["small"]), int(summary["medium"]), int(summary["boss"])
		]
		_summary_lbl.add_theme_color_override("font_color", Color("#9AF0CF"))
	else:
		_summary_lbl.text = "VALIDATION ERROR: %s" % " | ".join(summary["errors"])
		_summary_lbl.add_theme_color_override("font_color", Color("#FF7B7B"))
	_test_btn.disabled = not bool(summary["valid"])

	var plan := enemy_set_manager.resolve_spawn_plan(_working_set, registry, config)
	_preview_canvas.set_preview(plan.get("spawns", []), config)

func _rebuild_entries_list() -> void:
	for c in _entries_vbox.get_children():
		c.queue_free()
	var editable := _is_editable()
	var entries: Array = _working_set.get("entries", [])
	var all_enemies := registry.get_all_enemies()

	for idx in range(entries.size()):
		var entry: Dictionary = entries[idx]
		var card := _make_panel(Color(0.14, 0.14, 0.21, 0.94), Color("#3B4760"))
		_entries_vbox.add_child(card)
		var row_v := VBoxContainer.new()
		row_v.add_theme_constant_override("separation", 4)
		card.add_child(row_v)

		var row1 := HBoxContainer.new()
		row1.add_theme_constant_override("separation", 6)
		row_v.add_child(row1)

		var idx_lbl := Label.new()
		idx_lbl.text = "#%d" % (idx + 1)
		idx_lbl.custom_minimum_size = Vector2(24, 0)
		idx_lbl.add_theme_font_size_override("font_size", 11)
		row1.add_child(idx_lbl)

		# Enemy Selector
		var e_opt := OptionButton.new()
		e_opt.custom_minimum_size = Vector2(180, 26)
		var cur_eid: String = str(entry.get("enemy_id", ""))
		var sel_i: int = -1
		for ei in range(all_enemies.size()):
			var eu: UnitData = all_enemies[ei]
			e_opt.add_item("%s %s" % [CombatEnums.enemy_tier_symbol(eu.enemy_tier), eu.display_name])
			e_opt.set_item_metadata(ei, eu.unit_id)
			if eu.unit_id == cur_eid:
				sel_i = ei
		if sel_i >= 0:
			e_opt.select(sel_i)
		else:
			e_opt.add_item("[MISSING] %s" % cur_eid)
			e_opt.set_item_metadata(e_opt.item_count - 1, cur_eid)
			e_opt.select(e_opt.item_count - 1)
		e_opt.disabled = not editable
		var e_idx := idx
		e_opt.item_selected.connect(func(s: int):
			entries[e_idx]["enemy_id"] = str(e_opt.get_item_metadata(s))
			_mark_unsaved()
			_refresh_preview_and_summary()
		)
		row1.add_child(e_opt)

		# Quantity + Quick Buttons (5 / 10 / 20 / 30)
		var ql := Label.new(); ql.text = "Qty:"; ql.add_theme_font_size_override("font_size", 11); row1.add_child(ql)
		var q_in := LineEdit.new()
		q_in.text = str(int(entry.get("quantity", 1)))
		q_in.custom_minimum_size = Vector2(48, 26)
		q_in.editable = editable
		q_in.text_changed.connect(func(v: String):
			if v.strip_edges().is_valid_int():
				entries[e_idx]["quantity"] = clampi(int(v.strip_edges()), 1, 100)
				_mark_unsaved()
				_refresh_preview_and_summary()
		)
		row1.add_child(q_in)

		if editable:
			for qv in [5, 10, 20, 30]:
				var qb := Button.new()
				qb.text = str(qv)
				qb.custom_minimum_size = Vector2(28, 24)
				qb.add_theme_font_size_override("font_size", 10)
				var q_val: int = qv
				qb.pressed.connect(func():
					entries[e_idx]["quantity"] = q_val
					q_in.text = str(q_val)
					_mark_unsaved()
					_refresh_preview_and_summary()
				)
				row1.add_child(qb)

		# Formation Dropdown
		var f_opt := OptionButton.new()
		f_opt.custom_minimum_size = Vector2(104, 26)
		for f in [
			CombatEnums.SpawnFormation.CLUSTERED,
			CombatEnums.SpawnFormation.LINEAR,
			CombatEnums.SpawnFormation.SPREAD,
			CombatEnums.SpawnFormation.CENTER,
			CombatEnums.SpawnFormation.RANDOM,
			CombatEnums.SpawnFormation.MANUAL,
		]:
			f_opt.add_item(CombatEnums.spawn_formation_name(f), int(f))
		var cur_f: int = int(entry.get("formation", 0))
		f_opt.select(maxi(0, f_opt.get_item_index(cur_f)))
		f_opt.disabled = not editable
		f_opt.item_selected.connect(func(s: int):
			entries[e_idx]["formation"] = f_opt.get_item_id(s)
			_mark_unsaved()
			_rebuild_entries_list()
			_refresh_preview_and_summary()
		)
		row1.add_child(f_opt)

		# Zone Dropdown
		var z_opt := OptionButton.new()
		z_opt.custom_minimum_size = Vector2(98, 26)
		var cur_z: String = str(entry.get("spawn_zone", "FRONT"))
		for zi in range(EnemySetManager.SPAWN_ZONES.size()):
			var zn := EnemySetManager.SPAWN_ZONES[zi]
			z_opt.add_item(zn)
			if zn == cur_z:
				z_opt.select(zi)
		z_opt.disabled = not editable
		z_opt.item_selected.connect(func(s: int):
			entries[e_idx]["spawn_zone"] = EnemySetManager.SPAWN_ZONES[s]
			_mark_unsaved()
			_refresh_preview_and_summary()
		)
		row1.add_child(z_opt)

		# Spacing
		var sl := Label.new(); sl.text = "Gap:"; sl.add_theme_font_size_override("font_size", 10); row1.add_child(sl)
		var sp_in := LineEdit.new()
		sp_in.text = "%.0f" % float(entry.get("spacing_px", 44.0))
		sp_in.custom_minimum_size = Vector2(44, 26)
		sp_in.editable = editable
		sp_in.text_changed.connect(func(v: String):
			if v.strip_edges().is_valid_float():
				entries[e_idx]["spacing_px"] = clampf(float(v.strip_edges()), 16.0, 160.0)
				_mark_unsaved()
				_refresh_preview_and_summary()
		)
		row1.add_child(sp_in)

		# Reorder & Delete Entry
		if editable:
			var up_b := Button.new(); up_b.text = "▲"; up_b.custom_minimum_size = Vector2(26, 24); up_b.disabled = (idx == 0)
			up_b.pressed.connect(func():
				var tmp = entries[e_idx]
				entries[e_idx] = entries[e_idx - 1]
				entries[e_idx - 1] = tmp
				_mark_unsaved(); _rebuild_entries_list(); _refresh_preview_and_summary()
			)
			row1.add_child(up_b)
			var dn_b := Button.new(); dn_b.text = "▼"; dn_b.custom_minimum_size = Vector2(26, 24); dn_b.disabled = (idx == entries.size() - 1)
			dn_b.pressed.connect(func():
				var tmp = entries[e_idx]
				entries[e_idx] = entries[e_idx + 1]
				entries[e_idx + 1] = tmp
				_mark_unsaved(); _rebuild_entries_list(); _refresh_preview_and_summary()
			)
			row1.add_child(dn_b)
			var rm_b := Button.new(); rm_b.text = "✕"; rm_b.custom_minimum_size = Vector2(26, 24)
			rm_b.pressed.connect(func():
				entries.remove_at(e_idx)
				_mark_unsaved(); _rebuild_entries_list(); _refresh_preview_and_summary()
			)
			row1.add_child(rm_b)

		# Optional Manual Coordinate Row when Formation == MANUAL
		if cur_f == int(CombatEnums.SpawnFormation.MANUAL):
			var row2 := HBoxContainer.new()
			row2.add_theme_constant_override("separation", 8)
			row_v.add_child(row2)
			var ml := Label.new(); ml.text = "Manual Anchor (World px):   X:"; ml.add_theme_font_size_override("font_size", 11); row2.add_child(ml)
			var mx := LineEdit.new()
			mx.text = "%.0f" % float(entry.get("manual_x", 240.0))
			mx.custom_minimum_size = Vector2(68, 24)
			mx.editable = editable
			mx.text_changed.connect(func(v: String):
				if v.strip_edges().is_valid_float():
					entries[e_idx]["manual_x"] = float(v.strip_edges())
					_mark_unsaved(); _refresh_preview_and_summary()
			)
			row2.add_child(mx)
			var yl := Label.new(); yl.text = "Y:"; yl.add_theme_font_size_override("font_size", 11); row2.add_child(yl)
			var my := LineEdit.new()
			my.text = "%.0f" % float(entry.get("manual_y", 400.0))
			my.custom_minimum_size = Vector2(68, 24)
			my.editable = editable
			my.text_changed.connect(func(v: String):
				if v.strip_edges().is_valid_float():
					entries[e_idx]["manual_y"] = float(v.strip_edges())
					_mark_unsaved(); _refresh_preview_and_summary()
			)
			row2.add_child(my)

func _refresh_library_list() -> void:
	for c in _lib_list_vbox.get_children():
		c.queue_free()
	for s in enemy_set_manager.get_all_sets():
		var sid: String = str(s["set_id"])
		var is_builtin := enemy_set_manager.is_builtin_set_id(sid)
		var is_sel := (sid == _selected_set_id)
		var sum := enemy_set_manager.get_set_summary(s, registry)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 50)
		btn.text = ""
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.16, 0.25, 0.25, 0.96) if is_sel else Color(0.12, 0.13, 0.19, 0.94)
		st.set_border_width_all(2 if is_sel else 1)
		st.border_color = Color.WHITE if is_sel else (Color("#4AC99B") if not is_builtin else Color("#3E5468"))
		st.set_corner_radius_all(6)
		btn.add_theme_stylebox_override("normal", st)

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.offset_left = 8; vb.offset_right = -8; vb.offset_top = 4; vb.offset_bottom = -4
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vb)

		var n := Label.new()
		n.text = "%s (%d)" % [str(s.get("display_name", sid)), int(sum["total"])]
		n.add_theme_font_size_override("font_size", 12)
		n.add_theme_color_override("font_color", Color.WHITE)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(n)

		var sub := Label.new()
		sub.text = "[%s] ●%d  ◉%d  ♛%d" % ["BUILT-IN" if is_builtin else "CUSTOM", int(sum["small"]), int(sum["medium"]), int(sum["boss"])]
		sub.add_theme_font_size_override("font_size", 10)
		sub.add_theme_color_override("font_color", Color("#9AF0CF") if not is_builtin else Color("#A5C5DB"))
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(sub)

		var set_copy: Dictionary = s
		btn.pressed.connect(func():
			_select_set(set_copy)
			_refresh_library_list()
		)
		_lib_list_vbox.add_child(btn)

func _set_status(msg: String, is_err: bool = false) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", Color("#FF7B7B") if is_err else Color("#67D6A3"))

func _on_create_set() -> void:
	var res := enemy_set_manager.create_new_set("Custom Enemy Set", registry)
	if res.get("ok", false):
		_select_set(res["set"])
		_refresh_library_list()
		enemy_set_library_changed.emit()
		_set_status("Created Enemy Set '%s'." % str((res["set"] as Dictionary)["display_name"]), false)
	else:
		_set_status(str(res.get("error", "Create failed")), true)

func _on_duplicate_set() -> void:
	var res := enemy_set_manager.duplicate_set(_working_set, registry)
	if res.get("ok", false):
		_select_set(res["set"])
		_refresh_library_list()
		enemy_set_library_changed.emit()
		_set_status("Duplicated Enemy Set as '%s'." % str((res["set"] as Dictionary)["display_name"]), false)
	else:
		_set_status(str(res.get("error", "Duplicate failed")), true)

func _on_save_set() -> void:
	var res := enemy_set_manager.save_set(_working_set, registry)
	if res.get("ok", false):
		_has_unsaved = false
		_unsaved_lbl.visible = false
		_refresh_library_list()
		_refresh_editor()
		enemy_set_library_changed.emit()
		_set_status("Saved Enemy Set '%s' to user://enemy_sets/." % _selected_set_id, false)
	else:
		_set_status(str(res.get("error", "Save failed")), true)

func _on_add_entry() -> void:
	if not _is_editable():
		return
	var entries: Array = _working_set.get("entries", [])
	entries.append(EnemySetManager.make_entry("green_slime", 5, CombatEnums.SpawnFormation.CLUSTERED, "FRONT", 44.0))
	_working_set["entries"] = entries
	_mark_unsaved()
	_rebuild_entries_list()
	_refresh_preview_and_summary()

func _on_export_set() -> void:
	var res := enemy_set_manager.export_set_json(_working_set, registry)
	if res.get("ok", false):
		_export_path_lbl.text = "Exported to: %s" % str(res.get("global_path", res.get("path", "")))
		_export_text.text = str(res.get("json", ""))
		_export_overlay.visible = true
		_set_status("Exported Enemy Set JSON cleanly.", false)
	else:
		_set_status(str(res.get("error", "Export failed")), true)

func _on_delete_set() -> void:
	if not _is_editable():
		return
	var refs := enemy_set_manager.find_stages_referencing_set(_selected_set_id, stage_manager)
	if refs.is_empty():
		_delete_msg_lbl.text = "Delete Custom Enemy Set '%s'?" % str(_working_set.get("display_name", _selected_set_id))
	else:
		_delete_msg_lbl.text = "WARNING: Referenced by Stage(s):\n%s\n\nDelete anyway?" % ", ".join(refs)
	_delete_overlay.visible = true

func _on_confirm_delete() -> void:
	_delete_overlay.visible = false
	if enemy_set_manager.delete_set(_selected_set_id):
		var all := enemy_set_manager.get_all_sets()
		_select_set(all[0] if not all.is_empty() else {})
		_refresh_library_list()
		enemy_set_library_changed.emit()
		_set_status("Deleted Custom Enemy Set.", false)

func _on_confirm_import() -> void:
	var res := enemy_set_manager.import_set_json(_import_text.text, registry)
	if res.get("ok", false):
		_import_overlay.visible = false
		_select_set(res["set"])
		_refresh_library_list()
		enemy_set_library_changed.emit()
		_set_status("Imported Enemy Set '%s'." % str((res["set"] as Dictionary)["display_name"]), false)
	else:
		_set_status(str(res.get("error", "Import failed")), true)

func _on_test_set() -> void:
	var errs := enemy_set_manager.validate_set(_working_set, registry, true)
	if not errs.is_empty():
		_set_status("Cannot test invalid set: %s" % " | ".join(errs), true)
		return
	visible = false
	test_enemy_set_requested.emit(_working_set.duplicate(true))

func _build_sub_dialogs() -> void:
	_delete_overlay = Control.new()
	_delete_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_delete_overlay.visible = false
	add_child(_delete_overlay)
	var d_dim := ColorRect.new(); d_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); d_dim.color = Color(0, 0, 0, 0.68); _delete_overlay.add_child(d_dim)
	var d_c := CenterContainer.new(); d_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _delete_overlay.add_child(d_c)
	var d_card := _make_panel(Color("#241B2E"), Color("#E05A5A")); d_card.custom_minimum_size = Vector2(430, 165); d_c.add_child(d_card)
	var dv := VBoxContainer.new(); dv.alignment = BoxContainer.ALIGNMENT_CENTER; dv.add_theme_constant_override("separation", 12); d_card.add_child(dv)
	_delete_msg_lbl = Label.new(); _delete_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _delete_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; dv.add_child(_delete_msg_lbl)
	var dbtns := HBoxContainer.new(); dbtns.alignment = BoxContainer.ALIGNMENT_CENTER; dbtns.add_theme_constant_override("separation", 12); dv.add_child(dbtns)
	dbtns.add_child(_make_btn("Cancel", Color("#3C455C"), func(): _delete_overlay.visible = false))
	dbtns.add_child(_make_btn("Confirm Delete", Color("#C84B5A"), _on_confirm_delete))

	_import_overlay = Control.new(); _import_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _import_overlay.visible = false; add_child(_import_overlay)
	var i_dim := ColorRect.new(); i_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); i_dim.color = Color(0, 0, 0, 0.68); _import_overlay.add_child(i_dim)
	var i_c := CenterContainer.new(); i_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _import_overlay.add_child(i_c)
	var i_card := _make_panel(Color("#1D192B"), Color("#63B2D6")); i_card.custom_minimum_size = Vector2(580, 380); i_c.add_child(i_card)
	var iv := VBoxContainer.new(); iv.add_theme_constant_override("separation", 8); i_card.add_child(iv)
	var il := Label.new(); il.text = "Import Enemy Set JSON (File Path OR Paste JSON)"; iv.add_child(il)
	_import_text = TextEdit.new(); _import_text.size_flags_vertical = Control.SIZE_EXPAND_FILL; iv.add_child(_import_text)
	var ib := HBoxContainer.new(); ib.alignment = BoxContainer.ALIGNMENT_END; ib.add_theme_constant_override("separation", 10); iv.add_child(ib)
	ib.add_child(_make_btn("Cancel", Color("#3C455C"), func(): _import_overlay.visible = false))
	ib.add_child(_make_btn("Import Set", Color("#25966B"), _on_confirm_import))

	_export_overlay = Control.new(); _export_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _export_overlay.visible = false; add_child(_export_overlay)
	var e_dim := ColorRect.new(); e_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); e_dim.color = Color(0, 0, 0, 0.68); _export_overlay.add_child(e_dim)
	var e_c := CenterContainer.new(); e_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _export_overlay.add_child(e_c)
	var e_card := _make_panel(Color("#1D192B"), Color("#25966B")); e_card.custom_minimum_size = Vector2(600, 420); e_c.add_child(e_card)
	var ev := VBoxContainer.new(); ev.add_theme_constant_override("separation", 8); e_card.add_child(ev)
	_export_path_lbl = Label.new(); _export_path_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _export_path_lbl.add_theme_color_override("font_color", Color("#67D6A3")); ev.add_child(_export_path_lbl)
	_export_text = TextEdit.new(); _export_text.editable = false; _export_text.size_flags_vertical = Control.SIZE_EXPAND_FILL; ev.add_child(_export_text)
	ev.add_child(_make_btn("Done", Color("#25966B"), func(): _export_overlay.visible = false))


class _FormationPreviewCanvas2D extends Control:
	var _spawns: Array = []
	var _config: BattleConfig = null

	func set_preview(spawns: Array, cfg: BattleConfig) -> void:
		_spawns = spawns
		_config = cfg
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= 10.0 or h <= 10.0:
			return
		draw_rect(Rect2(0, 0, w, h), Color(0.08, 0.08, 0.13, 1.0))
		# Center divider (Player Left | Enemy Right)
		draw_line(Vector2(w * 0.5, 0), Vector2(w * 0.5, h), Color(0.55, 0.45, 0.78, 0.45), 1.5)
		# Zone guides on enemy side
		for z_frac in [0.64, 0.78]:
			draw_line(Vector2(w * z_frac, 4), Vector2(w * z_frac, h - 4), Color(0.35, 0.50, 0.55, 0.30), 1.0)
		# Player party placeholder dots (left)
		for py in [0.28, 0.43, 0.58, 0.73]:
			draw_circle(Vector2(w * 0.18, h * py), 5.0, Color(0.15, 0.65, 0.48, 0.55))

		var min_x: float = _config.arena_min_x if _config != null else -540.0
		var max_x: float = _config.arena_max_x if _config != null else 540.0
		var min_y: float = _config.arena_min_y if _config != null else 260.0
		var max_y: float = _config.arena_max_y if _config != null else 540.0

		for s in _spawns:
			var wp: Vector2 = s.get("pos", Vector2.ZERO)
			var nx: float = clampf((wp.x - min_x) / maxf(1.0, max_x - min_x), 0.02, 0.98)
			var ny: float = clampf((wp.y - min_y) / maxf(1.0, max_y - min_y), 0.06, 0.94)
			var pt := Vector2(nx * w, ny * h)
			var tier: CombatEnums.EnemyTier = int(s.get("tier", 1)) as CombatEnums.EnemyTier
			var col: Color = s.get("color", CombatEnums.enemy_tier_color(tier))
			var r: float = 4.5 if tier == CombatEnums.EnemyTier.SMALL else (7.0 if tier == CombatEnums.EnemyTier.MEDIUM else 11.5)
			draw_circle(pt, r, Color(col.r, col.g, col.b, 0.85))
			draw_arc(pt, r, 0.0, TAU, 16, Color.WHITE, 1.2, true)
			if tier == CombatEnums.EnemyTier.BOSS:
				draw_circle(pt + Vector2(0.0, -r - 3.0), 3.0, Color("#F2C94C"))
