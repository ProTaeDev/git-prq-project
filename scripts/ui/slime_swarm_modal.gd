class_name SlimeSwarmModal
extends Control
## PvE Slime Swarm Encounter Configurator & Test Presets Modal (T02-09 Scope Amendment).
## Kept strictly separate from Player Party Slots and Competitive AI 6-slot rules.

signal swarm_changed()

var registry: GameDataRegistry
var party_setup: PartySetupManager

var _qty_input: LineEdit
var _form_opt: OptionButton
var _status_lbl: Label
var _active_lbl: Label

func setup(p_registry: GameDataRegistry, p_party_setup: PartySetupManager) -> void:
	registry = p_registry
	party_setup = p_party_setup
	_build_ui()

func open_modal() -> void:
	_refresh_state()
	visible = true

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.05, 0.80)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var modal := PanelContainer.new()
	modal.custom_minimum_size = Vector2(680, 490)
	var mst := StyleBoxFlat.new()
	mst.bg_color = Color("#181622")
	mst.set_border_width_all(2)
	mst.border_color = Color("#25966B")
	mst.set_corner_radius_all(12)
	mst.set_content_margin_all(16)
	modal.add_theme_stylebox_override("panel", mst)
	center.add_child(modal)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	modal.add_child(root)

	var hdr := HBoxContainer.new()
	root.add_child(hdr)

	var title := Label.new()
	title.text = "Slime Swarm Test — PvE Encounter Configurator (T02-09)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color("#9AF0CF"))
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(84, 30)
	close_btn.pressed.connect(func(): visible = false)
	hdr.add_child(close_btn)

	_active_lbl = Label.new()
	_active_lbl.add_theme_font_size_override("font_size", 12)
	_active_lbl.add_theme_color_override("font_color", Color("#E6E2F0"))
	root.add_child(_active_lbl)

	# --- 4 BUILT-IN TEST PRESETS ---
	var p_hdr := Label.new()
	p_hdr.text = "Built-in Slime Swarm Test Presets (Click to Load)"
	p_hdr.add_theme_font_size_override("font_size", 13)
	p_hdr.add_theme_color_override("font_color", Color("#D2B4FF"))
	root.add_child(p_hdr)

	var preset_grid := GridContainer.new()
	preset_grid.columns = 2
	preset_grid.add_theme_constant_override("h_separation", 8)
	preset_grid.add_theme_constant_override("v_separation", 8)
	root.add_child(preset_grid)

	for p in PartySetupManager.get_swarm_presets():
		var pid: String = str(p["id"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(310, 56)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%s\n%s" % [str(p["name"]), str(p["desc"])]
		btn.add_theme_font_size_override("font_size", 11)
		var bst := StyleBoxFlat.new()
		bst.bg_color = Color("#213836")
		bst.set_border_width_all(1)
		bst.border_color = Color("#39A882")
		bst.set_corner_radius_all(8)
		btn.add_theme_stylebox_override("normal", bst)
		btn.pressed.connect(func():
			if party_setup.apply_swarm_preset(pid, registry):
				_refresh_state()
				_status_lbl.text = "Loaded %s — click Start Battle to test!" % str(p["name"])
				swarm_changed.emit()
		)
		preset_grid.add_child(btn)

	# --- CUSTOM SWARM CONFIG ---
	var c_hdr := Label.new()
	c_hdr.text = "Custom Slime Swarm Configuration (1–50 Test Slimes)"
	c_hdr.add_theme_font_size_override("font_size", 13)
	c_hdr.add_theme_color_override("font_color", Color("#D2B4FF"))
	root.add_child(c_hdr)

	var qty_row := HBoxContainer.new()
	qty_row.add_theme_constant_override("separation", 8)
	root.add_child(qty_row)

	var qlbl := Label.new()
	qlbl.text = "Quantity:"
	qlbl.add_theme_font_size_override("font_size", 12)
	qty_row.add_child(qlbl)

	for q in [5, 10, 20, 30]:
		var qb := Button.new()
		qb.text = "%d" % q
		qb.custom_minimum_size = Vector2(54, 30)
		qb.pressed.connect(func(): _qty_input.text = str(q))
		qty_row.add_child(qb)

	_qty_input = LineEdit.new()
	_qty_input.text = "15"
	_qty_input.custom_minimum_size = Vector2(72, 30)
	_qty_input.placeholder_text = "1-50"
	qty_row.add_child(_qty_input)

	var flbl := Label.new()
	flbl.text = "Formation:"
	flbl.add_theme_font_size_override("font_size", 12)
	qty_row.add_child(flbl)

	_form_opt = OptionButton.new()
	_form_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form_opt.custom_minimum_size = Vector2(130, 30)
	for f in [
		CombatEnums.SwarmFormation.CLUSTERED,
		CombatEnums.SwarmFormation.LINEAR,
		CombatEnums.SwarmFormation.SPREAD,
		CombatEnums.SwarmFormation.RANDOM,
	]:
		_form_opt.add_item(CombatEnums.swarm_formation_name(f), int(f))
	qty_row.add_child(_form_opt)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	root.add_child(act_row)

	var apply_btn := Button.new()
	apply_btn.text = "Apply Custom Slime Swarm"
	apply_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_btn.custom_minimum_size = Vector2(0, 38)
	var ast := StyleBoxFlat.new()
	ast.bg_color = Color("#25966B")
	ast.set_corner_radius_all(6)
	apply_btn.add_theme_stylebox_override("normal", ast)
	apply_btn.pressed.connect(_on_apply_custom)
	act_row.add_child(apply_btn)

	var disable_btn := Button.new()
	disable_btn.text = "Disable Swarm (Normal Squad)"
	disable_btn.custom_minimum_size = Vector2(215, 38)
	var dst := StyleBoxFlat.new()
	dst.bg_color = Color("#4B2838")
	dst.set_corner_radius_all(6)
	disable_btn.add_theme_stylebox_override("normal", dst)
	disable_btn.pressed.connect(func():
		party_setup.disable_swarm()
		_refresh_state()
		_status_lbl.text = "Swarm disabled — using standard Enemy Squad / PvP rules."
		swarm_changed.emit()
	)
	act_row.add_child(disable_btn)

	_status_lbl = Label.new()
	_status_lbl.text = "Note: PvE Slime Swarm is separate from Competitive AI 6-slot rules."
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color("#9BD4B8"))
	root.add_child(_status_lbl)

func _on_apply_custom() -> void:
	if registry == null or not registry.enemies_by_id.has("test_slime"):
		_status_lbl.text = "Test Slime template not found."
		return
	var raw_txt := _qty_input.text.strip_edges()
	var qty: int = clampi(int(raw_txt) if raw_txt.is_valid_int() else 15, 1, 50)
	_qty_input.text = str(qty)
	var form: CombatEnums.SwarmFormation = _form_opt.get_selected_id() as CombatEnums.SwarmFormation
	party_setup.configure_swarm(qty, form, registry.enemies_by_id["test_slime"])
	_refresh_state()
	_status_lbl.text = "Applied Custom Swarm: %d× Test Slime (%s)." % [qty, CombatEnums.swarm_formation_name(form)]
	swarm_changed.emit()

func _refresh_state() -> void:
	if party_setup == null:
		return
	_qty_input.text = str(party_setup.swarm_count)
	var fidx := _form_opt.get_item_index(int(party_setup.swarm_formation))
	_form_opt.select(fidx if fidx >= 0 else 0)
	if party_setup.swarm_enabled:
		_active_lbl.text = "ACTIVE ENCOUNTER: %s (%d× Test Slime • %s)" % [
			party_setup.swarm_preset_name,
			party_setup.swarm_count,
			CombatEnums.swarm_formation_name(party_setup.swarm_formation),
		]
	else:
		_active_lbl.text = "Current Mode: Standard Enemy Squad (Swarm inactive)"
