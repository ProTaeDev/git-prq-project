class_name PreBattleUI
extends Control
## Party Selection & Formation UI (Two-Panel 60/40 Layout + Party Settings Toolbar):
## - Left Panel (60%): Filters, Scrollable Character Library Grid, Fixed Bottom-Left Party Settings Toolbar
## - Right Panel (40%): Fixed Formation Panel with Player/Enemy Toggle sharing 1 Grid, Support Slots, Start Battle
## - Skill Order Modal: Configure Starting Hand (1-3) & Card Queue (4+) passed directly to SkillCardManager

signal start_battle_requested(stage: StageData, game_mode: CombatEnums.GameMode)
signal stage_changed(stage: StageData)
signal mode_changed(game_mode: CombatEnums.GameMode)
signal formation_updated()

enum RoleFilter { ALL, COMBAT, SUPPORT }
enum FormationTab { PLAYER, ENEMY }

var config: BattleConfig
var formation_manager: FormationManager
var roster: Array[UnitData] = []
var stages: Array[StageData] = []

var current_stage_index: int = 0
var game_mode: CombatEnums.GameMode = CombatEnums.GameMode.SANDBOX
var role_filter: RoleFilter = RoleFilter.ALL
var attack_filter: int = -1 # -1 = All, otherwise CombatEnums.AttackType
var formation_tab: FormationTab = FormationTab.PLAYER

var selected_roster_unit: UnitData = null
var selected_enemy_slot: Vector2i = Vector2i(-1, -1)

# Top bar & Left panel refs
var _stage_option: OptionButton
var _mode_btn: Button
var _role_filter_btns: Dictionary = {}
var _atk_filter_btns: Dictionary = {}
var _library_grid: GridContainer
var _selected_total_lbl: Label
var _skill_order_btn: Button

# Right panel refs
var _tab_player_btn: Button
var _tab_enemy_btn: Button
var _col_header_labels: Array[Label] = []
var _formation_grid: GridContainer
var _slot_buttons: Dictionary = {} # Vector2i -> Button
var _enemy_story_intel: Label
var _combat_count_lbl: Label
var _support_section: VBoxContainer
var _support_slots_hbox: HBoxContainer
var _support_count_lbl: Label
var _start_btn: Button

# Skill Order Modal refs
var _skill_order_overlay: Control
var _hand_order_hbox: HBoxContainer
var _queue_order_hbox: HBoxContainer

func setup(p_config: BattleConfig, p_formation: FormationManager, p_roster: Array[UnitData], p_stages: Array[StageData]) -> void:
	config = p_config
	formation_manager = p_formation
	roster = p_roster
	stages = p_stages
	_build_ui()
	_select_stage(0)

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.05, 0.09, 0.94)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(root_vbox)

	# --- TOP HEADER BAR ---
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root_vbox.add_child(top_bar)

	var title := Label.new()
	title.text = "Party Setup"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color("#F8F8F5"))
	top_bar.add_child(title)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(sp)

	_stage_option = OptionButton.new()
	_stage_option.custom_minimum_size = Vector2(240, 32)
	for s in stages:
		_stage_option.add_item("%s — %s" % [s.stage_id, s.stage_name])
	_stage_option.item_selected.connect(func(idx: int): _select_stage(idx))
	top_bar.add_child(_stage_option)

	_mode_btn = Button.new()
	_mode_btn.custom_minimum_size = Vector2(168, 32)
	_mode_btn.pressed.connect(_on_toggle_mode)
	top_bar.add_child(_mode_btn)

	var party_tag := Label.new()
	party_tag.text = "Wildflowers"
	party_tag.add_theme_font_size_override("font_size", 14)
	party_tag.add_theme_color_override("font_color", Color("#9E95B8"))
	top_bar.add_child(party_tag)

	# --- TWO-PANEL BODY (60% Left Character Library / 40% Right Formation) ---
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root_vbox.add_child(body)

	# ==================== LEFT PANEL (60%) ====================
	var left_panel := _make_surface_panel()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 6.0
	body.add_child(left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_vbox)

	var lib_title := Label.new()
	lib_title.text = "Character Selection"
	lib_title.add_theme_font_size_override("font_size", 17)
	lib_title.add_theme_color_override("font_color", Color("#F8F8F5"))
	left_vbox.add_child(lib_title)

	# Filter Row 1: All / Combat / Support
	var role_row := HBoxContainer.new()
	role_row.add_theme_constant_override("separation", 8)
	left_vbox.add_child(role_row)

	for r_pair in [[RoleFilter.ALL, "All"], [RoleFilter.COMBAT, "Combat"], [RoleFilter.SUPPORT, "Support"]]:
		var f_key: RoleFilter = r_pair[0]
		var f_btn := Button.new()
		f_btn.text = r_pair[1]
		f_btn.custom_minimum_size = Vector2(78, 28)
		f_btn.pressed.connect(func():
			role_filter = f_key
			refresh_view()
		)
		role_row.add_child(f_btn)
		_role_filter_btns[f_key] = f_btn

	# Filter Row 2: Attack Type Color Dots (All + Slash/Red, Pierce/Yellow, Strike/Blue, Magic/Violet, Neutral/Grey)
	var atk_row := HBoxContainer.new()
	atk_row.add_theme_constant_override("separation", 8)
	left_vbox.add_child(atk_row)

	var atk_all_btn := Button.new()
	atk_all_btn.text = "All Types"
	atk_all_btn.custom_minimum_size = Vector2(74, 26)
	atk_all_btn.pressed.connect(func():
		attack_filter = -1
		refresh_view()
	)
	atk_row.add_child(atk_all_btn)
	_atk_filter_btns[-1] = atk_all_btn

	for t in [
		CombatEnums.AttackType.SLASH,
		CombatEnums.AttackType.PIERCE,
		CombatEnums.AttackType.STRIKE,
		CombatEnums.AttackType.MAGIC,
		CombatEnums.AttackType.NONE,
	]:
		var dot_btn := Button.new()
		dot_btn.custom_minimum_size = Vector2(30, 26)
		dot_btn.tooltip_text = "Neutral / Support" if t == CombatEnums.AttackType.NONE else CombatEnums.attack_type_name(t)
		dot_btn.text = CombatEnums.attack_type_icon(t)
		dot_btn.add_theme_font_size_override("font_size", 10)
		var dst := StyleBoxFlat.new()
		dst.bg_color = CombatEnums.attack_type_color(t)
		dst.set_corner_radius_all(13)
		dot_btn.add_theme_stylebox_override("normal", dst)
		dot_btn.pressed.connect(func():
			attack_filter = -1 if attack_filter == int(t) else int(t)
			refresh_view()
		)
		atk_row.add_child(dot_btn)
		_atk_filter_btns[int(t)] = dot_btn

	# Scrollable Character Library Grid
	var lib_scroll := ScrollContainer.new()
	lib_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lib_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_vbox.add_child(lib_scroll)

	_library_grid = GridContainer.new()
	_library_grid.columns = 4
	_library_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_library_grid.add_theme_constant_override("h_separation", 10)
	_library_grid.add_theme_constant_override("v_separation", 10)
	lib_scroll.add_child(_library_grid)

	# Fixed Bottom-Left Party Settings Toolbar (never scrolls with Character Library)
	var toolbar_panel := PanelContainer.new()
	var tb_st := StyleBoxFlat.new()
	tb_st.bg_color = Color(0.11, 0.10, 0.15, 0.96)
	tb_st.set_border_width_all(1)
	tb_st.border_color = Color("#3D3552")
	tb_st.set_corner_radius_all(8)
	tb_st.set_content_margin_all(8)
	toolbar_panel.add_theme_stylebox_override("panel", tb_st)
	left_vbox.add_child(toolbar_panel)

	var tb_hbox := HBoxContainer.new()
	tb_hbox.add_theme_constant_override("separation", 10)
	toolbar_panel.add_child(tb_hbox)

	_selected_total_lbl = Label.new()
	_selected_total_lbl.text = "Selected 0 / 6"
	_selected_total_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_total_lbl.add_theme_font_size_override("font_size", 14)
	_selected_total_lbl.add_theme_color_override("font_color", Color("#E6E2F0"))
	tb_hbox.add_child(_selected_total_lbl)

	_skill_order_btn = Button.new()
	_skill_order_btn.text = "Skill Order"
	_skill_order_btn.custom_minimum_size = Vector2(118, 34)
	var so_st := StyleBoxFlat.new()
	so_st.bg_color = Color("#3D3357")
	so_st.set_border_width_all(1)
	so_st.border_color = Color("#7953B5")
	so_st.set_corner_radius_all(6)
	_skill_order_btn.add_theme_stylebox_override("normal", so_st)
	_skill_order_btn.pressed.connect(_open_skill_order_modal)
	tb_hbox.add_child(_skill_order_btn)

	# Reserved placeholders for future Party Presets & Settings
	var presets_btn := Button.new()
	presets_btn.text = "Presets"
	presets_btn.custom_minimum_size = Vector2(82, 34)
	presets_btn.disabled = true
	presets_btn.tooltip_text = "Reserved for Party Presets"
	tb_hbox.add_child(presets_btn)

	var settings_btn := Button.new()
	settings_btn.text = "Settings"
	settings_btn.custom_minimum_size = Vector2(82, 34)
	settings_btn.disabled = true
	settings_btn.tooltip_text = "Reserved for Party Settings"
	tb_hbox.add_child(settings_btn)

	# ==================== RIGHT PANEL (40% — FIXED FORMATION) ====================
	var right_panel := _make_surface_panel()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 4.0
	body.add_child(right_panel)

	var right_vbox := VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 8)
	right_panel.add_child(right_vbox)

	var form_hdr := HBoxContainer.new()
	right_vbox.add_child(form_hdr)

	var form_title := Label.new()
	form_title.text = "Formation"
	form_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_title.add_theme_font_size_override("font_size", 17)
	form_title.add_theme_color_override("font_color", Color("#F8F8F5"))
	form_hdr.add_child(form_title)

	var reset_btn := Button.new()
	reset_btn.text = "Reset"
	reset_btn.custom_minimum_size = Vector2(72, 28)
	reset_btn.pressed.connect(_on_reset_formation)
	form_hdr.add_child(reset_btn)

	# Player / Enemy Toggle Bar (shares the SAME 3x3 Grid)
	var toggle_row := HBoxContainer.new()
	toggle_row.add_theme_constant_override("separation", 6)
	right_vbox.add_child(toggle_row)

	_tab_player_btn = Button.new()
	_tab_player_btn.text = "Player"
	_tab_player_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_player_btn.custom_minimum_size = Vector2(0, 32)
	_tab_player_btn.pressed.connect(func():
		formation_tab = FormationTab.PLAYER
		selected_enemy_slot = Vector2i(-1, -1)
		refresh_view()
	)
	toggle_row.add_child(_tab_player_btn)

	_tab_enemy_btn = Button.new()
	_tab_enemy_btn.text = "Enemy"
	_tab_enemy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_enemy_btn.custom_minimum_size = Vector2(0, 32)
	_tab_enemy_btn.pressed.connect(func():
		formation_tab = FormationTab.ENEMY
		selected_roster_unit = null
		refresh_view()
	)
	toggle_row.add_child(_tab_enemy_btn)

	# Column Headers (Back / Mid / Front)
	var col_headers := GridContainer.new()
	col_headers.columns = 3
	col_headers.add_theme_constant_override("h_separation", 8)
	right_vbox.add_child(col_headers)
	for h_text in ["Back", "Mid", "Front"]:
		var hl := Label.new()
		hl.text = h_text
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hl.add_theme_font_size_override("font_size", 12)
		hl.add_theme_color_override("font_color", Color("#9E95B8"))
		col_headers.add_child(hl)
		_col_header_labels.append(hl)

	# Story Mode Enemy Intel (replaces 3x3 Grid only when viewing Enemy in Story Mode)
	_enemy_story_intel = Label.new()
	_enemy_story_intel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enemy_story_intel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_enemy_story_intel.add_theme_color_override("font_color", Color("#E6E2F0"))
	_enemy_story_intel.visible = false
	right_vbox.add_child(_enemy_story_intel)

	# Shared 3x3 Formation Grid
	_formation_grid = GridContainer.new()
	_formation_grid.columns = 3
	_formation_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_formation_grid.add_theme_constant_override("h_separation", 8)
	_formation_grid.add_theme_constant_override("v_separation", 8)
	right_vbox.add_child(_formation_grid)

	for row in range(FormationManager.ROWS):
		for col in range(FormationManager.COLS):
			var slot := Vector2i(col, row)
			var btn := Button.new()
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(90, 78)
			btn.pressed.connect(_on_formation_slot_clicked.bind(slot))
			btn.gui_input.connect(_on_formation_slot_gui_input.bind(slot))
			_formation_grid.add_child(btn)
			_slot_buttons[slot] = btn

	_combat_count_lbl = Label.new()
	_combat_count_lbl.text = "Combat 0 / 4"
	_combat_count_lbl.add_theme_font_size_override("font_size", 13)
	_combat_count_lbl.add_theme_color_override("font_color", Color("#C9C3DA"))
	right_vbox.add_child(_combat_count_lbl)

	# Support Slots Section
	_support_section = VBoxContainer.new()
	_support_section.add_theme_constant_override("separation", 5)
	right_vbox.add_child(_support_section)

	var sup_title := Label.new()
	sup_title.text = "Support"
	sup_title.add_theme_font_size_override("font_size", 14)
	sup_title.add_theme_color_override("font_color", Color("#F8F8F5"))
	_support_section.add_child(sup_title)

	_support_slots_hbox = HBoxContainer.new()
	_support_slots_hbox.add_theme_constant_override("separation", 8)
	_support_slots_hbox.custom_minimum_size = Vector2(0, 56)
	_support_section.add_child(_support_slots_hbox)

	_support_count_lbl = Label.new()
	_support_count_lbl.text = "Support 0 / 2"
	_support_count_lbl.add_theme_font_size_override("font_size", 13)
	_support_count_lbl.add_theme_color_override("font_color", Color("#C9C3DA"))
	_support_section.add_child(_support_count_lbl)

	# Start Battle Button (Violet Brand Identity)
	_start_btn = Button.new()
	_start_btn.text = "Start Battle"
	_start_btn.custom_minimum_size = Vector2(0, 44)
	var start_st := StyleBoxFlat.new()
	start_st.bg_color = Color("#7953B5")
	start_st.set_corner_radius_all(8)
	_start_btn.add_theme_stylebox_override("normal", start_st)
	var start_hover := start_st.duplicate() as StyleBoxFlat
	start_hover.bg_color = Color("#8D66CA")
	_start_btn.add_theme_stylebox_override("hover", start_hover)
	_start_btn.add_theme_font_size_override("font_size", 17)
	_start_btn.pressed.connect(_on_start_battle_pressed)
	right_vbox.add_child(_start_btn)

	_build_skill_order_modal()

func _make_surface_panel() -> PanelContainer:
	var p := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.09, 0.08, 0.13, 0.94)
	st.set_border_width_all(1)
	st.border_color = Color("#2C263B")
	st.set_corner_radius_all(10)
	st.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", st)
	return p

func _build_skill_order_modal() -> void:
	_skill_order_overlay = Control.new()
	_skill_order_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skill_order_overlay.visible = false
	add_child(_skill_order_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.05, 0.78)
	_skill_order_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skill_order_overlay.add_child(center)

	var modal := PanelContainer.new()
	modal.custom_minimum_size = Vector2(680, 360)
	var mst := StyleBoxFlat.new()
	mst.bg_color = Color("#1B1726")
	mst.set_border_width_all(2)
	mst.border_color = Color("#7953B5")
	mst.set_corner_radius_all(12)
	mst.set_content_margin_all(18)
	modal.add_theme_stylebox_override("panel", mst)
	center.add_child(modal)

	var mvbox := VBoxContainer.new()
	mvbox.add_theme_constant_override("separation", 12)
	modal.add_child(mvbox)

	var mhdr := HBoxContainer.new()
	mvbox.add_child(mhdr)

	var mtitle := Label.new()
	mtitle.text = "EX Skill Card Order"
	mtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mtitle.add_theme_font_size_override("font_size", 18)
	mtitle.add_theme_color_override("font_color", Color("#F8F8F5"))
	mhdr.add_child(mtitle)

	var close_btn := Button.new()
	close_btn.text = "Done"
	close_btn.custom_minimum_size = Vector2(84, 32)
	close_btn.pressed.connect(func(): _skill_order_overlay.visible = false)
	mhdr.add_child(close_btn)

	var hand_lbl := Label.new()
	hand_lbl.text = "Starting Hand (Cards 1 – %d)" % config.card_hand_size
	hand_lbl.add_theme_font_size_override("font_size", 13)
	hand_lbl.add_theme_color_override("font_color", Color("#67D6A3"))
	mvbox.add_child(hand_lbl)

	_hand_order_hbox = HBoxContainer.new()
	_hand_order_hbox.add_theme_constant_override("separation", 10)
	_hand_order_hbox.custom_minimum_size = Vector2(0, 108)
	mvbox.add_child(_hand_order_hbox)

	var queue_lbl := Label.new()
	queue_lbl.text = "Card Queue (Next Card & Reserve)"
	queue_lbl.add_theme_font_size_override("font_size", 13)
	queue_lbl.add_theme_color_override("font_color", Color("#B9A6E6"))
	mvbox.add_child(queue_lbl)

	_queue_order_hbox = HBoxContainer.new()
	_queue_order_hbox.add_theme_constant_override("separation", 10)
	_queue_order_hbox.custom_minimum_size = Vector2(0, 108)
	mvbox.add_child(_queue_order_hbox)

func _open_skill_order_modal() -> void:
	_refresh_skill_order_modal()
	_skill_order_overlay.visible = true

func _refresh_skill_order_modal() -> void:
	for c in _hand_order_hbox.get_children():
		c.queue_free()
	for c in _queue_order_hbox.get_children():
		c.queue_free()

	var ordered := formation_manager.get_skill_order_units()
	if ordered.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Select party members first to configure Skill Order."
		_hand_order_hbox.add_child(empty_lbl)
		return

	for i in range(ordered.size()):
		var u: UnitData = ordered[i]
		var card := _make_skill_order_card(u, i, ordered.size())
		if i < config.card_hand_size:
			_hand_order_hbox.add_child(card)
		else:
			_queue_order_hbox.add_child(card)

func _make_skill_order_card(u: UnitData, index: int, total: int) -> PanelContainer:
	var atk_col := CombatEnums.attack_type_color(u.attack_type)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(180, 102)
	var st := StyleBoxFlat.new()
	st.bg_color = atk_col.darkened(0.65)
	st.set_border_width_all(2)
	st.border_color = atk_col
	st.set_corner_radius_all(8)
	st.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", st)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	p.add_child(vbox)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vbox.add_child(top)

	var av := PortraitAvatar.new()
	av.custom_minimum_size = Vector2(40, 40)
	av.setup(u.primary_color, u.secondary_color, false)
	top.add_child(av)

	var txt_v := VBoxContainer.new()
	txt_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(txt_v)

	var name_l := Label.new()
	name_l.text = "#%d %s" % [index + 1, u.display_name]
	name_l.add_theme_font_size_override("font_size", 13)
	name_l.add_theme_color_override("font_color", Color("#FFFFFF"))
	txt_v.add_child(name_l)

	var sk_l := Label.new()
	sk_l.text = "%s (C%d)" % [u.ex_skill.display_name if u.ex_skill else "—", int(u.ex_skill.cost) if u.ex_skill else 0]
	sk_l.add_theme_font_size_override("font_size", 11)
	sk_l.add_theme_color_override("font_color", Color("#D8D4E6"))
	txt_v.add_child(sk_l)

	var move_row := HBoxContainer.new()
	move_row.alignment = BoxContainer.ALIGNMENT_CENTER
	move_row.add_theme_constant_override("separation", 8)
	vbox.add_child(move_row)

	var left_btn := Button.new()
	left_btn.text = "<"
	left_btn.custom_minimum_size = Vector2(46, 24)
	left_btn.disabled = (index == 0)
	left_btn.pressed.connect(func():
		formation_manager.swap_skill_order(index, index - 1)
		_refresh_skill_order_modal()
	)
	move_row.add_child(left_btn)

	var right_btn := Button.new()
	right_btn.text = ">"
	right_btn.custom_minimum_size = Vector2(46, 24)
	right_btn.disabled = (index >= total - 1)
	right_btn.pressed.connect(func():
		formation_manager.swap_skill_order(index, index + 1)
		_refresh_skill_order_modal()
	)
	move_row.add_child(right_btn)

	return p

func _select_stage(index: int) -> void:
	if index < 0 or index >= stages.size():
		return
	current_stage_index = index
	stage_changed.emit(stages[current_stage_index])
	refresh_view()

func _on_toggle_mode() -> void:
	game_mode = CombatEnums.GameMode.STORY if game_mode == CombatEnums.GameMode.SANDBOX else CombatEnums.GameMode.SANDBOX
	mode_changed.emit(game_mode)
	refresh_view()

func _on_reset_formation() -> void:
	if formation_tab == FormationTab.PLAYER:
		formation_manager.clear_player()
		selected_roster_unit = null
	elif game_mode == CombatEnums.GameMode.SANDBOX and current_stage_index < stages.size():
		# Reset enemy formation back to stage default
		stage_changed.emit(stages[current_stage_index])
		return
	formation_updated.emit()
	refresh_view()

func _on_start_battle_pressed() -> void:
	if formation_manager.get_player_combat_count() <= 0:
		return
	start_battle_requested.emit(stages[current_stage_index], game_mode)

func _on_library_card_clicked(u: UnitData) -> void:
	formation_tab = FormationTab.PLAYER
	if u.unit_type == CombatEnums.UnitType.SUPPORT:
		if formation_manager.has_player_unit(u.unit_id):
			formation_manager.remove_player_unit(u.unit_id)
		else:
			formation_manager.add_player_support(u)
		formation_updated.emit()
		refresh_view()
		return

	# Multi-select workflow for Combat units:
	# - If not in party: auto-place into first open slot AND select for optional manual slot placement
	# - If already in party & currently selected: remove from party; otherwise highlight for slot move
	if not formation_manager.has_player_unit(u.unit_id):
		if formation_manager.auto_place_player_combat(u):
			selected_roster_unit = u
			formation_updated.emit()
		else:
			selected_roster_unit = u # Allows replacing an occupied slot when clicked
	elif selected_roster_unit == u:
		formation_manager.remove_player_unit(u.unit_id)
		selected_roster_unit = null
		formation_updated.emit()
	else:
		selected_roster_unit = u
	refresh_view()

func _on_formation_slot_clicked(slot: Vector2i) -> void:
	if formation_tab == FormationTab.ENEMY:
		if game_mode != CombatEnums.GameMode.SANDBOX:
			return
		if selected_enemy_slot == Vector2i(-1, -1):
			if formation_manager.enemy_grid.has(slot):
				selected_enemy_slot = slot
		else:
			formation_manager.move_or_swap_enemy_slot(selected_enemy_slot, slot)
			selected_enemy_slot = Vector2i(-1, -1)
		refresh_view()
		return

	# Player Formation tab
	if selected_roster_unit != null:
		if formation_manager.place_player_combat(selected_roster_unit, slot):
			selected_roster_unit = null
			formation_updated.emit()
		refresh_view()
	elif formation_manager.player_grid.has(slot):
		selected_roster_unit = formation_manager.player_grid[slot]
		refresh_view()

func _on_formation_slot_gui_input(event: InputEvent, slot: Vector2i) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if formation_tab == FormationTab.PLAYER:
			if formation_manager.player_grid.has(slot):
				formation_manager.remove_player_slot(slot)
				selected_roster_unit = null
				formation_updated.emit()
				refresh_view()
		elif game_mode == CombatEnums.GameMode.SANDBOX:
			if formation_manager.enemy_grid.has(slot):
				formation_manager.remove_enemy_slot(slot)
				selected_enemy_slot = Vector2i(-1, -1)
				refresh_view()

func refresh_view() -> void:
	var stage: StageData = stages[current_stage_index] if not stages.is_empty() else null
	_mode_btn.text = "Mode: SANDBOX" if game_mode == CombatEnums.GameMode.SANDBOX else "Mode: STORY"

	# Style Role Filter pills
	for k in _role_filter_btns.keys():
		var b: Button = _role_filter_btns[k]
		var st := StyleBoxFlat.new()
		st.bg_color = Color("#342A4A") if k == role_filter else Color(0.14, 0.13, 0.19, 0.85)
		st.set_border_width_all(1)
		st.border_color = Color("#7953B5") if k == role_filter else Color("#2C263B")
		st.set_corner_radius_all(6)
		b.add_theme_stylebox_override("normal", st)

	# Style Attack Type filter dots
	for k in _atk_filter_btns.keys():
		var b: Button = _atk_filter_btns[k]
		var st := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		if st == null:
			st = StyleBoxFlat.new()
			st.set_corner_radius_all(6)
		st.set_border_width_all(2 if k == attack_filter else 0)
		st.border_color = Color("#FFFFFF")
		b.add_theme_stylebox_override("normal", st)

	# Rebuild Character Library Grid
	for child in _library_grid.get_children():
		child.queue_free()

	for u in roster:
		if not _passes_filters(u):
			continue
		var unlocked := (game_mode == CombatEnums.GameMode.SANDBOX) or u.is_initial_party or (stage != null and (stage.allow_full_roster_in_story or stage.default_player_ids.has(u.unit_id)))
		_library_grid.add_child(_make_character_card(u, unlocked))

	# Bottom-Left Toolbar counters
	var total_selected := formation_manager.get_player_combat_count() + formation_manager.get_player_support_count()
	var max_total := config.max_combat_units + config.max_support_units
	_selected_total_lbl.text = "Selected %d / %d" % [total_selected, max_total]
	_skill_order_btn.disabled = (total_selected == 0)

	# Player / Enemy Toggle styling
	_style_tab_btn(_tab_player_btn, formation_tab == FormationTab.PLAYER, Color("#7953B5"))
	_style_tab_btn(_tab_enemy_btn, formation_tab == FormationTab.ENEMY, Color("#C84B5A"))

	# Right Panel Grid Refresh
	if formation_tab == FormationTab.PLAYER:
		_col_header_labels[0].text = "Back"
		_col_header_labels[1].text = "Mid"
		_col_header_labels[2].text = "Front"
		_enemy_story_intel.visible = false
		_formation_grid.visible = true
		_support_section.visible = true
		_refresh_grid_slots(formation_manager.player_grid, false)
		_combat_count_lbl.text = "Combat %d / %d" % [formation_manager.get_player_combat_count(), config.max_combat_units]
	else:
		_col_header_labels[0].text = "Front"
		_col_header_labels[1].text = "Mid"
		_col_header_labels[2].text = "Back"
		_support_section.visible = false
		if game_mode == CombatEnums.GameMode.STORY:
			_formation_grid.visible = false
			_enemy_story_intel.visible = true
			_enemy_story_intel.text = "%s\n\n[Enemy Formation is hidden in Story Mode until Battle begins.]" % (stage.enemy_intel_summary if stage else "")
			_combat_count_lbl.text = "Enemy Intel (Story Mode)"
		else:
			_enemy_story_intel.visible = false
			_formation_grid.visible = true
			_refresh_grid_slots(formation_manager.enemy_grid, true)
			_combat_count_lbl.text = "Enemy Units: %d  (Click to Move/Swap)" % formation_manager.enemy_grid.size()

	# Support Slots Refresh
	for child in _support_slots_hbox.get_children():
		child.queue_free()
	for i in range(config.max_support_units):
		var sbtn := Button.new()
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(8)
		st.set_border_width_all(1)
		if i < formation_manager.player_supports.size():
			var su: UnitData = formation_manager.player_supports[i]
			sbtn.text = ""
			st.bg_color = Color(0.14, 0.16, 0.22, 0.95)
			st.border_color = su.primary_color
			var h := HBoxContainer.new()
			h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			h.offset_left = 8; h.offset_right = -8
			h.alignment = BoxContainer.ALIGNMENT_CENTER
			h.add_theme_constant_override("separation", 8)
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sbtn.add_child(h)
			var av := PortraitAvatar.new()
			av.custom_minimum_size = Vector2(38, 38)
			av.setup(su.primary_color, su.secondary_color, false)
			h.add_child(av)
			var lbl := Label.new()
			lbl.text = su.display_name
			lbl.add_theme_font_size_override("font_size", 13)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(lbl)
			sbtn.pressed.connect(func():
				formation_manager.remove_player_unit(su.unit_id)
				formation_updated.emit()
				refresh_view()
			)
		else:
			sbtn.text = "+"
			st.bg_color = Color(0.08, 0.08, 0.12, 0.85)
			st.border_color = Color("#2C263B")
		sbtn.add_theme_stylebox_override("normal", st)
		_support_slots_hbox.add_child(sbtn)

	_support_count_lbl.text = "Support %d / %d" % [formation_manager.get_player_support_count(), config.max_support_units]
	_start_btn.disabled = formation_manager.get_player_combat_count() <= 0

func _passes_filters(u: UnitData) -> bool:
	if role_filter == RoleFilter.COMBAT and u.unit_type != CombatEnums.UnitType.COMBAT:
		return false
	if role_filter == RoleFilter.SUPPORT and u.unit_type != CombatEnums.UnitType.SUPPORT:
		return false
	if attack_filter != -1 and int(u.attack_type) != attack_filter:
		return false
	return true

func _make_character_card(u: UnitData, unlocked: bool) -> Button:
	var atk_col := CombatEnums.attack_type_color(u.attack_type)
	var in_party := formation_manager.has_player_unit(u.unit_id)
	var is_active := (selected_roster_unit == u)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(124, 142)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.disabled = not unlocked
	btn.text = ""

	var st := StyleBoxFlat.new()
	st.bg_color = atk_col.darkened(0.76) if unlocked else Color(0.10, 0.10, 0.13, 0.8)
	st.set_border_width_all(3 if is_active else 2)
	st.border_color = Color("#FFFFFF") if is_active else (atk_col if unlocked else Color("#383445"))
	st.set_corner_radius_all(8)
	btn.add_theme_stylebox_override("normal", st)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 2; vbox.offset_right = -2; vbox.offset_top = 2; vbox.offset_bottom = -2
	vbox.add_theme_constant_override("separation", 0)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vbox)

	# Colored Top Header Strip (Rarity + Attack Type Icon + Selected Checkmark)
	var hdr := PanelContainer.new()
	hdr.custom_minimum_size = Vector2(0, 22)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hst := StyleBoxFlat.new()
	hst.bg_color = atk_col if unlocked else Color("#403B4D")
	hst.corner_radius_top_left = 6
	hst.corner_radius_top_right = 6
	hst.set_content_margin_all(2)
	hdr.add_theme_stylebox_override("panel", hst)
	vbox.add_child(hdr)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(hbox)

	var rar_lbl := Label.new()
	rar_lbl.text = " %s" % CombatEnums.rarity_name(u.rarity)
	rar_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rar_lbl.add_theme_font_size_override("font_size", 11)
	rar_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	rar_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(rar_lbl)

	var tag_lbl := Label.new()
	tag_lbl.text = "%s %s " % [CombatEnums.attack_type_icon(u.attack_type), "✓" if in_party else ""]
	tag_lbl.add_theme_font_size_override("font_size", 11)
	tag_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(tag_lbl)

	# Face Portrait
	var av := PortraitAvatar.new()
	av.size_flags_vertical = Control.SIZE_EXPAND_FILL
	av.setup(u.primary_color, u.secondary_color, false)
	vbox.add_child(av)

	# Character Name Footer
	var foot := PanelContainer.new()
	foot.custom_minimum_size = Vector2(0, 22)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fst := StyleBoxFlat.new()
	fst.bg_color = Color(0.06, 0.05, 0.09, 0.85)
	fst.corner_radius_bottom_left = 6
	fst.corner_radius_bottom_right = 6
	foot.add_theme_stylebox_override("panel", fst)
	vbox.add_child(foot)

	var name_lbl := Label.new()
	name_lbl.text = u.display_name
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", Color("#F8F8F5") if unlocked else Color("#7A7587"))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(name_lbl)

	btn.pressed.connect(_on_library_card_clicked.bind(u))
	return btn

func _refresh_grid_slots(grid_dict: Dictionary, is_enemy: bool) -> void:
	for slot in _slot_buttons.keys():
		var btn: Button = _slot_buttons[slot]
		for child in btn.get_children():
			child.queue_free()

		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(8)
		st.set_border_width_all(2)

		var is_sel_slot: bool = (is_enemy and selected_enemy_slot == slot) or (not is_enemy and selected_roster_unit != null and grid_dict.has(slot) and grid_dict[slot] == selected_roster_unit)
		if grid_dict.has(slot):
			var u: UnitData = grid_dict[slot]
			var border_col := CombatEnums.defense_type_color(u.defense_type) if is_enemy else CombatEnums.attack_type_color(u.attack_type)
			btn.text = ""
			st.bg_color = border_col.darkened(0.75)
			st.border_color = Color("#FFFFFF") if is_sel_slot else border_col

			var v := VBoxContainer.new()
			v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			v.offset_left = 4; v.offset_right = -4; v.offset_top = 4; v.offset_bottom = -4
			v.add_theme_constant_override("separation", 2)
			v.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(v)

			var av := PortraitAvatar.new()
			av.size_flags_vertical = Control.SIZE_EXPAND_FILL
			av.setup(u.primary_color, u.secondary_color, is_enemy)
			v.add_child(av)

			var nl := Label.new()
			nl.text = u.display_name
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nl.add_theme_font_size_override("font_size", 11)
			nl.add_theme_color_override("font_color", Color("#F8F8F5"))
			nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(nl)
		else:
			btn.text = "+"
			st.bg_color = Color(0.06, 0.06, 0.09, 0.85)
			st.border_color = Color("#2A2438")
		btn.add_theme_stylebox_override("normal", st)

func _style_tab_btn(btn: Button, active: bool, accent: Color) -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = accent.darkened(0.55) if active else Color(0.10, 0.09, 0.14, 0.9)
	st.set_border_width_all(2 if active else 1)
	st.border_color = accent if active else Color("#2C263B")
	st.set_corner_radius_all(6)
	btn.add_theme_stylebox_override("normal", st)
