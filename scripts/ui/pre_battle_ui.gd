class_name PreBattleUI
extends Control
## 2D Party Selection & Ordered Party Slots UI (M2D-02 — Blue Archive Style, NO 3x3 Formation Grid):
## - Left Panel (60%): Filters, Scrollable Character Library Grid, Fixed Bottom-Left Party Settings Toolbar
## - Right Panel (40%): Ordered Combat Slots (Slot 1 -> Slot 4 left-to-right), Support Slots (Max 2),
##                      Enemy Intel summary, and Start Battle button.
## - Skill Order Modal: Configure Starting Hand (1-3) & Card Queue (4+) passed to SkillCardManager.

signal start_battle_requested(stage: StageData, game_mode: CombatEnums.GameMode)
signal stage_changed(stage: StageData)
signal mode_changed(game_mode: CombatEnums.GameMode)
signal pvp_toggled(enabled: bool)
signal party_updated()
signal test_enemy_set_requested(set_dict: Dictionary)
signal play_pve_stage_requested(stage_dict: Dictionary, single_wave_index: int)

enum RoleFilter { ALL, COMBAT, SUPPORT }

var config: BattleConfig
var party_setup: PartySetupManager
var registry: GameDataRegistry
var enemy_preset_manager: EnemyPresetManager
var character_config_manager: CharacterConfigManager
var character_artwork_manager: CharacterArtworkManager
var enemy_config_manager: EnemyConfigManager
var enemy_set_manager: EnemySetManager
var stage_config_manager: StageConfigManager
var roster: Array[UnitData] = []
var stages: Array[StageData] = []

var current_stage_index: int = 0
var game_mode: CombatEnums.GameMode = CombatEnums.GameMode.SANDBOX
var role_filter: RoleFilter = RoleFilter.ALL
var attack_filter: int = -1 # -1 = All

# Top bar & Left panel refs
var _stage_option: OptionButton
var _mode_btn: Button
var _pvp_btn: Button
var _role_filter_btns: Dictionary = {}
var _atk_filter_btns: Dictionary = {}
var _library_grid: GridContainer
var _selected_total_lbl: Label
var _skill_order_btn: Button

# Right panel refs (Ordered Party Slots — NO 3x3 grid)
var _combat_slots_hbox: HBoxContainer
var _combat_count_lbl: Label
var _support_slots_hbox: HBoxContainer
var _support_count_lbl: Label
var _enemy_intel_label: Label
var _enemy_setup_btn: Button
var _start_btn: Button

# Skill Order Modal refs
var _skill_order_overlay: Control
var _hand_order_hbox: HBoxContainer
var _queue_order_hbox: HBoxContainer

# Enemy Squad Setup & Preset Library Modal refs (T02-06)
var _enemy_setup_overlay: Control
var _enemy_ai_profile_opt: OptionButton
var _enemy_template_opt: OptionButton
var _enemy_add_depth_opt: OptionButton
var _enemy_add_lane_opt: OptionButton
var _enemy_list_vbox: VBoxContainer
var _enemy_catalog: Array[UnitData] = []

var _preset_name_input: LineEdit
var _preset_active_lbl: Label
var _preset_status_lbl: Label
var _preset_overwrite_btn: Button
var _preset_rename_btn: Button
var _preset_dup_btn: Button
var _preset_del_btn: Button
var _preset_list_vbox: VBoxContainer
var _delete_confirm_overlay: Control
var _delete_confirm_lbl: Label
var _pending_delete_preset_id: String = ""

# Playable Character Editor & Config Library Modal (T02-08)
var _char_editor_modal: CharacterEditorModal
# Enemy Editor & Config Library Modal (T02-10)
var _enemy_editor_modal: EnemyEditorModal
# Enemy Set Library & Formation Preview Modal (T02-11)
var _enemy_set_modal: EnemySetEditorModal
# PvE Stage & Wave Editor Modal (T02-12)
var _stage_editor_modal: StageEditorModal

func setup(
	p_config: BattleConfig,
	p_party_setup: PartySetupManager,
	p_roster: Array[UnitData],
	p_stages: Array[StageData],
	p_registry: GameDataRegistry = null,
	p_preset_manager: EnemyPresetManager = null,
	p_char_config_manager: CharacterConfigManager = null,
	p_enemy_config_manager: EnemyConfigManager = null,
	p_enemy_set_manager: EnemySetManager = null,
	p_stage_config_manager: StageConfigManager = null,
	p_artwork_manager: CharacterArtworkManager = null
) -> void:
	config = p_config
	party_setup = p_party_setup
	registry = p_registry
	enemy_preset_manager = p_preset_manager if p_preset_manager != null else EnemyPresetManager.new()
	character_config_manager = p_char_config_manager if p_char_config_manager != null else CharacterConfigManager.new()
	character_artwork_manager = p_artwork_manager if p_artwork_manager != null else CharacterArtworkManager.new()
	enemy_config_manager = p_enemy_config_manager if p_enemy_config_manager != null else EnemyConfigManager.new()
	enemy_set_manager = p_enemy_set_manager if p_enemy_set_manager != null else EnemySetManager.new()
	stage_config_manager = p_stage_config_manager if p_stage_config_manager != null else StageConfigManager.new()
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
	title.text = "Party Setup — 2D Tactical Combat"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color("#F8F8F5"))
	top_bar.add_child(title)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(sp)

	_stage_option = OptionButton.new()
	_stage_option.custom_minimum_size = Vector2(250, 32)
	for s in stages:
		_stage_option.add_item("%s — %s" % [s.stage_id, s.stage_name])
	_stage_option.item_selected.connect(func(idx: int): _select_stage(idx))
	top_bar.add_child(_stage_option)

	_mode_btn = Button.new()
	_mode_btn.custom_minimum_size = Vector2(146, 32)
	_mode_btn.pressed.connect(_on_toggle_mode)
	top_bar.add_child(_mode_btn)

	_pvp_btn = Button.new()
	_pvp_btn.text = "PvP: OFF"
	_pvp_btn.tooltip_text = "Toggle PvP Competitive AI Mode (Wildflowers vs Wildflowers with Shared Cost & EX Skills)"
	_pvp_btn.custom_minimum_size = Vector2(126, 32)
	_pvp_btn.pressed.connect(_on_toggle_pvp)
	top_bar.add_child(_pvp_btn)

	var party_tag := Label.new()
	party_tag.text = "Wildflowers"
	party_tag.add_theme_font_size_override("font_size", 14)
	party_tag.add_theme_color_override("font_color", Color("#9E95B8"))
	top_bar.add_child(party_tag)

	# --- TWO-PANEL BODY (60% Left Character Library / 40% Right Ordered Party) ---
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root_vbox.add_child(body)

	# ==================== LEFT PANEL (60%) ====================
	var left_panel := _make_surface_panel()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 5.6
	body.add_child(left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_vbox)

	var lib_title := Label.new()
	lib_title.text = "Character Library"
	lib_title.add_theme_font_size_override("font_size", 17)
	lib_title.add_theme_color_override("font_color", Color("#F8F8F5"))
	left_vbox.add_child(lib_title)

	# Role Filters: All / Combat / Support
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

	# Attack Type Filter Pills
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

	# Fixed Bottom-Left Party Settings Toolbar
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

	var char_edit_btn := Button.new()
	char_edit_btn.text = "Char Editor"
	char_edit_btn.custom_minimum_size = Vector2(104, 34)
	var ce_st := StyleBoxFlat.new()
	ce_st.bg_color = Color("#2C4A5E")
	ce_st.set_border_width_all(1)
	ce_st.border_color = Color("#63B2D6")
	ce_st.set_corner_radius_all(6)
	char_edit_btn.add_theme_stylebox_override("normal", ce_st)
	char_edit_btn.pressed.connect(func(): _open_character_editor(null))
	tb_hbox.add_child(char_edit_btn)

	var enemy_edit_btn := Button.new()
	enemy_edit_btn.text = "Enemy Editor"
	enemy_edit_btn.custom_minimum_size = Vector2(106, 34)
	var ee_st := StyleBoxFlat.new()
	ee_st.bg_color = Color("#542C3D")
	ee_st.set_border_width_all(1)
	ee_st.border_color = Color("#D65A6E")
	ee_st.set_corner_radius_all(6)
	enemy_edit_btn.add_theme_stylebox_override("normal", ee_st)
	enemy_edit_btn.pressed.connect(func(): _open_enemy_editor(null))
	tb_hbox.add_child(enemy_edit_btn)

	var enemy_set_btn := Button.new()
	enemy_set_btn.text = "Enemy Sets"
	enemy_set_btn.custom_minimum_size = Vector2(96, 34)
	var esb_st := StyleBoxFlat.new()
	esb_st.bg_color = Color("#1F4D40")
	esb_st.set_border_width_all(1)
	esb_st.border_color = Color("#39A882")
	esb_st.set_corner_radius_all(6)
	enemy_set_btn.add_theme_stylebox_override("normal", esb_st)
	enemy_set_btn.pressed.connect(func(): _open_enemy_set_editor(""))
	tb_hbox.add_child(enemy_set_btn)

	var stage_edit_btn := Button.new()
	stage_edit_btn.text = "Stage Editor"
	stage_edit_btn.custom_minimum_size = Vector2(102, 34)
	var seb_st := StyleBoxFlat.new()
	seb_st.bg_color = Color("#3F2C63")
	seb_st.set_border_width_all(1)
	seb_st.border_color = Color("#8E5CD6")
	seb_st.set_corner_radius_all(6)
	stage_edit_btn.add_theme_stylebox_override("normal", seb_st)
	stage_edit_btn.pressed.connect(func(): _open_stage_editor(""))
	tb_hbox.add_child(stage_edit_btn)

	var presets_btn := Button.new()
	presets_btn.text = "Presets"
	presets_btn.custom_minimum_size = Vector2(72, 34)
	presets_btn.disabled = true
	presets_btn.tooltip_text = "Reserved for Player Party Presets"
	tb_hbox.add_child(presets_btn)

	# ==================== RIGHT PANEL (40% — ORDERED PARTY SLOTS) ====================
	var right_panel := _make_surface_panel()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 4.4
	body.add_child(right_panel)

	var right_vbox := VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 10)
	right_panel.add_child(right_vbox)

	var hdr := HBoxContainer.new()
	right_vbox.add_child(hdr)

	var party_title := Label.new()
	party_title.text = "Ordered Combat Party (Slot 1 → Slot 4)"
	party_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	party_title.add_theme_font_size_override("font_size", 16)
	party_title.add_theme_color_override("font_color", Color("#F8F8F5"))
	hdr.add_child(party_title)

	var reset_btn := Button.new()
	reset_btn.text = "Clear"
	reset_btn.custom_minimum_size = Vector2(68, 28)
	reset_btn.pressed.connect(_on_clear_party)
	hdr.add_child(reset_btn)

	var hint_lbl := Label.new()
	hint_lbl.text = "Slot 1 leads entry • Use < > to reorder • Attack Range determines frontline"
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color("#A79EC4"))
	right_vbox.add_child(hint_lbl)

	# Ordered Combat Slots Row (Slot 1 -> Slot 4)
	_combat_slots_hbox = HBoxContainer.new()
	_combat_slots_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_combat_slots_hbox.add_theme_constant_override("separation", 8)
	_combat_slots_hbox.custom_minimum_size = Vector2(0, 178)
	right_vbox.add_child(_combat_slots_hbox)

	_combat_count_lbl = Label.new()
	_combat_count_lbl.text = "Combat 0 / 4"
	_combat_count_lbl.add_theme_font_size_override("font_size", 13)
	_combat_count_lbl.add_theme_color_override("font_color", Color("#C9C3DA"))
	right_vbox.add_child(_combat_count_lbl)

	# Support Slots Section (Max 2 Off-field)
	var sup_title := Label.new()
	sup_title.text = "Support Members (Off-Field)"
	sup_title.add_theme_font_size_override("font_size", 14)
	sup_title.add_theme_color_override("font_color", Color("#F8F8F5"))
	right_vbox.add_child(sup_title)

	_support_slots_hbox = HBoxContainer.new()
	_support_slots_hbox.add_theme_constant_override("separation", 8)
	_support_slots_hbox.custom_minimum_size = Vector2(0, 56)
	right_vbox.add_child(_support_slots_hbox)

	_support_count_lbl = Label.new()
	_support_count_lbl.text = "Support 0 / 2"
	_support_count_lbl.add_theme_font_size_override("font_size", 13)
	_support_count_lbl.add_theme_color_override("font_color", Color("#C9C3DA"))
	right_vbox.add_child(_support_count_lbl)

	# Stage Enemy Intel Card
	var intel_panel := PanelContainer.new()
	var ist := StyleBoxFlat.new()
	ist.bg_color = Color(0.13, 0.10, 0.16, 0.90)
	ist.set_border_width_all(1)
	ist.border_color = Color("#4B3652")
	ist.set_corner_radius_all(8)
	ist.set_content_margin_all(10)
	intel_panel.add_theme_stylebox_override("panel", ist)
	right_vbox.add_child(intel_panel)

	var intel_vbox := VBoxContainer.new()
	intel_vbox.add_theme_constant_override("separation", 4)
	intel_panel.add_child(intel_vbox)

	var intel_hdr_row := HBoxContainer.new()
	intel_vbox.add_child(intel_hdr_row)

	var intel_hdr := Label.new()
	intel_hdr.text = "Enemy Squad"
	intel_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intel_hdr.add_theme_font_size_override("font_size", 13)
	intel_hdr.add_theme_color_override("font_color", Color("#E8929E"))
	intel_hdr_row.add_child(intel_hdr)

	_enemy_setup_btn = Button.new()
	_enemy_setup_btn.text = "Edit Enemies"
	_enemy_setup_btn.custom_minimum_size = Vector2(112, 26)
	var es_st := StyleBoxFlat.new()
	es_st.bg_color = Color("#4B2838")
	es_st.set_border_width_all(1)
	es_st.border_color = Color("#C84B5A")
	es_st.set_corner_radius_all(6)
	_enemy_setup_btn.add_theme_stylebox_override("normal", es_st)
	_enemy_setup_btn.pressed.connect(_open_enemy_setup_modal)
	intel_hdr_row.add_child(_enemy_setup_btn)

	_enemy_intel_label = Label.new()
	_enemy_intel_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enemy_intel_label.add_theme_font_size_override("font_size", 11)
	_enemy_intel_label.add_theme_color_override("font_color", Color("#DDD7EC"))
	intel_vbox.add_child(_enemy_intel_label)

	# Start Battle Button (Violet Brand Identity)
	_start_btn = Button.new()
	_start_btn.text = "Start Battle"
	_start_btn.custom_minimum_size = Vector2(0, 46)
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
	_build_enemy_setup_modal()

	_char_editor_modal = CharacterEditorModal.new()
	_char_editor_modal.name = "CharacterEditorModal"
	add_child(_char_editor_modal)
	_char_editor_modal.setup(registry, character_config_manager, party_setup, enemy_preset_manager, character_artwork_manager)
	_char_editor_modal.library_changed.connect(refresh_view)
	_char_editor_modal.character_applied.connect(func(_u: UnitData): refresh_view())
	_char_editor_modal.artwork_changed.connect(func(_cid: String): refresh_view())

	_enemy_editor_modal = EnemyEditorModal.new()
	_enemy_editor_modal.name = "EnemyEditorModal"
	add_child(_enemy_editor_modal)
	_enemy_editor_modal.setup(registry, enemy_config_manager, enemy_set_manager)
	_enemy_editor_modal.enemy_library_changed.connect(refresh_view)

	_enemy_set_modal = EnemySetEditorModal.new()
	_enemy_set_modal.name = "EnemySetEditorModal"
	add_child(_enemy_set_modal)
	_enemy_set_modal.setup(registry, enemy_set_manager, config, stage_config_manager)
	_enemy_set_modal.enemy_set_library_changed.connect(refresh_view)
	_enemy_set_modal.test_enemy_set_requested.connect(func(sd: Dictionary): test_enemy_set_requested.emit(sd))

	_stage_editor_modal = StageEditorModal.new()
	_stage_editor_modal.name = "StageEditorModal"
	add_child(_stage_editor_modal)
	_stage_editor_modal.setup(registry, enemy_config_manager, enemy_set_manager, stage_config_manager)
	_stage_editor_modal.stage_library_changed.connect(refresh_view)
	_stage_editor_modal.play_stage_requested.connect(func(sd: Dictionary, w_idx: int): play_pve_stage_requested.emit(sd, w_idx))
	_stage_editor_modal.open_enemy_set_requested.connect(func(set_id: String): _open_enemy_set_editor(set_id))

func _open_character_editor(unit: UnitData = null) -> void:
	if _char_editor_modal != null:
		_char_editor_modal.open_for_character(unit)

func _open_enemy_editor(enemy: UnitData = null) -> void:
	if _enemy_editor_modal != null:
		_enemy_editor_modal.open_for_enemy(enemy)

func _open_enemy_set_editor(set_id: String = "") -> void:
	if _enemy_set_modal != null:
		_enemy_set_modal.open_for_set(set_id)

func _open_stage_editor(stage_id: String = "") -> void:
	if _stage_editor_modal != null:
		_stage_editor_modal.open_for_stage(stage_id)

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

	var ordered := party_setup.get_skill_order_units()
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

	var sk_tex: Texture2D = character_artwork_manager.get_slot_texture(u.unit_id, "skill_card", u.get_asset_character_id()) if character_artwork_manager != null else null
	if sk_tex != null:
		var tr := TextureRect.new()
		tr.texture = sk_tex
		tr.custom_minimum_size = Vector2(40, 40)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		top.add_child(tr)
	else:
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
		party_setup.swap_skill_order(index, index - 1)
		_refresh_skill_order_modal()
	)
	move_row.add_child(left_btn)

	var right_btn := Button.new()
	right_btn.text = ">"
	right_btn.custom_minimum_size = Vector2(46, 24)
	right_btn.disabled = (index >= total - 1)
	right_btn.pressed.connect(func():
		party_setup.swap_skill_order(index, index + 1)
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

func _on_toggle_pvp() -> void:
	party_setup.pvp_mode = not party_setup.pvp_mode
	if party_setup.pvp_mode and registry != null:
		party_setup.enemy_ai_profile = "COMPETITIVE"
		var pvp_team: Dictionary = registry.build_default_pvp_enemy_party()
		party_setup.set_enemies(pvp_team["combat"], pvp_team["supports"])
		# Ensure player has a full competitive Wildflowers squad ready if fewer than 4 combat units
		if party_setup.get_player_combat_count() < 4:
			for uid in ["nadeshiko", "nazuna", "kanna", "sumire", "hitomi"]:
				if registry.wildflowers_by_id.has(uid):
					party_setup.add_player_unit(registry.wildflowers_by_id[uid])
	elif not party_setup.pvp_mode and current_stage_index >= 0 and current_stage_index < stages.size():
		party_setup.enemy_ai_profile = "UNIVERSAL"
		stage_changed.emit(stages[current_stage_index])
		pvp_toggled.emit(false)
		return
	pvp_toggled.emit(party_setup.pvp_mode)
	refresh_view()

func _on_clear_party() -> void:
	party_setup.clear_player()
	party_updated.emit()
	refresh_view()

func _on_start_battle_pressed() -> void:
	if party_setup.get_player_combat_count() <= 0:
		return
	start_battle_requested.emit(stages[current_stage_index], game_mode)

func _on_library_card_clicked(u: UnitData) -> void:
	if party_setup.has_player_unit(u.unit_id):
		party_setup.remove_player_unit(u.unit_id)
	else:
		party_setup.add_player_unit(u)
	party_updated.emit()
	refresh_view()

func refresh_view() -> void:
	var stage: StageData = stages[current_stage_index] if not stages.is_empty() else null
	_mode_btn.text = "Mode: SANDBOX" if game_mode == CombatEnums.GameMode.SANDBOX else "Mode: STORY"
	if _pvp_btn != null:
		var is_pvp: bool = party_setup.pvp_mode
		_pvp_btn.text = "PvP: ON (AI)" if is_pvp else "PvP: OFF"
		var pst := StyleBoxFlat.new()
		pst.bg_color = Color("#A8324E") if is_pvp else Color(0.15, 0.13, 0.20, 0.92)
		pst.set_border_width_all(2 if is_pvp else 1)
		pst.border_color = Color("#FF7B9C") if is_pvp else Color("#4A4063")
		pst.set_corner_radius_all(6)
		_pvp_btn.add_theme_stylebox_override("normal", pst)
		_start_btn.text = "Start PvP Battle" if is_pvp else "Start Battle"

	for k in _role_filter_btns.keys():
		var b: Button = _role_filter_btns[k]
		var st := StyleBoxFlat.new()
		st.bg_color = Color("#342A4A") if k == role_filter else Color(0.14, 0.13, 0.19, 0.85)
		st.set_border_width_all(1)
		st.border_color = Color("#7953B5") if k == role_filter else Color("#2C263B")
		st.set_corner_radius_all(6)
		b.add_theme_stylebox_override("normal", st)

	for k in _atk_filter_btns.keys():
		var b: Button = _atk_filter_btns[k]
		var st := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		if st == null:
			st = StyleBoxFlat.new()
			st.set_corner_radius_all(6)
		st.set_border_width_all(2 if k == attack_filter else 0)
		st.border_color = Color("#FFFFFF")
		b.add_theme_stylebox_override("normal", st)

	# Rebuild Character Library Grid (includes ALL Original + Custom Playable Characters!)
	for child in _library_grid.get_children():
		child.queue_free()

	var playable_pool: Array[UnitData] = registry.get_all_playable_characters() if registry != null else roster
	for u in playable_pool:
		if not _passes_filters(u):
			continue
		var unlocked := u.is_custom_config or (game_mode == CombatEnums.GameMode.SANDBOX) or u.is_initial_party or (stage != null and (stage.allow_full_roster_in_story or stage.default_combat_ids.has(u.unit_id) or stage.default_support_ids.has(u.unit_id)))
		_library_grid.add_child(_make_character_card(u, unlocked))

	# Bottom-Left Toolbar counters
	var total_selected := party_setup.get_player_combat_count() + party_setup.get_player_support_count()
	var max_total := config.max_combat_units + config.max_support_units
	_selected_total_lbl.text = "Selected %d / %d" % [total_selected, max_total]
	_skill_order_btn.disabled = (total_selected == 0)

	# Rebuild Ordered Combat Slots (Slot 1 -> Slot 4)
	for child in _combat_slots_hbox.get_children():
		child.queue_free()
	for idx in range(config.max_combat_units):
		var u: UnitData = party_setup.combat_slots[idx] if idx < party_setup.combat_slots.size() else null
		_combat_slots_hbox.add_child(_make_ordered_combat_slot(u, idx, party_setup.combat_slots.size()))

	_combat_count_lbl.text = "Combat %d / %d" % [party_setup.get_player_combat_count(), config.max_combat_units]

	# Rebuild Support Slots (Max 2)
	for child in _support_slots_hbox.get_children():
		child.queue_free()
	for i in range(config.max_support_units):
		var sbtn := Button.new()
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(8)
		st.set_border_width_all(1)
		if i < party_setup.support_slots.size():
			var su: UnitData = party_setup.support_slots[i]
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
			av.custom_minimum_size = Vector2(36, 36)
			av.setup(su.primary_color, su.secondary_color, false)
			h.add_child(av)
			var lbl := Label.new()
			lbl.text = "%s (%s)" % [su.display_name, "CUSTOM" if su.is_custom_config else "SUP"]
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.add_theme_font_size_override("font_size", 11)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(lbl)
			var edit_sup := Button.new()
			edit_sup.text = "⚙"
			edit_sup.tooltip_text = "Inspect / Edit in Character Editor"
			edit_sup.custom_minimum_size = Vector2(26, 26)
			edit_sup.pressed.connect(func(): _open_character_editor(su))
			h.add_child(edit_sup)
			sbtn.pressed.connect(func():
				party_setup.remove_player_unit(su.unit_id)
				party_updated.emit()
				refresh_view()
			)
		else:
			sbtn.text = "+ Support"
			st.bg_color = Color(0.08, 0.08, 0.12, 0.85)
			st.border_color = Color("#2C263B")
		sbtn.add_theme_stylebox_override("normal", st)
		_support_slots_hbox.add_child(sbtn)

	_support_count_lbl.text = "Support %d / %d" % [party_setup.get_player_support_count(), config.max_support_units]
	var enemy_parts: Array[String] = []
	for e in party_setup.enemy_entries:
		enemy_parts.append("%s (%s/%s, %s-%s)" % [
			e.unit_data.display_name,
			CombatEnums.unit_class_name(e.unit_data.unit_class),
			CombatEnums.attack_type_name(e.unit_data.attack_type),
			CombatEnums.combat_position_name(e.unit_data.combat_position),
			PartySetupManager.spawn_lane_name(e.spawn_lane),
		])
	for es in party_setup.enemy_support_slots:
		enemy_parts.append("%s [Support]" % es.display_name)
	if enemy_parts.is_empty():
		_enemy_intel_label.text = "No enemies configured — click 'Edit Enemies' to add at least 1 enemy."
	else:
		var preset_tag := ("Preset: %s  |  " % party_setup.active_enemy_preset_name) if not party_setup.active_enemy_preset_name.is_empty() else ""
		var mode_tag := "[%sAI: %s]\n" % [preset_tag, party_setup.enemy_ai_profile]
		_enemy_intel_label.text = "%sEnemies (%d): %s" % [mode_tag, party_setup.enemy_entries.size(), ", ".join(enemy_parts)]
	_start_btn.disabled = (party_setup.get_player_combat_count() <= 0 or party_setup.enemy_entries.is_empty())

func _make_ordered_combat_slot(u: UnitData, idx: int, filled_count: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var st := StyleBoxFlat.new()
	st.set_corner_radius_all(8)
	st.set_border_width_all(2)
	st.set_content_margin_all(6)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	var slot_lbl := Label.new()
	slot_lbl.text = "SLOT %d%s" % [idx + 1, " ★" if idx == 0 else ""]
	slot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot_lbl.add_theme_font_size_override("font_size", 11)
	slot_lbl.add_theme_color_override("font_color", Color("#67D6A3") if idx == 0 else Color("#A79EC4"))
	vbox.add_child(slot_lbl)

	if u != null:
		var atk_col := CombatEnums.attack_type_color(u.attack_type)
		st.bg_color = atk_col.darkened(0.75)
		st.border_color = atk_col

		var slot_tex: Texture2D = character_artwork_manager.get_slot_texture(u.unit_id, "hero_card_selector", u.get_asset_character_id()) if character_artwork_manager != null else null
		if slot_tex != null:
			var tr_slot := TextureRect.new()
			tr_slot.texture = slot_tex
			tr_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
			tr_slot.custom_minimum_size = Vector2(64, 80) # Exact 4:5 Hero Card Selector ratio
			tr_slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr_slot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			vbox.add_child(tr_slot)
		else:
			var av := PortraitAvatar.new()
			av.size_flags_vertical = Control.SIZE_EXPAND_FILL
			av.custom_minimum_size = Vector2(56, 56)
			av.setup(u.primary_color, u.secondary_color, false)
			vbox.add_child(av)

		var name_l := Label.new()
		name_l.text = u.display_name
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.add_theme_font_size_override("font_size", 12)
		name_l.add_theme_color_override("font_color", Color("#FFFFFF"))
		vbox.add_child(name_l)

		var pos_l := Label.new()
		pos_l.text = "%s • %s" % [CombatEnums.unit_class_name(u.unit_class), CombatEnums.combat_position_name(u.combat_position)]
		pos_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pos_l.add_theme_font_size_override("font_size", 10)
		pos_l.add_theme_color_override("font_color", Color("#D8D4E6"))
		vbox.add_child(pos_l)

		var type_l := Label.new()
		type_l.text = "%s / %s • R%.1f" % [
			CombatEnums.attack_type_icon(u.attack_type),
			CombatEnums.defense_type_name(u.defense_type).left(3).to_upper(),
			u.attack_range,
		]
		type_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		type_l.add_theme_font_size_override("font_size", 9)
		type_l.add_theme_color_override("font_color", Color("#9BD4B8") if not u.is_custom_config else Color("#D2B4FF"))
		vbox.add_child(type_l)

		var ctrl_row := HBoxContainer.new()
		ctrl_row.alignment = BoxContainer.ALIGNMENT_CENTER
		ctrl_row.add_theme_constant_override("separation", 3)
		vbox.add_child(ctrl_row)

		var lbtn := Button.new()
		lbtn.text = "<"
		lbtn.custom_minimum_size = Vector2(22, 22)
		lbtn.disabled = (idx == 0)
		lbtn.pressed.connect(func():
			party_setup.swap_combat_slots(idx, idx - 1)
			party_updated.emit()
			refresh_view()
		)
		ctrl_row.add_child(lbtn)

		var cfg_btn := Button.new()
		cfg_btn.text = "⚙"
		cfg_btn.custom_minimum_size = Vector2(22, 22)
		cfg_btn.tooltip_text = "View / Duplicate / Edit in Character Editor"
		cfg_btn.pressed.connect(func(): _open_character_editor(u))
		ctrl_row.add_child(cfg_btn)

		var xbtn := Button.new()
		xbtn.text = "×"
		xbtn.custom_minimum_size = Vector2(22, 22)
		xbtn.tooltip_text = "Remove from party"
		xbtn.pressed.connect(func():
			party_setup.remove_combat_slot(idx)
			party_updated.emit()
			refresh_view()
		)
		ctrl_row.add_child(xbtn)

		var rbtn := Button.new()
		rbtn.text = ">"
		rbtn.custom_minimum_size = Vector2(22, 22)
		rbtn.disabled = (idx >= filled_count - 1)
		rbtn.pressed.connect(func():
			party_setup.swap_combat_slots(idx, idx + 1)
			party_updated.emit()
			refresh_view()
		)
		ctrl_row.add_child(rbtn)
	else:
		st.bg_color = Color(0.06, 0.06, 0.09, 0.85)
		st.border_color = Color("#2A2438")
		var empty := Label.new()
		empty.text = "+\nEmpty"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
		empty.add_theme_font_size_override("font_size", 12)
		empty.add_theme_color_override("font_color", Color("#6B647D"))
		vbox.add_child(empty)

	panel.add_theme_stylebox_override("panel", st)
	return panel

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
	var in_party := party_setup.has_player_unit(u.unit_id)
	var slot_idx := party_setup.get_combat_slot_index(u.unit_id)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(124, 146)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.disabled = not unlocked
	btn.text = ""

	var st := StyleBoxFlat.new()
	st.bg_color = atk_col.darkened(0.76) if unlocked else Color(0.10, 0.10, 0.13, 0.8)
	st.set_border_width_all(3 if in_party else 2)
	st.border_color = Color("#FFFFFF") if in_party else (atk_col if unlocked else Color("#383445"))
	st.set_corner_radius_all(8)
	btn.add_theme_stylebox_override("normal", st)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 2; vbox.offset_right = -2; vbox.offset_top = 2; vbox.offset_bottom = -2
	vbox.add_theme_constant_override("separation", 0)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vbox)

	# Colored Header Strip (Rarity + Attack Type Icon + Slot/Check Badge)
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
	rar_lbl.text = " %s%s" % [CombatEnums.rarity_name(u.rarity), " ★C" if u.is_custom_config else ""]
	rar_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rar_lbl.add_theme_font_size_override("font_size", 10)
	rar_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	rar_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(rar_lbl)

	var badge := ("#%d" % (slot_idx + 1)) if slot_idx >= 0 else ("✓" if in_party else "")
	var tag_lbl := Label.new()
	tag_lbl.text = "%s %s " % [CombatEnums.attack_type_icon(u.attack_type), badge]
	tag_lbl.add_theme_font_size_override("font_size", 11)
	tag_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(tag_lbl)

	# Face Portrait (T03-06 Hero Card Selector 4:5 -> graceful Placeholder fallback)
	var card_tex: Texture2D = character_artwork_manager.get_slot_texture(u.unit_id, "hero_card_selector", u.get_asset_character_id()) if character_artwork_manager != null else null
	if card_tex != null:
		var tr_card := TextureRect.new()
		tr_card.texture = card_tex
		tr_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr_card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(tr_card)
	else:
		var av := PortraitAvatar.new()
		av.size_flags_vertical = Control.SIZE_EXPAND_FILL
		av.setup(u.primary_color, u.secondary_color, false)
		vbox.add_child(av)

	# Footer: Name + CombatPosition / Support
	var foot := PanelContainer.new()
	foot.custom_minimum_size = Vector2(0, 26)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fst := StyleBoxFlat.new()
	fst.bg_color = Color(0.06, 0.05, 0.09, 0.88)
	fst.corner_radius_bottom_left = 6
	fst.corner_radius_bottom_right = 6
	foot.add_theme_stylebox_override("panel", fst)
	vbox.add_child(foot)

	var name_lbl := Label.new()
	var pos_str := "SUP" if u.unit_type == CombatEnums.UnitType.SUPPORT else CombatEnums.combat_position_name(u.combat_position)
	name_lbl.text = "%s  [%s]" % [u.display_name, pos_str]
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 11)
	name_lbl.add_theme_color_override("font_color", Color("#F8F8F5") if unlocked else Color("#7A7587"))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(name_lbl)

	btn.pressed.connect(_on_library_card_clicked.bind(u))
	return btn

# ==================== ENEMY SQUAD CUSTOMIZER & PRESET LIBRARY MODAL (T02-06) ====================
func _build_enemy_setup_modal() -> void:
	_enemy_setup_overlay = Control.new()
	_enemy_setup_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_enemy_setup_overlay.visible = false
	add_child(_enemy_setup_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.05, 0.82)
	_enemy_setup_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_enemy_setup_overlay.add_child(center)

	var modal := PanelContainer.new()
	modal.custom_minimum_size = Vector2(1080, 580)
	var mst := StyleBoxFlat.new()
	mst.bg_color = Color("#1A1523")
	mst.set_border_width_all(2)
	mst.border_color = Color("#C84B5A")
	mst.set_corner_radius_all(12)
	mst.set_content_margin_all(14)
	modal.add_theme_stylebox_override("panel", mst)
	center.add_child(modal)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 10)
	modal.add_child(outer_vbox)

	# --- TOP HEADER ---
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	outer_vbox.add_child(hdr)

	var title := Label.new()
	title.text = "Enemy Configuration & Preset Library (T02-06)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color("#F8F8F5"))
	hdr.add_child(title)

	var ai_lbl := Label.new()
	ai_lbl.text = "AI Profile:"
	ai_lbl.add_theme_font_size_override("font_size", 12)
	ai_lbl.add_theme_color_override("font_color", Color("#D8D4E6"))
	hdr.add_child(ai_lbl)

	_enemy_ai_profile_opt = OptionButton.new()
	_enemy_ai_profile_opt.custom_minimum_size = Vector2(138, 30)
	_enemy_ai_profile_opt.add_item("UNIVERSAL", 0)
	_enemy_ai_profile_opt.add_item("COMPETITIVE", 1)
	_enemy_ai_profile_opt.item_selected.connect(func(sel: int):
		party_setup.enemy_ai_profile = "COMPETITIVE" if sel == 1 else "UNIVERSAL"
		party_setup.pvp_mode = (sel == 1)
		refresh_view()
	)
	hdr.add_child(_enemy_ai_profile_opt)

	var reset_btn := Button.new()
	reset_btn.text = "Stage Default"
	reset_btn.custom_minimum_size = Vector2(108, 30)
	reset_btn.pressed.connect(func():
		if current_stage_index >= 0 and current_stage_index < stages.size() and registry != null:
			var st: StageData = stages[current_stage_index]
			var list: Array[UnitData] = []
			for uid in st.enemy_unit_ids:
				if registry.enemies_by_id.has(uid):
					list.append(registry.clone_as_enemy(registry.enemies_by_id[uid]))
			party_setup.enemy_ai_profile = "UNIVERSAL"
			party_setup.pvp_mode = false
			party_setup.active_enemy_preset_id = ""
			party_setup.active_enemy_preset_name = ""
			party_setup.set_enemies(list)
			_refresh_enemy_setup_modal()
			refresh_view()
	)
	hdr.add_child(reset_btn)

	var clear_btn := Button.new()
	clear_btn.text = "Clear"
	clear_btn.custom_minimum_size = Vector2(68, 30)
	clear_btn.pressed.connect(func():
		party_setup.clear_enemies()
		_refresh_enemy_setup_modal()
		refresh_view()
	)
	hdr.add_child(clear_btn)

	var done_btn := Button.new()
	done_btn.text = "Done"
	done_btn.custom_minimum_size = Vector2(76, 30)
	done_btn.pressed.connect(func():
		_enemy_setup_overlay.visible = false
		refresh_view()
	)
	hdr.add_child(done_btn)

	# --- TWO-COLUMN BODY: LEFT = PRESET LIBRARY (35%), RIGHT = ENEMY CONFIG (65%) ---
	var split_hbox := HBoxContainer.new()
	split_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_hbox.add_theme_constant_override("separation", 12)
	outer_vbox.add_child(split_hbox)

	# ==================== LEFT: ENEMY PRESET LIBRARY ====================
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 3.6
	var lp_st := StyleBoxFlat.new()
	lp_st.bg_color = Color(0.10, 0.09, 0.15, 0.96)
	lp_st.set_border_width_all(1)
	lp_st.border_color = Color("#3D3552")
	lp_st.set_corner_radius_all(8)
	lp_st.set_content_margin_all(10)
	left_panel.add_theme_stylebox_override("panel", lp_st)
	split_hbox.add_child(left_panel)

	var lp_vbox := VBoxContainer.new()
	lp_vbox.add_theme_constant_override("separation", 7)
	left_panel.add_child(lp_vbox)

	var lib_hdr := Label.new()
	lib_hdr.text = "Enemy Preset Library (user://enemy_presets)"
	lib_hdr.add_theme_font_size_override("font_size", 13)
	lib_hdr.add_theme_color_override("font_color", Color("#C9B6F2"))
	lp_vbox.add_child(lib_hdr)

	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 6)
	lp_vbox.add_child(save_row)

	_preset_name_input = LineEdit.new()
	_preset_name_input.placeholder_text = "Preset name..."
	_preset_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_name_input.custom_minimum_size = Vector2(0, 30)
	save_row.add_child(_preset_name_input)

	var save_new_btn := Button.new()
	save_new_btn.text = "Save New"
	save_new_btn.custom_minimum_size = Vector2(88, 30)
	var sn_st := StyleBoxFlat.new()
	sn_st.bg_color = Color("#25966B")
	sn_st.set_corner_radius_all(6)
	save_new_btn.add_theme_stylebox_override("normal", sn_st)
	save_new_btn.pressed.connect(_on_preset_save_as_new)
	save_row.add_child(save_new_btn)

	_preset_active_lbl = Label.new()
	_preset_active_lbl.text = "Active Preset: (Unsaved)"
	_preset_active_lbl.add_theme_font_size_override("font_size", 11)
	_preset_active_lbl.add_theme_color_override("font_color", Color("#A79EC4"))
	lp_vbox.add_child(_preset_active_lbl)

	var manage_row := HBoxContainer.new()
	manage_row.add_theme_constant_override("separation", 5)
	lp_vbox.add_child(manage_row)

	_preset_overwrite_btn = Button.new()
	_preset_overwrite_btn.text = "Overwrite"
	_preset_overwrite_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_overwrite_btn.custom_minimum_size = Vector2(0, 26)
	_preset_overwrite_btn.pressed.connect(_on_preset_overwrite)
	manage_row.add_child(_preset_overwrite_btn)

	_preset_rename_btn = Button.new()
	_preset_rename_btn.text = "Rename"
	_preset_rename_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_rename_btn.custom_minimum_size = Vector2(0, 26)
	_preset_rename_btn.pressed.connect(_on_preset_rename)
	manage_row.add_child(_preset_rename_btn)

	_preset_dup_btn = Button.new()
	_preset_dup_btn.text = "Duplicate"
	_preset_dup_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_dup_btn.custom_minimum_size = Vector2(0, 26)
	_preset_dup_btn.pressed.connect(_on_preset_duplicate_active)
	manage_row.add_child(_preset_dup_btn)

	_preset_del_btn = Button.new()
	_preset_del_btn.text = "Delete"
	_preset_del_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_del_btn.custom_minimum_size = Vector2(0, 26)
	_preset_del_btn.pressed.connect(func():
		if not party_setup.active_enemy_preset_id.is_empty():
			_ask_delete_preset(party_setup.active_enemy_preset_id, party_setup.active_enemy_preset_name)
	)
	manage_row.add_child(_preset_del_btn)

	_preset_status_lbl = Label.new()
	_preset_status_lbl.text = ""
	_preset_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preset_status_lbl.add_theme_font_size_override("font_size", 11)
	_preset_status_lbl.add_theme_color_override("font_color", Color("#67D6A3"))
	lp_vbox.add_child(_preset_status_lbl)

	var p_scroll := ScrollContainer.new()
	p_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lp_vbox.add_child(p_scroll)

	_preset_list_vbox = VBoxContainer.new()
	_preset_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_list_vbox.add_theme_constant_override("separation", 6)
	p_scroll.add_child(_preset_list_vbox)

	# ==================== RIGHT: ACTIVE ENEMY CONFIGURATION ====================
	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.size_flags_stretch_ratio = 6.4
	right_vbox.add_theme_constant_override("separation", 8)
	split_hbox.add_child(right_vbox)

	var add_bar := HBoxContainer.new()
	add_bar.add_theme_constant_override("separation", 6)
	right_vbox.add_child(add_bar)

	_enemy_template_opt = OptionButton.new()
	_enemy_template_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enemy_template_opt.custom_minimum_size = Vector2(200, 30)
	add_bar.add_child(_enemy_template_opt)

	_enemy_add_depth_opt = OptionButton.new()
	_enemy_add_depth_opt.custom_minimum_size = Vector2(82, 30)
	_enemy_add_depth_opt.add_item("FRONT", CombatEnums.CombatPosition.FRONT)
	_enemy_add_depth_opt.add_item("MID", CombatEnums.CombatPosition.MIDDLE)
	_enemy_add_depth_opt.add_item("BACK", CombatEnums.CombatPosition.BACK)
	add_bar.add_child(_enemy_add_depth_opt)

	_enemy_add_lane_opt = OptionButton.new()
	_enemy_add_lane_opt.custom_minimum_size = Vector2(78, 30)
	_enemy_add_lane_opt.add_item("AUTO", PartySetupManager.SpawnLane.AUTO)
	_enemy_add_lane_opt.add_item("TOP", PartySetupManager.SpawnLane.TOP)
	_enemy_add_lane_opt.add_item("MID", PartySetupManager.SpawnLane.MID)
	_enemy_add_lane_opt.add_item("BOT", PartySetupManager.SpawnLane.BOT)
	add_bar.add_child(_enemy_add_lane_opt)

	var add_btn := Button.new()
	add_btn.text = "+ Add"
	add_btn.custom_minimum_size = Vector2(76, 30)
	var ab_st := StyleBoxFlat.new()
	ab_st.bg_color = Color("#25966B")
	ab_st.set_corner_radius_all(6)
	add_btn.add_theme_stylebox_override("normal", ab_st)
	add_btn.pressed.connect(_on_add_enemy_pressed)
	add_bar.add_child(add_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vbox.add_child(scroll)

	_enemy_list_vbox = VBoxContainer.new()
	_enemy_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enemy_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_enemy_list_vbox)

	var note_lbl := Label.new()
	note_lbl.text = "Presets reference Character IDs (auto-inheriting latest Stats/Range/EX Skill) and store only intentional Overrides."
	note_lbl.add_theme_font_size_override("font_size", 11)
	note_lbl.add_theme_color_override("font_color", Color("#A79EC4"))
	right_vbox.add_child(note_lbl)

	# --- DELETE CONFIRMATION DIALOG ---
	_delete_confirm_overlay = Control.new()
	_delete_confirm_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_delete_confirm_overlay.visible = false
	_enemy_setup_overlay.add_child(_delete_confirm_overlay)

	var d_dim := ColorRect.new()
	d_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d_dim.color = Color(0.0, 0.0, 0.0, 0.65)
	_delete_confirm_overlay.add_child(d_dim)

	var d_center := CenterContainer.new()
	d_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_delete_confirm_overlay.add_child(d_center)

	var d_card := PanelContainer.new()
	d_card.custom_minimum_size = Vector2(380, 150)
	var dc_st := StyleBoxFlat.new()
	dc_st.bg_color = Color("#241B2E")
	dc_st.set_border_width_all(2)
	dc_st.border_color = Color("#E05A5A")
	dc_st.set_corner_radius_all(10)
	dc_st.set_content_margin_all(16)
	d_card.add_theme_stylebox_override("panel", dc_st)
	d_center.add_child(d_card)

	var d_vbox := VBoxContainer.new()
	d_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	d_vbox.add_theme_constant_override("separation", 14)
	d_card.add_child(d_vbox)

	_delete_confirm_lbl = Label.new()
	_delete_confirm_lbl.text = "Delete this preset?"
	_delete_confirm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_delete_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_vbox.add_child(_delete_confirm_lbl)

	var d_btns := HBoxContainer.new()
	d_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	d_btns.add_theme_constant_override("separation", 12)
	d_vbox.add_child(d_btns)

	var cancel_del := Button.new()
	cancel_del.text = "Cancel"
	cancel_del.custom_minimum_size = Vector2(100, 34)
	cancel_del.pressed.connect(func():
		_pending_delete_preset_id = ""
		_delete_confirm_overlay.visible = false
	)
	d_btns.add_child(cancel_del)

	var confirm_del := Button.new()
	confirm_del.text = "Delete Preset"
	confirm_del.custom_minimum_size = Vector2(124, 34)
	var cd_st := StyleBoxFlat.new()
	cd_st.bg_color = Color("#C84B5A")
	cd_st.set_corner_radius_all(6)
	confirm_del.add_theme_stylebox_override("normal", cd_st)
	confirm_del.pressed.connect(_on_confirm_delete_preset)
	d_btns.add_child(confirm_del)

func _open_enemy_setup_modal() -> void:
	_populate_enemy_template_options()
	_preset_status_lbl.text = ""
	_refresh_enemy_setup_modal()
	_refresh_preset_library()
	_enemy_setup_overlay.visible = true

func _set_preset_status(msg: String, is_warning: bool = false) -> void:
	if _preset_status_lbl == null:
		return
	_preset_status_lbl.text = msg
	_preset_status_lbl.add_theme_color_override("font_color", Color("#FFB84D") if is_warning else Color("#67D6A3"))

func _on_preset_save_as_new() -> void:
	if enemy_preset_manager == null:
		return
	var res := enemy_preset_manager.save_as_new(_preset_name_input.text, party_setup)
	if res.get("ok", false):
		_preset_name_input.text = party_setup.active_enemy_preset_name
		_set_preset_status("Saved new preset '%s'." % party_setup.active_enemy_preset_name, false)
	else:
		_set_preset_status(str(res.get("error", "Save failed")), true)
	_refresh_preset_library()
	refresh_view()

func _on_preset_overwrite() -> void:
	if enemy_preset_manager == null or party_setup.active_enemy_preset_id.is_empty():
		return
	var res := enemy_preset_manager.overwrite_preset(party_setup.active_enemy_preset_id, party_setup, _preset_name_input.text)
	if res.get("ok", false):
		_set_preset_status("Overwrote preset '%s'." % party_setup.active_enemy_preset_name, false)
	else:
		_set_preset_status(str(res.get("error", "Overwrite failed")), true)
	_refresh_preset_library()
	refresh_view()

func _on_preset_rename() -> void:
	if enemy_preset_manager == null or party_setup.active_enemy_preset_id.is_empty():
		return
	var new_name := _preset_name_input.text.strip_edges()
	if new_name.is_empty():
		_set_preset_status("Enter a new name above first.", true)
		return
	var res := enemy_preset_manager.rename_preset(party_setup.active_enemy_preset_id, new_name)
	if res.get("ok", false):
		party_setup.active_enemy_preset_name = new_name
		_set_preset_status("Renamed preset to '%s'." % new_name, false)
	else:
		_set_preset_status(str(res.get("error", "Rename failed")), true)
	_refresh_preset_library()
	refresh_view()

func _on_preset_duplicate_active() -> void:
	if enemy_preset_manager == null or party_setup.active_enemy_preset_id.is_empty():
		return
	_on_preset_duplicate(party_setup.active_enemy_preset_id)

func _on_preset_duplicate(preset_id: String) -> void:
	if enemy_preset_manager == null:
		return
	var res := enemy_preset_manager.duplicate_preset(preset_id)
	if res.get("ok", false):
		var d: Dictionary = res["preset"]
		_set_preset_status("Duplicated as '%s'." % str(d.get("preset_name", "")), false)
	else:
		_set_preset_status(str(res.get("error", "Duplicate failed")), true)
	_refresh_preset_library()

func _on_preset_load(preset_id: String) -> void:
	if enemy_preset_manager == null or registry == null:
		return
	var res := enemy_preset_manager.load_preset(preset_id, party_setup, registry)
	var warns: Array = res.get("warnings", [])
	if res.get("ok", false):
		_preset_name_input.text = party_setup.active_enemy_preset_name
		if warns.is_empty():
			_set_preset_status("Loaded '%s'." % party_setup.active_enemy_preset_name, false)
		else:
			_set_preset_status("Loaded with warning: %s" % " | ".join(warns), true)
	else:
		_set_preset_status("Load error: %s" % " | ".join(warns), true)
	_refresh_enemy_setup_modal()
	_refresh_preset_library()
	refresh_view()

func _ask_delete_preset(preset_id: String, preset_name: String) -> void:
	_pending_delete_preset_id = preset_id
	_delete_confirm_lbl.text = "Delete Enemy Preset '%s'?\nThis cannot be undone." % preset_name
	_delete_confirm_overlay.visible = true

func _on_confirm_delete_preset() -> void:
	if enemy_preset_manager != null and not _pending_delete_preset_id.is_empty():
		var deleted := enemy_preset_manager.delete_preset(_pending_delete_preset_id)
		if deleted and party_setup.active_enemy_preset_id == _pending_delete_preset_id:
			party_setup.active_enemy_preset_id = ""
			party_setup.active_enemy_preset_name = ""
		_set_preset_status("Preset deleted." if deleted else "Could not delete preset.", not deleted)
	_pending_delete_preset_id = ""
	_delete_confirm_overlay.visible = false
	_refresh_preset_library()
	refresh_view()

func _refresh_preset_library() -> void:
	if _preset_list_vbox == null or enemy_preset_manager == null:
		return
	for c in _preset_list_vbox.get_children():
		c.queue_free()

	var has_active := not party_setup.active_enemy_preset_id.is_empty()
	_preset_active_lbl.text = ("Active: %s" % party_setup.active_enemy_preset_name) if has_active else "Active: (Unsaved / Custom)"
	_preset_overwrite_btn.disabled = not has_active
	_preset_rename_btn.disabled = not has_active
	_preset_dup_btn.disabled = not has_active
	_preset_del_btn.disabled = not has_active

	var presets := enemy_preset_manager.list_presets()
	if not enemy_preset_manager.last_warnings.is_empty() and _preset_status_lbl.text.is_empty():
		_set_preset_status("Warning: %s" % " | ".join(enemy_preset_manager.last_warnings), true)

	if presets.is_empty():
		var empty := Label.new()
		empty.text = "No saved presets yet.\nArrange enemies on the right and click 'Save New'."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_size_override("font_size", 11)
		empty.add_theme_color_override("font_color", Color("#8E85A8"))
		_preset_list_vbox.add_child(empty)
		return

	for p in presets:
		var pid: String = str(p.get("preset_id", ""))
		var pname: String = str(p.get("preset_name", "Unnamed"))
		var ai_prof: String = str(p.get("ai_profile", "UNIVERSAL"))
		var members: Array = p.get("members", [])
		var sups: Array = p.get("supports", [])
		var is_active: bool = (pid == party_setup.active_enemy_preset_id)

		var card := PanelContainer.new()
		var cst := StyleBoxFlat.new()
		cst.bg_color = Color(0.18, 0.14, 0.26, 0.96) if is_active else Color(0.13, 0.11, 0.19, 0.95)
		cst.set_border_width_all(2 if is_active else 1)
		cst.border_color = Color("#7953B5") if is_active else Color("#38314D")
		cst.set_corner_radius_all(7)
		cst.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", cst)
		_preset_list_vbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var top_r := HBoxContainer.new()
		cv.add_child(top_r)

		var nl := Label.new()
		nl.text = pname
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.add_theme_font_size_override("font_size", 13)
		nl.add_theme_color_override("font_color", Color("#FFFFFF"))
		top_r.add_child(nl)

		var badge := Label.new()
		badge.text = ai_prof
		badge.add_theme_font_size_override("font_size", 10)
		badge.add_theme_color_override("font_color", Color("#FF8FA3") if ai_prof == "COMPETITIVE" else Color("#9BD4B8"))
		top_r.add_child(badge)

		# Member list preview
		var names: Array[String] = []
		for rm in members:
			if rm is Dictionary:
				var cid: String = str((rm as Dictionary).get("character_id", "?"))
				var tmpl: UnitData = registry.find_template_by_id(cid) if registry != null else null
				names.append(tmpl.display_name if tmpl != null else ("?:" + cid))
		for rs in sups:
			if rs is Dictionary:
				var sid: String = str((rs as Dictionary).get("character_id", "?"))
				var stmpl: UnitData = registry.find_template_by_id(sid) if registry != null else null
				names.append((stmpl.display_name if stmpl != null else sid) + "[S]")

		var meta := Label.new()
		meta.text = "%dC+%dS: %s" % [members.size(), sups.size(), ", ".join(names)]
		meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meta.add_theme_font_size_override("font_size", 10)
		meta.add_theme_color_override("font_color", Color("#C9C3DA"))
		cv.add_child(meta)

		var act_r := HBoxContainer.new()
		act_r.add_theme_constant_override("separation", 6)
		cv.add_child(act_r)

		var load_b := Button.new()
		load_b.text = "Load"
		load_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		load_b.custom_minimum_size = Vector2(0, 24)
		load_b.pressed.connect(_on_preset_load.bind(pid))
		act_r.add_child(load_b)

		var dup_b := Button.new()
		dup_b.text = "Dup"
		dup_b.custom_minimum_size = Vector2(46, 24)
		dup_b.pressed.connect(_on_preset_duplicate.bind(pid))
		act_r.add_child(dup_b)

		var del_b := Button.new()
		del_b.text = "Del"
		del_b.custom_minimum_size = Vector2(44, 24)
		del_b.pressed.connect(_ask_delete_preset.bind(pid, pname))
		act_r.add_child(del_b)

func _populate_enemy_template_options() -> void:
	_enemy_template_opt.clear()
	_enemy_catalog.clear()
	if registry == null:
		return
	_enemy_catalog = registry.get_enemy_template_catalog()
	for idx in range(_enemy_catalog.size()):
		var t: UnitData = _enemy_catalog[idx]
		var tag := "[Custom] " if t.is_custom_config else ("[Playable] " if t.faction == CombatEnums.Faction.PLAYER else "[Enemy] ")
		_enemy_template_opt.add_item("%s%s (%s / %s)" % [
			tag, t.display_name, CombatEnums.unit_class_name(t.unit_class), CombatEnums.attack_type_name(t.attack_type)
		], idx)

func _on_add_enemy_pressed() -> void:
	if registry == null or _enemy_catalog.is_empty():
		return
	var sel_idx: int = _enemy_template_opt.selected
	if sel_idx < 0 or sel_idx >= _enemy_catalog.size():
		return
	var clone: UnitData = registry.clone_as_enemy(_enemy_catalog[sel_idx])
	var depth_id: int = _enemy_add_depth_opt.get_selected_id()
	var lane_id: int = _enemy_add_lane_opt.get_selected_id()
	clone.combat_position = depth_id as CombatEnums.CombatPosition
	party_setup.add_enemy_entry(clone, lane_id as PartySetupManager.SpawnLane)
	_refresh_enemy_setup_modal()
	refresh_view()

func _refresh_enemy_setup_modal() -> void:
	if _enemy_ai_profile_opt != null:
		_enemy_ai_profile_opt.select(1 if party_setup.enemy_ai_profile == "COMPETITIVE" else 0)

	for c in _enemy_list_vbox.get_children():
		c.queue_free()

	if party_setup.enemy_entries.is_empty() and party_setup.enemy_support_entries.is_empty():
		var empty := Label.new()
		empty.text = "No enemy units yet. Pick a template above or Load a Preset from the left."
		empty.add_theme_color_override("font_color", Color("#C9C3DA"))
		_enemy_list_vbox.add_child(empty)
		return

	var selectable_classes: Array[CombatEnums.UnitClass] = [
		CombatEnums.UnitClass.FIGHTER,
		CombatEnums.UnitClass.ARCHER,
		CombatEnums.UnitClass.MAGE,
		CombatEnums.UnitClass.GUARDIAN,
		CombatEnums.UnitClass.ASSASSIN,
	]
	var selectable_atk: Array[CombatEnums.AttackType] = [
		CombatEnums.AttackType.NONE,
		CombatEnums.AttackType.SLASH,
		CombatEnums.AttackType.PIERCE,
		CombatEnums.AttackType.STRIKE,
		CombatEnums.AttackType.MAGIC,
	]
	var selectable_def: Array[CombatEnums.DefenseType] = [
		CombatEnums.DefenseType.LIGHT,
		CombatEnums.DefenseType.MEDIUM,
		CombatEnums.DefenseType.HEAVY,
		CombatEnums.DefenseType.ARCANE,
	]

	for i in range(party_setup.enemy_entries.size()):
		var entry: PartySetupManager.EnemySpawnEntry = party_setup.enemy_entries[i]
		var u: UnitData = entry.unit_data
		var base_tmpl: UnitData = registry.find_template_by_id(entry.character_id) if registry != null else null

		var row_panel := PanelContainer.new()
		var rst := StyleBoxFlat.new()
		rst.bg_color = Color(0.13, 0.11, 0.18, 0.95)
		rst.set_border_width_all(1)
		rst.border_color = CombatEnums.defense_type_color(u.defense_type)
		rst.set_corner_radius_all(6)
		rst.set_content_margin_all(6)
		row_panel.add_theme_stylebox_override("panel", rst)
		_enemy_list_vbox.add_child(row_panel)

		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", 4)
		row_panel.add_child(rv)

		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		rv.add_child(h)

		var up_b := Button.new()
		up_b.text = "▲"
		up_b.custom_minimum_size = Vector2(24, 26)
		up_b.disabled = (i == 0)
		up_b.pressed.connect(func():
			party_setup.swap_enemy_entries(i, i - 1)
			_refresh_enemy_setup_modal()
			refresh_view()
		)
		h.add_child(up_b)

		var dn_b := Button.new()
		dn_b.text = "▼"
		dn_b.custom_minimum_size = Vector2(24, 26)
		dn_b.disabled = (i >= party_setup.enemy_entries.size() - 1)
		dn_b.pressed.connect(func():
			party_setup.swap_enemy_entries(i, i + 1)
			_refresh_enemy_setup_modal()
			refresh_view()
		)
		h.add_child(dn_b)

		var av := PortraitAvatar.new()
		av.custom_minimum_size = Vector2(30, 30)
		av.setup(u.primary_color, u.secondary_color, true)
		h.add_child(av)

		var name_l := Label.new()
		name_l.text = "%s" % u.display_name
		name_l.custom_minimum_size = Vector2(114, 0)
		name_l.add_theme_font_size_override("font_size", 12)
		name_l.add_theme_color_override("font_color", Color("#FFFFFF"))
		h.add_child(name_l)

		# Spawn Depth (FRONT / MID / BACK)
		var depth_opt := OptionButton.new()
		depth_opt.custom_minimum_size = Vector2(72, 26)
		depth_opt.add_item("FRONT", CombatEnums.CombatPosition.FRONT)
		depth_opt.add_item("MID", CombatEnums.CombatPosition.MIDDLE)
		depth_opt.add_item("BACK", CombatEnums.CombatPosition.BACK)
		depth_opt.select(depth_opt.get_item_index(int(u.combat_position)))
		depth_opt.item_selected.connect(func(sel: int):
			u.combat_position = depth_opt.get_item_id(sel) as CombatEnums.CombatPosition
			refresh_view()
		)
		h.add_child(depth_opt)

		# Spawn Lane (AUTO / TOP / MID / BOT)
		var lane_opt := OptionButton.new()
		lane_opt.custom_minimum_size = Vector2(68, 26)
		lane_opt.add_item("AUTO", PartySetupManager.SpawnLane.AUTO)
		lane_opt.add_item("TOP", PartySetupManager.SpawnLane.TOP)
		lane_opt.add_item("MID", PartySetupManager.SpawnLane.MID)
		lane_opt.add_item("BOT", PartySetupManager.SpawnLane.BOT)
		lane_opt.select(lane_opt.get_item_index(int(entry.spawn_lane)))
		lane_opt.item_selected.connect(func(sel: int):
			entry.spawn_lane = lane_opt.get_item_id(sel) as PartySetupManager.SpawnLane
			refresh_view()
		)
		h.add_child(lane_opt)

		# Class Override selector
		var cls_opt := OptionButton.new()
		cls_opt.custom_minimum_size = Vector2(92, 26)
		for c_val in selectable_classes:
			cls_opt.add_item(CombatEnums.unit_class_name(c_val), int(c_val))
		var cls_idx := cls_opt.get_item_index(int(u.unit_class))
		cls_opt.select(cls_idx if cls_idx >= 0 else 0)
		cls_opt.item_selected.connect(func(sel: int):
			var chosen_id: int = cls_opt.get_item_id(sel)
			entry.class_override = -1 if (base_tmpl != null and int(base_tmpl.unit_class) == chosen_id) else chosen_id
			if base_tmpl != null and registry != null:
				PartySetupManager.apply_entry_overrides(entry, base_tmpl, registry)
				party_setup._sync_enemy_units()
			else:
				PartySetupManager.apply_class_to_enemy(u, chosen_id as CombatEnums.UnitClass)
			refresh_view()
		)
		h.add_child(cls_opt)

		# Attack Type Override selector (includes Neutral!)
		var atk_opt := OptionButton.new()
		atk_opt.custom_minimum_size = Vector2(82, 26)
		for a_val in selectable_atk:
			atk_opt.add_item(CombatEnums.attack_type_name(a_val), int(a_val))
		var atk_idx := atk_opt.get_item_index(int(u.attack_type))
		atk_opt.select(atk_idx if atk_idx >= 0 else 0)
		atk_opt.item_selected.connect(func(sel: int):
			var chosen_id: int = atk_opt.get_item_id(sel)
			entry.attack_type_override = -1 if (base_tmpl != null and int(base_tmpl.attack_type) == chosen_id) else chosen_id
			u.attack_type = chosen_id as CombatEnums.AttackType
			refresh_view()
		)
		h.add_child(atk_opt)

		# Defense Type Override selector
		var def_opt := OptionButton.new()
		def_opt.custom_minimum_size = Vector2(82, 26)
		for d_val in selectable_def:
			def_opt.add_item(CombatEnums.defense_type_name(d_val), int(d_val))
		var def_idx := def_opt.get_item_index(int(u.defense_type))
		def_opt.select(def_idx if def_idx >= 0 else 0)
		def_opt.item_selected.connect(func(sel: int):
			var chosen_id: int = def_opt.get_item_id(sel)
			entry.defense_type_override = -1 if (base_tmpl != null and int(base_tmpl.defense_type) == chosen_id) else chosen_id
			u.defense_type = chosen_id as CombatEnums.DefenseType
			_refresh_enemy_setup_modal()
			refresh_view()
		)
		h.add_child(def_opt)

		var rm_btn := Button.new()
		rm_btn.text = "×"
		rm_btn.custom_minimum_size = Vector2(26, 26)
		rm_btn.pressed.connect(func():
			party_setup.remove_enemy_entry(i)
			_refresh_enemy_setup_modal()
			refresh_view()
		)
		h.add_child(rm_btn)

		# Row 2: EX Skill toggle + Optional HP / ATK Stat Overrides (blank = inherit latest Character Data)
		var sub_h := HBoxContainer.new()
		sub_h.add_theme_constant_override("separation", 8)
		rv.add_child(sub_h)

		var ex_btn := Button.new()
		var has_base_ex := (base_tmpl != null and base_tmpl.ex_skill != null)
		ex_btn.text = ("EX: ON" if entry.ex_skill_enabled else "EX: OFF") if has_base_ex else "EX: None"
		ex_btn.disabled = not has_base_ex
		ex_btn.custom_minimum_size = Vector2(76, 22)
		ex_btn.add_theme_font_size_override("font_size", 10)
		ex_btn.pressed.connect(func():
			entry.ex_skill_enabled = not entry.ex_skill_enabled
			if base_tmpl != null and registry != null:
				PartySetupManager.apply_entry_overrides(entry, base_tmpl, registry)
				party_setup._sync_enemy_units()
			_refresh_enemy_setup_modal()
		)
		sub_h.add_child(ex_btn)

		var hp_lbl := Label.new()
		hp_lbl.text = "HP Override:"
		hp_lbl.add_theme_font_size_override("font_size", 10)
		hp_lbl.add_theme_color_override("font_color", Color("#B9B0CF"))
		sub_h.add_child(hp_lbl)

		var hp_in := LineEdit.new()
		hp_in.placeholder_text = "Auto (%.0f)" % (base_tmpl.max_hp if base_tmpl != null else u.max_hp)
		hp_in.text = ("%.0f" % float(entry.stat_overrides["max_hp"])) if entry.stat_overrides.has("max_hp") else ""
		hp_in.custom_minimum_size = Vector2(88, 22)
		hp_in.add_theme_font_size_override("font_size", 10)
		hp_in.text_submitted.connect(func(txt: String):
			_apply_stat_override_field(entry, "max_hp", txt, base_tmpl)
		)
		hp_in.focus_exited.connect(func():
			_apply_stat_override_field(entry, "max_hp", hp_in.text, base_tmpl)
		)
		sub_h.add_child(hp_in)

		var atk_lbl := Label.new()
		atk_lbl.text = "ATK Override:"
		atk_lbl.add_theme_font_size_override("font_size", 10)
		atk_lbl.add_theme_color_override("font_color", Color("#B9B0CF"))
		sub_h.add_child(atk_lbl)

		var atk_in := LineEdit.new()
		atk_in.placeholder_text = "Auto (%.0f)" % (base_tmpl.atk if base_tmpl != null else u.atk)
		atk_in.text = ("%.0f" % float(entry.stat_overrides["atk"])) if entry.stat_overrides.has("atk") else ""
		atk_in.custom_minimum_size = Vector2(88, 22)
		atk_in.add_theme_font_size_override("font_size", 10)
		atk_in.text_submitted.connect(func(txt: String):
			_apply_stat_override_field(entry, "atk", txt, base_tmpl)
		)
		atk_in.focus_exited.connect(func():
			_apply_stat_override_field(entry, "atk", atk_in.text, base_tmpl)
		)
		sub_h.add_child(atk_in)

	# Off-field Enemy Support units
	for si in range(party_setup.enemy_support_entries.size()):
		var sentry: PartySetupManager.EnemySupportEntry = party_setup.enemy_support_entries[si]
		var su: UnitData = sentry.unit_data
		var sp_panel := PanelContainer.new()
		var sp_st := StyleBoxFlat.new()
		sp_st.bg_color = Color(0.11, 0.14, 0.21, 0.95)
		sp_st.set_border_width_all(1)
		sp_st.border_color = su.primary_color
		sp_st.set_corner_radius_all(6)
		sp_st.set_content_margin_all(6)
		sp_panel.add_theme_stylebox_override("panel", sp_st)
		_enemy_list_vbox.add_child(sp_panel)

		var sh := HBoxContainer.new()
		sh.add_theme_constant_override("separation", 8)
		sp_panel.add_child(sh)

		var slbl := Label.new()
		slbl.text = "[Enemy Off-Field Support] %s — %s" % [su.display_name, su.ex_skill.display_name if su.ex_skill else "EX Disabled"]
		slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slbl.add_theme_font_size_override("font_size", 12)
		slbl.add_theme_color_override("font_color", Color("#AEE0FA"))
		sh.add_child(slbl)

		var srm := Button.new()
		srm.text = "×"
		srm.custom_minimum_size = Vector2(28, 24)
		srm.pressed.connect(func():
			party_setup.remove_enemy_support(si)
			_refresh_enemy_setup_modal()
			refresh_view()
		)
		sh.add_child(srm)

func _apply_stat_override_field(entry: PartySetupManager.EnemySpawnEntry, key: String, raw_txt: String, base_tmpl: UnitData) -> void:
	var clean := raw_txt.strip_edges()
	if clean.is_empty():
		entry.stat_overrides.erase(key)
	elif clean.is_valid_float() and float(clean) > 0.0:
		entry.stat_overrides[key] = float(clean)
	if base_tmpl != null and registry != null:
		PartySetupManager.apply_entry_overrides(entry, base_tmpl, registry)
		party_setup._sync_enemy_units()
