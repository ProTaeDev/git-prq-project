class_name BattleUI
extends Control
## Battle Screen HUD:
## - Top Bar: Stage, Battle Timer, Pause, Speed x1/x2, Return to Formation
## - World-projected Unit Overhead Bars (Name, Color, HP, Shield, Type, Status)
## - Floating Damage / Heal / Shield Numbers
## - Skill Cut-in Banner & Targeting Status Pill
## - Bottom Bar: Shared Cost Gauge, Skill Card Hand (max 3), Next Card Preview
## - Victory / Defeat Overlay with Retry & Formation buttons

signal retry_requested()
signal return_to_party_requested()
signal respawn_enemies_requested()
signal bgm_seek_end_requested()

var battle_manager: BattleManager
var battlefield: Battlefield2D
var artwork_manager: CharacterArtworkManager = null

var _stage_label: Label
var _timer_label: Label
var _scene_toggle_btn: Button
var _pause_btn: Button
var _speed_btn: Button
var _speed_is_2x: bool = false

var _unit_hud_layer: Control
var _floating_layer: Control
var _unit_bars: Dictionary = {} # CombatUnit -> Control
var _floating_numbers: Array[Dictionary] = []

var _cutin_panel: PanelContainer
var _cutin_label: Label
var _cutin_timer: float = 0.0

var _support_cast_panel: PanelContainer
var _support_cast_label: Label
var _support_cast_bar: ProgressBar

# M03D Shared Short EX Skill Scene Cut-in Template (reused by all 5 Wildflowers + full anime Cut-in art!)
var _skill_scene_overlay: Control
var _skill_scene_strip: PanelContainer
var _skill_scene_portrait: PanelContainer
var _skill_scene_art: TextureRect
var _skill_scene_kanji: Label
var _skill_scene_sub_lbl: Label
var _skill_scene_name_lbl: Label
var _skill_scene_role_lbl: Label

var _tactical_dim_rect: ColorRect
var _skill_info_panel: PanelContainer
var _skill_info_icon: PanelContainer
var _skill_info_icon_lbl: Label
var _skill_info_title: Label
var _skill_info_meta: Label
var _skill_info_desc: Label
var _aim_label: Label

var _cost_title_lbl: Label
var _cost_blocks: Array[ProgressBar] = []
var _cost_label: Label
var _enemy_cost_panel: PanelContainer
var _enemy_cost_title_lbl: Label
var _enemy_cost_blocks: Array[ProgressBar] = []
var _enemy_cost_label: Label
var _enemy_ai_status_lbl: Label
var _cards_hbox: HBoxContainer
var _next_card_panel: PanelContainer
var _next_card_label: Label
var _card_buttons: Array[Button] = []

var _result_overlay: Control
var _result_title: Label
var _result_reason: Label

# T02-12 PvE Stage/Wave Runtime Display & Debug Test Controls
var _pve_debug_overlay: PveDebugOverlay = null
var _wave_hud_panel: PanelContainer
var _wave_status_lbl: Label
var _wave_banner_panel: PanelContainer
var _wave_banner_lbl: Label
var _wave_banner_timer: float = 0.0
var _dbg_spawn_btn: Button
var _dbg_col_btn: Button
var _dbg_stats_btn: Button
var _show_enemy_stats_debug: bool = false

# T03-01 Boss Skill Warning Cast Bar
var _boss_cast_panel: PanelContainer
var _boss_cast_lbl: Label
var _boss_cast_bar: ProgressBar

# Large Top-Center Boss Multi-Bar HP HUD (x5 layered bars / x∞ Damage Milestone Gauge)
var _boss_hp_panel: PanelContainer
var _boss_hp_name_lbl: Label
var _boss_hp_count_lbl: Label
var _boss_hp_val_lbl: Label
var _boss_hp_bar_bg: Control
var _boss_hp_bar_next: ColorRect
var _boss_hp_bar_cur: ColorRect
var _boss_hp_bar_shield: ColorRect
var _boss_hp_ticks: Control
var _boss_hp_center_lbl: Label

func setup(p_battle_manager: BattleManager, p_battlefield: Battlefield2D) -> void:
	battle_manager = p_battle_manager
	battlefield = p_battlefield
	_build_ui()

	battle_manager.battle_timer.time_updated.connect(_on_time_updated)
	battle_manager.cost_manager.cost_changed.connect(_on_cost_changed)
	battle_manager.enemy_cost_manager.cost_changed.connect(_on_enemy_cost_changed)
	battle_manager.card_manager.hand_updated.connect(_on_hand_updated)
	battle_manager.units_spawned.connect(_on_units_spawned)
	battle_manager.skill_selection_changed.connect(_on_skill_selection_changed)

	CombatEvents.damage_applied.connect(_on_damage_applied)
	CombatEvents.heal_applied.connect(_on_heal_applied)
	CombatEvents.shield_applied.connect(_on_shield_applied)
	CombatEvents.skill_cast.connect(_on_skill_cast)
	CombatEvents.skill_scene_started.connect(_on_skill_scene_started)
	CombatEvents.skill_scene_updated.connect(_on_skill_scene_updated)
	CombatEvents.skill_scene_ended.connect(_on_skill_scene_ended)
	CombatEvents.battle_ended.connect(_on_battle_ended)
	CombatEvents.pve_stage_started.connect(_on_pve_stage_started)
	CombatEvents.wave_started.connect(_on_wave_started)
	CombatEvents.wave_transition_started.connect(_on_wave_transition_started)
	CombatEvents.boss_skill_telegraph_started.connect(_on_boss_telegraph_started)
	CombatEvents.boss_skill_telegraph_updated.connect(_on_boss_telegraph_updated)
	CombatEvents.boss_skill_executed.connect(_on_boss_skill_done)
	CombatEvents.boss_skill_cancelled.connect(_on_boss_skill_cancelled)

func set_pve_debug_overlay(ov: PveDebugOverlay) -> void:
	_pve_debug_overlay = ov

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Overhead unit bars layer
	_unit_hud_layer = Control.new()
	_unit_hud_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_unit_hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_unit_hud_layer)

	# Floating combat numbers layer
	_floating_layer = Control.new()
	_floating_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_floating_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_floating_layer)

	# --- TACTICAL AIMING DIM OVERLAY (darkens screen during EX Skill slow-mo) ---
	_tactical_dim_rect = ColorRect.new()
	_tactical_dim_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tactical_dim_rect.color = Color(0.02, 0.02, 0.05, 0.48)
	_tactical_dim_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tactical_dim_rect.visible = false
	add_child(_tactical_dim_rect)

	# --- TOP BAR ---
	var top_panel := PanelContainer.new()
	top_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_top = 0
	top_panel.offset_bottom = 54
	var top_style := StyleBoxFlat.new()
	top_style.bg_color = Color(0.14, 0.12, 0.19, 0.86)
	top_style.set_content_margin_all(8)
	top_panel.add_theme_stylebox_override("panel", top_style)
	add_child(top_panel)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 14)
	top_panel.add_child(top_hbox)

	_stage_label = Label.new()
	_stage_label.text = "Stage"
	_stage_label.add_theme_font_size_override("font_size", 16)
	_stage_label.add_theme_color_override("font_color", Color("#F8F8F5"))
	top_hbox.add_child(_stage_label)

	var sp1 := Control.new()
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(sp1)

	_timer_label = Label.new()
	_timer_label.text = "02:00"
	_timer_label.add_theme_font_size_override("font_size", 24)
	_timer_label.add_theme_color_override("font_color", Color("#F8F8F5"))
	top_hbox.add_child(_timer_label)

	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(sp2)

	var respawn_btn := Button.new()
	respawn_btn.text = "Respawn [R]"
	respawn_btn.custom_minimum_size = Vector2(104, 34)
	respawn_btn.pressed.connect(func():
		_result_overlay.visible = false
		respawn_enemies_requested.emit()
	)
	top_hbox.add_child(respawn_btn)

	var reset_battle_btn := Button.new()
	reset_battle_btn.text = "Reset Battle"
	reset_battle_btn.tooltip_text = "Restart battle from t=0 with fresh Combat State and current Enemy Configuration"
	reset_battle_btn.custom_minimum_size = Vector2(104, 34)
	reset_battle_btn.pressed.connect(func():
		_result_overlay.visible = false
		retry_requested.emit()
	)
	top_hbox.add_child(reset_battle_btn)

	var bgm_test_btn := Button.new()
	bgm_test_btn.text = "BGM -5s"
	bgm_test_btn.tooltip_text = "Jump current BGM to 5 seconds before end to test looping"
	bgm_test_btn.custom_minimum_size = Vector2(84, 34)
	bgm_test_btn.pressed.connect(func(): bgm_seek_end_requested.emit())
	top_hbox.add_child(bgm_test_btn)

	_scene_toggle_btn = Button.new()
	_scene_toggle_btn.text = "EX Scene: ON"
	_scene_toggle_btn.custom_minimum_size = Vector2(118, 34)
	_scene_toggle_btn.pressed.connect(_on_toggle_skill_scene)
	top_hbox.add_child(_scene_toggle_btn)

	_speed_btn = Button.new()
	_speed_btn.text = "Speed x1"
	_speed_btn.custom_minimum_size = Vector2(96, 34)
	_speed_btn.pressed.connect(_on_speed_pressed)
	top_hbox.add_child(_speed_btn)

	_pause_btn = Button.new()
	_pause_btn.text = "Pause"
	_pause_btn.custom_minimum_size = Vector2(86, 34)
	_pause_btn.pressed.connect(_on_pause_pressed)
	top_hbox.add_child(_pause_btn)

	var back_btn := Button.new()
	back_btn.text = "Party Setup"
	back_btn.custom_minimum_size = Vector2(110, 34)
	back_btn.pressed.connect(func(): return_to_party_requested.emit())
	top_hbox.add_child(back_btn)

	# --- SKILL CUT-IN BANNER ---
	_cutin_panel = PanelContainer.new()
	_cutin_panel.anchor_left = 0.25
	_cutin_panel.anchor_right = 0.75
	_cutin_panel.offset_top = 66
	_cutin_panel.offset_bottom = 112
	_cutin_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_panel.visible = false
	var cut_style := StyleBoxFlat.new()
	cut_style.bg_color = Color(0.47, 0.32, 0.71, 0.92)
	cut_style.set_corner_radius_all(8)
	cut_style.set_content_margin_all(8)
	_cutin_panel.add_theme_stylebox_override("panel", cut_style)
	add_child(_cutin_panel)

	_cutin_label = Label.new()
	_cutin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cutin_label.add_theme_font_size_override("font_size", 18)
	_cutin_label.add_theme_color_override("font_color", Color("#F8F8F5"))
	_cutin_panel.add_child(_cutin_label)

	# --- SUPPORT UNIT CASTING INDICATOR (Off-Field Casting Bar) ---
	_support_cast_panel = PanelContainer.new()
	_support_cast_panel.anchor_left = 0.34
	_support_cast_panel.anchor_right = 0.66
	_support_cast_panel.offset_top = 118
	_support_cast_panel.offset_bottom = 166
	_support_cast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_support_cast_panel.visible = false
	var sup_cast_st := StyleBoxFlat.new()
	sup_cast_st.bg_color = Color(0.11, 0.14, 0.21, 0.92)
	sup_cast_st.set_border_width_all(2)
	sup_cast_st.border_color = Color("#79BCE0")
	sup_cast_st.set_corner_radius_all(8)
	sup_cast_st.set_content_margin_all(6)
	_support_cast_panel.add_theme_stylebox_override("panel", sup_cast_st)
	add_child(_support_cast_panel)

	var sup_cast_vbox := VBoxContainer.new()
	sup_cast_vbox.add_theme_constant_override("separation", 3)
	sup_cast_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_support_cast_panel.add_child(sup_cast_vbox)

	_support_cast_label = Label.new()
	_support_cast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_support_cast_label.add_theme_font_size_override("font_size", 12)
	_support_cast_label.add_theme_color_override("font_color", Color("#F8F8F5"))
	_support_cast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sup_cast_vbox.add_child(_support_cast_label)

	_support_cast_bar = ProgressBar.new()
	_support_cast_bar.min_value = 0.0
	_support_cast_bar.max_value = 1.0
	_support_cast_bar.show_percentage = false
	_support_cast_bar.custom_minimum_size = Vector2(0, 10)
	_support_cast_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sc_fill := StyleBoxFlat.new()
	sc_fill.bg_color = Color("#79BCE0")
	sc_fill.set_corner_radius_all(3)
	_support_cast_bar.add_theme_stylebox_override("fill", sc_fill)
	sup_cast_vbox.add_child(_support_cast_bar)

	# --- M03D: SHARED SHORT EX SKILL SCENE CUT-IN OVERLAY ---
	_skill_scene_overlay = Control.new()
	_skill_scene_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skill_scene_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_scene_overlay.visible = false
	add_child(_skill_scene_overlay)

	var scene_dim := ColorRect.new()
	scene_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scene_dim.color = Color(0.03, 0.02, 0.06, 0.42)
	scene_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_scene_overlay.add_child(scene_dim)

	_skill_scene_strip = PanelContainer.new()
	_skill_scene_strip.anchor_left = 0.0
	_skill_scene_strip.anchor_right = 1.0
	_skill_scene_strip.anchor_top = 0.34
	_skill_scene_strip.anchor_bottom = 0.62
	_skill_scene_strip.offset_left = 0
	_skill_scene_strip.offset_right = 0
	_skill_scene_strip.offset_top = 0
	_skill_scene_strip.offset_bottom = 0
	_skill_scene_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var strip_st := StyleBoxFlat.new()
	strip_st.bg_color = Color(0.15, 0.12, 0.22, 0.94)
	strip_st.border_width_top = 4
	strip_st.border_width_bottom = 4
	strip_st.border_color = Color("#7953B5")
	strip_st.set_content_margin_all(18)
	_skill_scene_strip.add_theme_stylebox_override("panel", strip_st)
	_skill_scene_overlay.add_child(_skill_scene_strip)

	var strip_center := CenterContainer.new()
	strip_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_scene_strip.add_child(strip_center)

	var strip_hbox := HBoxContainer.new()
	strip_hbox.add_theme_constant_override("separation", 26)
	strip_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip_center.add_child(strip_hbox)

	# Placeholder Portrait Frame (colored with Character Primary & Secondary Color)
	_skill_scene_portrait = PanelContainer.new()
	_skill_scene_portrait.custom_minimum_size = Vector2(126, 132)
	_skill_scene_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var port_st := StyleBoxFlat.new()
	port_st.bg_color = Color("#25966B")
	port_st.set_border_width_all(4)
	port_st.border_color = Color("#F8F8F5")
	port_st.set_corner_radius_all(14)
	_skill_scene_portrait.add_theme_stylebox_override("panel", port_st)
	strip_hbox.add_child(_skill_scene_portrait)

	var port_vbox := VBoxContainer.new()
	port_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	port_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_scene_portrait.add_child(port_vbox)

	_skill_scene_kanji = Label.new()
	_skill_scene_kanji.text = "薺"
	_skill_scene_kanji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skill_scene_kanji.add_theme_font_size_override("font_size", 42)
	_skill_scene_kanji.add_theme_color_override("font_color", Color("#FFFFFF"))
	_skill_scene_kanji.add_theme_color_override("font_outline_color", Color("#1C1924"))
	_skill_scene_kanji.add_theme_constant_override("outline_size", 6)
	_skill_scene_kanji.mouse_filter = Control.MOUSE_FILTER_IGNORE
	port_vbox.add_child(_skill_scene_kanji)

	_skill_scene_role_lbl = Label.new()
	_skill_scene_role_lbl.text = "FIGHTER"
	_skill_scene_role_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skill_scene_role_lbl.add_theme_font_size_override("font_size", 12)
	_skill_scene_role_lbl.add_theme_color_override("font_color", Color("#F8F8F5"))
	_skill_scene_role_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	port_vbox.add_child(_skill_scene_role_lbl)

	# Skill Title Block
	var text_vbox := VBoxContainer.new()
	text_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	text_vbox.add_theme_constant_override("separation", 6)
	text_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip_hbox.add_child(text_vbox)

	_skill_scene_sub_lbl = Label.new()
	_skill_scene_sub_lbl.text = "EX SKILL  •  NAZUNA"
	_skill_scene_sub_lbl.add_theme_font_size_override("font_size", 16)
	_skill_scene_sub_lbl.add_theme_color_override("font_color", Color("#F8F8F5"))
	_skill_scene_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vbox.add_child(_skill_scene_sub_lbl)

	_skill_scene_name_lbl = Label.new()
	_skill_scene_name_lbl.text = "SHEPHERD'S ARC"
	_skill_scene_name_lbl.add_theme_font_size_override("font_size", 38)
	_skill_scene_name_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	_skill_scene_name_lbl.add_theme_color_override("font_outline_color", Color("#1C1924"))
	_skill_scene_name_lbl.add_theme_constant_override("outline_size", 8)
	_skill_scene_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vbox.add_child(_skill_scene_name_lbl)

	# Large Heroic Anime Cut-in Bust on Left Side (matching reference video 00:09 — slides in cleanly!)
	_skill_scene_art = TextureRect.new()
	_skill_scene_art.name = "EXCutinArt"
	_skill_scene_art.anchor_left = 0.0
	_skill_scene_art.anchor_top = 0.14
	_skill_scene_art.anchor_right = 0.42
	_skill_scene_art.anchor_bottom = 0.96
	_skill_scene_art.offset_left = 12
	_skill_scene_art.offset_right = 0
	_skill_scene_art.offset_top = 0
	_skill_scene_art.offset_bottom = 0
	_skill_scene_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_skill_scene_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_skill_scene_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_scene_art.visible = false
	_skill_scene_overlay.add_child(_skill_scene_art)

	# --- TOP-LEFT SKILL DETAIL PANEL (visible only while a Skill Card is selected) ---
	_skill_info_panel = PanelContainer.new()
	_skill_info_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_skill_info_panel.offset_left = 18
	_skill_info_panel.offset_top = 66
	_skill_info_panel.offset_right = 410
	_skill_info_panel.offset_bottom = 224
	_skill_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_info_panel.visible = false
	var info_style := StyleBoxFlat.new()
	info_style.bg_color = Color(0.11, 0.09, 0.16, 0.94)
	info_style.set_border_width_all(2)
	info_style.border_width_left = 6
	info_style.border_color = Color("#7953B5")
	info_style.set_corner_radius_all(10)
	info_style.set_content_margin_all(12)
	_skill_info_panel.add_theme_stylebox_override("panel", info_style)
	add_child(_skill_info_panel)

	var info_vbox := VBoxContainer.new()
	info_vbox.add_theme_constant_override("separation", 6)
	info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_info_panel.add_child(info_vbox)

	var info_header := HBoxContainer.new()
	info_header.add_theme_constant_override("separation", 10)
	info_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(info_header)

	_skill_info_icon = PanelContainer.new()
	_skill_info_icon.custom_minimum_size = Vector2(42, 42)
	_skill_info_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skill_info_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var i_st := StyleBoxFlat.new()
	i_st.bg_color = Color("#7953B5")
	i_st.set_border_width_all(2)
	i_st.border_color = Color("#F8F8F5")
	i_st.set_corner_radius_all(21)
	_skill_info_icon.add_theme_stylebox_override("panel", i_st)
	info_header.add_child(_skill_info_icon)

	_skill_info_icon_lbl = Label.new()
	_skill_info_icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skill_info_icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_skill_info_icon_lbl.add_theme_font_size_override("font_size", 14)
	_skill_info_icon_lbl.add_theme_color_override("font_color", Color("#F8F8F5"))
	_skill_info_icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_info_icon.add_child(_skill_info_icon_lbl)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_header.add_child(title_vbox)

	_skill_info_title = Label.new()
	_skill_info_title.add_theme_font_size_override("font_size", 18)
	_skill_info_title.add_theme_color_override("font_color", Color("#FFFFFF"))
	_skill_info_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_vbox.add_child(_skill_info_title)

	_skill_info_meta = Label.new()
	_skill_info_meta.add_theme_font_size_override("font_size", 12)
	_skill_info_meta.add_theme_color_override("font_color", Color("#D8D4E6"))
	_skill_info_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_vbox.add_child(_skill_info_meta)

	_skill_info_desc = Label.new()
	_skill_info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skill_info_desc.add_theme_font_size_override("font_size", 13)
	_skill_info_desc.add_theme_color_override("font_color", Color("#EAE6F5"))
	_skill_info_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(_skill_info_desc)

	_aim_label = Label.new()
	_aim_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aim_label.add_theme_font_size_override("font_size", 12)
	_aim_label.add_theme_color_override("font_color", Color("#67D6A3"))
	_aim_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(_aim_label)

	# --- BOTTOM-RIGHT SKILL CARD DOCK (Blue Archive Style: Cards Above Shared Cost + Big Cost Number) ---
	var bottom_panel := PanelContainer.new()
	bottom_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bottom_panel.offset_left = -640
	bottom_panel.offset_right = -16
	bottom_panel.offset_top = -178
	bottom_panel.offset_bottom = -14
	var bot_style := StyleBoxFlat.new()
	bot_style.bg_color = Color(0.12, 0.10, 0.17, 0.86)
	bot_style.set_border_width_all(1)
	bot_style.border_color = Color("#4B4263")
	bot_style.set_corner_radius_all(12)
	bot_style.set_content_margin_all(10)
	bottom_panel.add_theme_stylebox_override("panel", bot_style)
	add_child(bottom_panel)

	var bot_vbox := VBoxContainer.new()
	bot_vbox.add_theme_constant_override("separation", 8)
	bottom_panel.add_child(bot_vbox)

	# Row 1 (TOP): Next Card + 3 Skill Cards
	var hand_row := HBoxContainer.new()
	hand_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hand_row.add_theme_constant_override("separation", 8)
	bot_vbox.add_child(hand_row)

	_next_card_panel = PanelContainer.new()
	_next_card_panel.custom_minimum_size = Vector2(96, 86)
	var next_st := StyleBoxFlat.new()
	next_st.bg_color = Color(0.18, 0.16, 0.25, 0.9)
	next_st.set_border_width_all(1)
	next_st.border_color = Color("#5E547A")
	next_st.set_corner_radius_all(8)
	next_st.set_content_margin_all(6)
	_next_card_panel.add_theme_stylebox_override("panel", next_st)
	hand_row.add_child(_next_card_panel)

	_next_card_label = Label.new()
	_next_card_label.text = "NEXT\n—"
	_next_card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next_card_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_next_card_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_next_card_label.add_theme_font_size_override("font_size", 11)
	_next_card_label.add_theme_color_override("font_color", Color("#C9C3DA"))
	_next_card_panel.add_child(_next_card_label)

	_cards_hbox = HBoxContainer.new()
	_cards_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_hbox.add_theme_constant_override("separation", 8)
	hand_row.add_child(_cards_hbox)

	# Row 2 (BOTTOM): Shared Cost Gauge + Large Cost Number at Bottom-Right
	var cost_row := HBoxContainer.new()
	cost_row.add_theme_constant_override("separation", 12)
	cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bot_vbox.add_child(cost_row)

	var cost_bar_vbox := VBoxContainer.new()
	cost_bar_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cost_bar_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cost_bar_vbox.add_theme_constant_override("separation", 3)
	cost_row.add_child(cost_bar_vbox)

	_cost_title_lbl = Label.new()
	_cost_title_lbl.text = "SHARED COST"
	_cost_title_lbl.add_theme_font_size_override("font_size", 11)
	_cost_title_lbl.add_theme_color_override("font_color", Color("#C9B6F2"))
	cost_bar_vbox.add_child(_cost_title_lbl)

	# 10-Block Segmented Shared Cost Gauge (Blue Archive style)
	var blocks_hbox := HBoxContainer.new()
	blocks_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blocks_hbox.add_theme_constant_override("separation", 4)
	cost_bar_vbox.add_child(blocks_hbox)

	_cost_blocks.clear()
	for bi in range(10):
		var blk := ProgressBar.new()
		blk.min_value = 0.0
		blk.max_value = 1.0
		blk.value = 0.0
		blk.show_percentage = false
		blk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		blk.custom_minimum_size = Vector2(0, 20)
		var bg_st := StyleBoxFlat.new()
		bg_st.bg_color = Color(0.08, 0.07, 0.12, 0.96)
		bg_st.set_border_width_all(1)
		bg_st.border_color = Color("#463C61")
		bg_st.set_corner_radius_all(3)
		blk.add_theme_stylebox_override("background", bg_st)
		var fill_st := StyleBoxFlat.new()
		fill_st.bg_color = Color("#7953B5")
		fill_st.set_corner_radius_all(3)
		blk.add_theme_stylebox_override("fill", fill_st)
		blocks_hbox.add_child(blk)
		_cost_blocks.append(blk)

	# Big Bold Cost Readout at Bottom-Right Corner
	_cost_label = Label.new()
	_cost_label.text = "5"
	_cost_label.custom_minimum_size = Vector2(92, 42)
	_cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cost_label.add_theme_font_size_override("font_size", 32)
	_cost_label.add_theme_color_override("font_color", Color("#F8F8F5"))
	_cost_label.add_theme_color_override("font_outline_color", Color("#7953B5"))
	_cost_label.add_theme_constant_override("outline_size", 5)
	cost_row.add_child(_cost_label)

	# --- TOP-RIGHT ENEMY COMPETITIVE AI 10-BLOCK COST GAUGE (visible in PvP / Competitive Enemy Mode) ---
	_enemy_cost_panel = PanelContainer.new()
	_enemy_cost_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_enemy_cost_panel.offset_left = -410
	_enemy_cost_panel.offset_right = -16
	_enemy_cost_panel.offset_top = 62
	_enemy_cost_panel.offset_bottom = 140
	_enemy_cost_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_enemy_cost_panel.visible = false
	var ec_st := StyleBoxFlat.new()
	ec_st.bg_color = Color(0.16, 0.09, 0.13, 0.88)
	ec_st.set_border_width_all(1)
	ec_st.border_color = Color("#C84B5A")
	ec_st.set_corner_radius_all(10)
	ec_st.set_content_margin_all(8)
	_enemy_cost_panel.add_theme_stylebox_override("panel", ec_st)
	add_child(_enemy_cost_panel)

	var ec_vbox := VBoxContainer.new()
	ec_vbox.add_theme_constant_override("separation", 4)
	ec_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_enemy_cost_panel.add_child(ec_vbox)

	var ec_hdr := HBoxContainer.new()
	ec_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ec_vbox.add_child(ec_hdr)

	_enemy_cost_title_lbl = Label.new()
	_enemy_cost_title_lbl.text = "ENEMY AI COST"
	_enemy_cost_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enemy_cost_title_lbl.add_theme_font_size_override("font_size", 11)
	_enemy_cost_title_lbl.add_theme_color_override("font_color", Color("#F5A9B8"))
	_enemy_cost_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ec_hdr.add_child(_enemy_cost_title_lbl)

	_enemy_cost_label = Label.new()
	_enemy_cost_label.text = "5/10"
	_enemy_cost_label.add_theme_font_size_override("font_size", 15)
	_enemy_cost_label.add_theme_color_override("font_color", Color("#FFFFFF"))
	_enemy_cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ec_hdr.add_child(_enemy_cost_label)

	var ec_blocks_row := HBoxContainer.new()
	ec_blocks_row.add_theme_constant_override("separation", 3)
	ec_blocks_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ec_vbox.add_child(ec_blocks_row)

	_enemy_cost_blocks.clear()
	for ei in range(10):
		var eblk := ProgressBar.new()
		eblk.min_value = 0.0
		eblk.max_value = 1.0
		eblk.value = 0.0
		eblk.show_percentage = false
		eblk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eblk.custom_minimum_size = Vector2(0, 14)
		eblk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ebg := StyleBoxFlat.new()
		ebg.bg_color = Color(0.09, 0.06, 0.09, 0.95)
		ebg.set_border_width_all(1)
		ebg.border_color = Color("#613542")
		ebg.set_corner_radius_all(3)
		eblk.add_theme_stylebox_override("background", ebg)
		var efill := StyleBoxFlat.new()
		efill.bg_color = Color("#D64B5E")
		efill.set_corner_radius_all(3)
		eblk.add_theme_stylebox_override("fill", efill)
		ec_blocks_row.add_child(eblk)
		_enemy_cost_blocks.append(eblk)

	_enemy_ai_status_lbl = Label.new()
	_enemy_ai_status_lbl.text = "AI: Ready"
	_enemy_ai_status_lbl.add_theme_font_size_override("font_size", 10)
	_enemy_ai_status_lbl.add_theme_color_override("font_color", Color("#E8C8D0"))
	_enemy_ai_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ec_vbox.add_child(_enemy_ai_status_lbl)

	# --- VICTORY / DEFEAT OVERLAY ---
	_result_overlay = Control.new()
	_result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.visible = false
	add_child(_result_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.08, 0.06, 0.12, 0.72)
	_result_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(420, 220)
	var cst := StyleBoxFlat.new()
	cst.bg_color = Color("#24202D")
	cst.set_border_width_all(2)
	cst.border_color = Color("#7953B5")
	cst.set_corner_radius_all(12)
	cst.set_content_margin_all(24)
	card.add_theme_stylebox_override("panel", cst)
	center.add_child(card)

	var rvbox := VBoxContainer.new()
	rvbox.alignment = BoxContainer.ALIGNMENT_CENTER
	rvbox.add_theme_constant_override("separation", 14)
	card.add_child(rvbox)

	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.add_theme_font_size_override("font_size", 32)
	rvbox.add_child(_result_title)

	_result_reason = Label.new()
	_result_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_reason.add_theme_color_override("font_color", Color("#D8D4E6"))
	rvbox.add_child(_result_reason)

	var rbtns := HBoxContainer.new()
	rbtns.alignment = BoxContainer.ALIGNMENT_CENTER
	rbtns.add_theme_constant_override("separation", 14)
	rvbox.add_child(rbtns)

	var retry_btn := Button.new()
	retry_btn.text = "Retry Battle"
	retry_btn.custom_minimum_size = Vector2(130, 42)
	retry_btn.pressed.connect(func():
		_result_overlay.visible = false
		retry_requested.emit()
	)
	rbtns.add_child(retry_btn)

	var overlay_respawn_btn := Button.new()
	overlay_respawn_btn.text = "Respawn Enemies"
	overlay_respawn_btn.custom_minimum_size = Vector2(150, 42)
	overlay_respawn_btn.pressed.connect(func():
		_result_overlay.visible = false
		respawn_enemies_requested.emit()
	)
	rbtns.add_child(overlay_respawn_btn)

	var form_btn := Button.new()
	form_btn.text = "Edit Party"
	form_btn.custom_minimum_size = Vector2(115, 42)
	form_btn.pressed.connect(func():
		_result_overlay.visible = false
		return_to_party_requested.emit()
	)
	rbtns.add_child(form_btn)

	var res_bgm_btn := Button.new()
	res_bgm_btn.text = "BGM -5s"
	res_bgm_btn.custom_minimum_size = Vector2(92, 42)
	res_bgm_btn.pressed.connect(func(): bgm_seek_end_requested.emit())
	rbtns.add_child(res_bgm_btn)

	_build_pve_wave_hud()

func set_artwork_manager(p_art_mgr: CharacterArtworkManager) -> void:
	artwork_manager = p_art_mgr

func show_for_battle(stage: StageData) -> void:
	visible = true
	_result_overlay.visible = false
	_tactical_dim_rect.visible = false
	_skill_info_panel.visible = false
	_skill_scene_overlay.visible = false
	_cutin_panel.visible = false
	if _wave_banner_panel != null:
		_wave_banner_panel.visible = false
	if _boss_cast_panel != null:
		_boss_cast_panel.visible = false
	_wave_banner_timer = 0.0
	_stage_label.text = "PvP — Competitive AI Match" if (battle_manager.party_setup != null and battle_manager.party_setup.pvp_mode) else ("%s — %s" % [stage.stage_id, stage.stage_name] if stage else "Battle")
	_enemy_cost_panel.visible = battle_manager.is_competitive_enemy_active()
	_scene_toggle_btn.text = "EX Scene: ON" if battle_manager.config.enable_ex_skill_scene else "EX Scene: OFF"
	_pause_btn.text = "Pause"
	_speed_is_2x = false
	_speed_btn.text = "Speed x1"
	battle_manager.set_battle_speed(1.0)

func set_aiming_status(text: String, is_valid: bool) -> void:
	if text.is_empty():
		return
	_aim_label.text = text
	_aim_label.add_theme_color_override("font_color", Color("#67D6A3") if is_valid else Color("#FF7575"))
	var st := _skill_info_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if st != null:
		if not is_valid:
			st.border_color = Color("#E05A5A")
		else:
			var sel := battle_manager.get_selected_card()
			st.border_color = CombatEnums.attack_type_color(_get_card_attack_type(sel)) if sel else Color("#25966B")

func _process(delta: float) -> void:
	if not visible:
		return

	# Update cut-in banner timer
	if _cutin_timer > 0.0:
		_cutin_timer -= delta
		if _cutin_timer <= 0.0:
			_cutin_panel.visible = false
	if _wave_banner_timer > 0.0:
		_wave_banner_timer -= delta
		if _wave_banner_timer <= 0.0 and _wave_banner_panel != null:
			_wave_banner_panel.visible = false

	# Update T02-12 PvE Wave Runtime HUD (Wave X/Y, Remaining Enemies, Clear Time)
	if _wave_status_lbl != null and battle_manager != null:
		var rem_e: int = 0
		for e in battle_manager.enemy_combat_units:
			if is_instance_valid(e) and e.is_alive():
				rem_e += 1
		var elapsed_t: float = battle_manager.battle_timer.elapsed if battle_manager.battle_timer != null else 0.0
		if battle_manager.pve_controller != null and battle_manager.pve_controller.active:
			var pc := battle_manager.pve_controller
			var mode_s := " [Single Wave Test]" if pc.single_wave_index >= 0 else ""
			_wave_status_lbl.text = "Wave %d / %d (%s)%s  •  Enemies: %d  •  Time: %.1fs" % [
				pc.get_display_wave_number(), pc.total_waves, pc.get_current_wave_name(), mode_s, pc.get_remaining_enemy_count(), elapsed_t
			]
		else:
			_wave_status_lbl.text = "Enemies Remaining: %d  •  Elapsed: %.1fs" % [rem_e, elapsed_t]

	_refresh_boss_big_hp_hud()

	# Project overhead bars for each alive 2D CombatUnit
	if battlefield != null:
		for unit in _unit_bars.keys():
			var bar_root: Control = _unit_bars[unit]
			if not is_instance_valid(unit) or not unit.is_alive():
				bar_root.visible = false
				continue
			var world_pos: Vector2 = unit.get_hud_anchor_world_pos()
			var screen_pos: Vector2 = battlefield.world_to_screen(world_pos)
			bar_root.visible = true
			bar_root.position = screen_pos - Vector2(bar_root.size.x * 0.5, bar_root.size.y)
			_refresh_unit_bar(unit, bar_root)

	# Animate floating damage/heal numbers
	for i in range(_floating_numbers.size() - 1, -1, -1):
		var fn: Dictionary = _floating_numbers[i]
		var lbl: Label = fn["label"]
		if not is_instance_valid(lbl):
			_floating_numbers.remove_at(i)
			continue
		fn["elapsed"] = float(fn["elapsed"]) + delta
		var t: float = float(fn["elapsed"]) / float(fn["duration"])
		lbl.position.y -= 42.0 * delta
		lbl.modulate.a = clampf(1.0 - t * t, 0.0, 1.0)
		if t >= 1.0:
			lbl.queue_free()
			_floating_numbers.remove_at(i)

	# Refresh Support Casting Indicator (off-field Hitomi)
	var casting_sup: SupportUnit = null
	for s in battle_manager.player_support_units:
		if is_instance_valid(s) and s.is_casting_skill and not s.is_in_skill_recovery:
			casting_sup = s
			break
	if casting_sup != null:
		_support_cast_panel.visible = true
		_support_cast_label.text = "%s — Casting %s..." % [casting_sup.unit_data.display_name, casting_sup.casting_skill_name]
		_support_cast_bar.value = casting_sup.cast_progress
	else:
		_support_cast_panel.visible = false

	# Refresh Enemy Competitive AI HUD panel visibility & decision status
	if _enemy_cost_panel != null and battle_manager != null:
		var comp_active := battle_manager.is_competitive_enemy_active()
		_enemy_cost_panel.visible = comp_active
		if comp_active and battle_manager.competitive_ai != null:
			_enemy_ai_status_lbl.text = "AI: %s" % battle_manager.competitive_ai.get_last_decision_note()

	# Refresh card affordability & casting lock tint
	var cur_cost := battle_manager.cost_manager.current_cost
	for i in range(_card_buttons.size()):
		var card := battle_manager.card_manager.get_card_at(i)
		if card == null:
			continue
		var is_casting := battle_manager.skill_engine.is_unit_casting(card.owner_unit)
		var can_pay := cur_cost + 0.0001 >= card.skill_data.cost
		_card_buttons[i].modulate = Color.WHITE if (can_pay and not is_casting) else Color(0.50, 0.50, 0.58, 0.80)

func _on_units_spawned(player_combat: Array, enemy_combat: Array, _player_supports: Array) -> void:
	for c in _unit_hud_layer.get_children():
		c.queue_free()
	_unit_bars.clear()

	var all: Array = []
	all.append_array(player_combat)
	all.append_array(enemy_combat)
	for u in all:
		var bar := _create_unit_bar(u)
		_unit_hud_layer.add_child(bar)
		_unit_bars[u] = bar

func _create_unit_bar(unit: CombatUnit) -> Control:
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(108, 38)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 2)

	var name_lbl := Label.new()
	name_lbl.name = "NameLbl"
	name_lbl.text = "%s" % unit.unit_data.display_name
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.add_theme_font_size_override("font_size", 11)
	name_lbl.add_theme_color_override("font_color", Color("#F8F8F5"))
	name_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	name_lbl.add_theme_constant_override("outline_size", 3)
	root.add_child(name_lbl)

	var hp_bg := ColorRect.new()
	hp_bg.name = "HPBg"
	hp_bg.custom_minimum_size = Vector2(100, 9)
	hp_bg.color = Color(0.1, 0.09, 0.14, 0.9)
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hp_bg)

	var hp_fill := ColorRect.new()
	hp_fill.name = "HPFill"
	hp_fill.color = Color("#25966B") if unit.faction == CombatEnums.Faction.PLAYER else CombatEnums.defense_type_color(unit.unit_data.defense_type)
	hp_fill.position = Vector2.ZERO
	hp_fill.size = Vector2(100, 9)
	hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bg.add_child(hp_fill)

	var shield_fill := ColorRect.new()
	shield_fill.name = "ShieldFill"
	shield_fill.color = Color("#E89BC1")
	shield_fill.position = Vector2.ZERO
	shield_fill.size = Vector2(0, 4)
	shield_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bg.add_child(shield_fill)

	# Placeholder Overhead Casting Bar (visible during Preparation / Casting)
	var cast_bg := ColorRect.new()
	cast_bg.name = "CastBg"
	cast_bg.custom_minimum_size = Vector2(100, 6)
	cast_bg.color = Color(0.09, 0.08, 0.14, 0.92)
	cast_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cast_bg.visible = false
	root.add_child(cast_bg)

	var cast_fill := ColorRect.new()
	cast_fill.name = "CastFill"
	cast_fill.color = Color("#F5D76E")
	cast_fill.position = Vector2.ZERO
	cast_fill.size = Vector2(0, 6)
	cast_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cast_bg.add_child(cast_fill)

	var meta_lbl := Label.new()
	meta_lbl.name = "MetaLbl"
	meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_lbl.add_theme_font_size_override("font_size", 9)
	meta_lbl.add_theme_color_override("font_color", Color("#D8D4E6"))
	meta_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	meta_lbl.add_theme_constant_override("outline_size", 2)
	root.add_child(meta_lbl)

	return root

func _refresh_unit_bar(unit: CombatUnit, bar_root: Control) -> void:
	var hp_bg: ColorRect = bar_root.get_node("HPBg")
	var hp_fill: ColorRect = hp_bg.get_node("HPFill")
	var shield_fill: ColorRect = hp_bg.get_node("ShieldFill")
	var meta_lbl: Label = bar_root.get_node("MetaLbl")

	var w: float = hp_bg.size.x
	var hp_ratio := clampf(unit.current_hp / maxf(1.0, unit.max_hp), 0.0, 1.0)
	hp_fill.size.x = w * hp_ratio

	var sh := unit.shield_manager.get_total_shield()
	var sh_ratio := clampf(sh / maxf(1.0, unit.max_hp), 0.0, 1.0)
	shield_fill.size.x = w * sh_ratio

	var cast_bg: ColorRect = bar_root.get_node("CastBg")
	var cast_fill: ColorRect = cast_bg.get_node("CastFill")
	if unit.is_casting_skill and not unit.is_in_skill_recovery:
		cast_bg.visible = true
		cast_fill.size.x = w * unit.cast_progress
		cast_fill.color = unit.casting_accent_color.lightened(0.2)
	else:
		cast_bg.visible = false

	var tags: Array[String] = [
		"%s/%s" % [CombatEnums.attack_type_name(unit.unit_data.attack_type).left(3), CombatEnums.defense_type_name(unit.unit_data.defense_type).left(3)]
	]
	if _show_enemy_stats_debug and unit.faction == CombatEnums.Faction.ENEMY:
		tags.append("%s HP %.0f/%.0f ATK %.0f R %.1f" % [
			CombatEnums.enemy_tier_symbol(unit.unit_data.enemy_tier),
			unit.current_hp,
			unit.max_hp,
			unit.get_effective_atk(),
			unit.unit_data.attack_range,
		])
	elif unit.faction == CombatEnums.Faction.ENEMY and (unit.unit_data.enemy_tier == CombatEnums.EnemyTier.BOSS or unit.unit_data.unit_class == CombatEnums.UnitClass.BOSS):
		if unit.behavior_hp_mode == "INFINITE":
			tags.append("HP: ∞")
		else:
			tags.append("HP %s / %s" % [_fmt_int(unit.current_hp), _fmt_int(unit.max_hp)])
	if unit.ai != null and unit.ai.is_retreating():
		tags.append("RETREAT")
	if unit.is_casting_skill:
		tags.append("RECOVER" if unit.is_in_skill_recovery else "CASTING")
	if unit.status_manager.has_effect(CombatEnums.StatusEffectType.SLOW):
		tags.append("SLOW")
	if sh > 1.0:
		tags.append("SHIELD")
	meta_lbl.text = " | ".join(tags)

func _on_time_updated(_rem: float, _dur: float) -> void:
	_timer_label.text = battle_manager.battle_timer.format_mm_ss()

func _on_cost_changed(cur: float, mx: float) -> void:
	var block_count: int = _cost_blocks.size()
	for i in range(block_count):
		var blk: ProgressBar = _cost_blocks[i]
		var fill_val: float = clampf(cur - float(i), 0.0, 1.0)
		blk.value = fill_val
		var f_st := blk.get_theme_stylebox("fill") as StyleBoxFlat
		if f_st != null:
			f_st.bg_color = Color("#9B6FE8") if fill_val >= 0.999 else Color("#664699")
	_cost_label.text = "%d/%d" % [int(floor(cur)), int(mx)]
	if _cost_title_lbl != null and battle_manager != null and battle_manager.cost_manager != null:
		var cm: CostManager = battle_manager.cost_manager
		_cost_title_lbl.text = "SHARED COST  (+%.2f/s • %d Combat Alive)" % [cm.get_effective_regen_per_second(), cm.active_combat_units]

func _on_enemy_cost_changed(cur: float, mx: float) -> void:
	for i in range(_enemy_cost_blocks.size()):
		var blk: ProgressBar = _enemy_cost_blocks[i]
		var fill_val: float = clampf(cur - float(i), 0.0, 1.0)
		blk.value = fill_val
		var f_st := blk.get_theme_stylebox("fill") as StyleBoxFlat
		if f_st != null:
			f_st.bg_color = Color("#F05B72") if fill_val >= 0.999 else Color("#A33A4B")
	if _enemy_cost_label != null:
		_enemy_cost_label.text = "%d/%d" % [int(floor(cur)), int(mx)]
	if _enemy_cost_title_lbl != null and battle_manager != null and battle_manager.enemy_cost_manager != null:
		var ecm: CostManager = battle_manager.enemy_cost_manager
		_enemy_cost_title_lbl.text = "ENEMY AI COST  (+%.2f/s • %d Alive)" % [ecm.get_effective_regen_per_second(), ecm.active_combat_units]

func _get_card_attack_type(entry: SkillCardManager.CardEntry) -> CombatEnums.AttackType:
	if entry == null:
		return CombatEnums.AttackType.NONE
	if entry.skill_data != null and entry.skill_data.attack_type != CombatEnums.AttackType.NONE:
		return entry.skill_data.attack_type
	if entry.unit_data != null:
		return entry.unit_data.attack_type
	return CombatEnums.AttackType.NONE

func _on_hand_updated(hand: Array, next_card: SkillCardManager.CardEntry) -> void:
	for c in _cards_hbox.get_children():
		c.queue_free()
	_card_buttons.clear()

	for i in range(hand.size()):
		var entry: SkillCardManager.CardEntry = hand[i]
		var atk_type := _get_card_attack_type(entry)
		var card_color := CombatEnums.attack_type_color(atk_type)
		var type_tag := "SUPPORT" if atk_type == CombatEnums.AttackType.NONE else CombatEnums.attack_type_name(atk_type).to_upper()

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(158, 86)
		btn.text = ""
		var st := StyleBoxFlat.new()
		st.bg_color = card_color.darkened(0.52)
		st.set_border_width_all(2)
		st.border_width_left = 6
		st.border_color = card_color
		st.set_corner_radius_all(8)
		btn.add_theme_stylebox_override("normal", st)

		var hover_st := st.duplicate() as StyleBoxFlat
		hover_st.bg_color = card_color.darkened(0.38)
		btn.add_theme_stylebox_override("hover", hover_st)

		# Inner card content: Character Color Icon + Skill & Attack Type Info
		var hbox := HBoxContainer.new()
		hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hbox.offset_left = 10
		hbox.offset_right = -10
		hbox.offset_top = 6
		hbox.offset_bottom = -6
		hbox.add_theme_constant_override("separation", 10)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(hbox)

		# Character Color Icon Badge OR T03-06 Skill Card (1:1) Artwork!
		var sk_card_tex: Texture2D = artwork_manager.get_slot_texture(entry.unit_data.unit_id, "skill_card", entry.unit_data.get_asset_character_id()) if artwork_manager != null else null
		if sk_card_tex != null:
			var sk_tr := TextureRect.new()
			sk_tr.texture = sk_card_tex
			sk_tr.custom_minimum_size = Vector2(44, 44) # Exact 1:1 Skill Card ratio
			sk_tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sk_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			sk_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			sk_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hbox.add_child(sk_tr)
		else:
			var icon_panel := PanelContainer.new()
			icon_panel.custom_minimum_size = Vector2(44, 44)
			icon_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			icon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var icon_st := StyleBoxFlat.new()
			icon_st.bg_color = entry.unit_data.primary_color
			icon_st.set_border_width_all(3)
			icon_st.border_color = entry.unit_data.secondary_color
			icon_st.set_corner_radius_all(22)
			icon_panel.add_theme_stylebox_override("panel", icon_st)
			hbox.add_child(icon_panel)

			var icon_lbl := Label.new()
			icon_lbl.text = entry.unit_data.display_name.left(2).to_upper()
			icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			icon_lbl.add_theme_font_size_override("font_size", 14)
			icon_lbl.add_theme_color_override("font_color", Color("#F8F8F5"))
			icon_lbl.add_theme_color_override("font_outline_color", Color("#1C1924"))
			icon_lbl.add_theme_constant_override("outline_size", 4)
			icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_panel.add_child(icon_lbl)

		# Text details
		var info_vbox := VBoxContainer.new()
		info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info_vbox.add_theme_constant_override("separation", 2)
		info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(info_vbox)

		# Clean Card Content (NO skill name on card — shown at Top-Left when selected)
		var top_line := Label.new()
		top_line.text = "[%d] %s" % [i + 1, entry.unit_data.display_name]
		top_line.add_theme_font_size_override("font_size", 14)
		top_line.add_theme_color_override("font_color", Color("#FFFFFF"))
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vbox.add_child(top_line)

		var cost_line := Label.new()
		cost_line.text = "COST %d" % int(entry.skill_data.cost)
		cost_line.add_theme_font_size_override("font_size", 16)
		cost_line.add_theme_color_override("font_color", Color("#F8F8F5"))
		cost_line.add_theme_color_override("font_outline_color", Color("#1C1924"))
		cost_line.add_theme_constant_override("outline_size", 3)
		cost_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vbox.add_child(cost_line)

		var type_line := Label.new()
		type_line.text = type_tag
		type_line.add_theme_font_size_override("font_size", 11)
		type_line.add_theme_color_override("font_color", card_color.lightened(0.35))
		type_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vbox.add_child(type_line)

		btn.pressed.connect(func(): battle_manager.select_skill_card(i))
		_cards_hbox.add_child(btn)
		_card_buttons.append(btn)

	if next_card != null:
		var next_type := _get_card_attack_type(next_card)
		var next_col := CombatEnums.attack_type_color(next_type)
		var next_st := _next_card_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if next_st != null:
			next_st.border_color = next_col
			next_st.bg_color = next_col.darkened(0.68)
		_next_card_label.text = "NEXT\n%s\nCost %d" % [next_card.unit_data.display_name, int(next_card.skill_data.cost)]
	else:
		_next_card_label.text = "NEXT\n(In Hand)"

func _on_skill_selection_changed(selected_index: int, card: SkillCardManager.CardEntry) -> void:
	for i in range(_card_buttons.size()):
		var st := _card_buttons[i].get_theme_stylebox("normal") as StyleBoxFlat
		if st == null:
			continue
		if i == selected_index:
			st.border_color = Color("#F8F8F5")
			st.set_border_width_all(3)
		else:
			var c := battle_manager.card_manager.get_card_at(i)
			st.border_color = CombatEnums.attack_type_color(_get_card_attack_type(c)) if c else Color("#7953B5")
			st.set_border_width_all(2)
			st.border_width_left = 6

	if card == null:
		_tactical_dim_rect.visible = false
		_skill_info_panel.visible = false
	else:
		var atk_type := _get_card_attack_type(card)
		var type_col := CombatEnums.attack_type_color(atk_type)
		var type_tag := "SUPPORT" if atk_type == CombatEnums.AttackType.NONE else CombatEnums.attack_type_name(atk_type).to_upper()

		_tactical_dim_rect.visible = true
		_skill_info_panel.visible = true
		_skill_info_title.text = card.skill_data.display_name
		_skill_info_meta.text = "%s  •  %s  •  Cost %d" % [card.unit_data.display_name, type_tag, int(card.skill_data.cost)]
		_skill_info_desc.text = card.skill_data.description
		_skill_info_icon_lbl.text = card.unit_data.display_name.left(2).to_upper()

		var i_st := _skill_info_icon.get_theme_stylebox("panel") as StyleBoxFlat
		if i_st != null:
			i_st.bg_color = card.unit_data.primary_color
			i_st.border_color = card.unit_data.secondary_color

		var p_st := _skill_info_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if p_st != null:
			p_st.border_color = type_col

		set_aiming_status("Left-Click to Cast  |  Right-Click / ESC to Cancel", true)

func _on_damage_applied(_source: Node, target: Node, final_dmg: float, absorbed: float, type_mult: float, _atk_type: CombatEnums.AttackType, is_skill: bool) -> void:
	if not (target is Node2D):
		return
	var pos: Vector2 = (target as Node2D).global_position + Vector2(randf_range(-18.0, 18.0), -82.0)
	if absorbed > 0.0 and final_dmg <= 0.01:
		_spawn_floating_text(pos, "BLOCK %d" % int(round(absorbed)), Color("#E89BC1"), 16)
		return
	var txt := "%d" % int(round(final_dmg))
	var col := Color("#F8F8F5")
	if type_mult >= 1.25:
		txt += " WEAK!"
		col = Color("#FFB84D")
	elif type_mult <= 0.75:
		txt += " RES"
		col = Color("#9EA6C7")
	_spawn_floating_text(pos, txt, col, 20 if is_skill else 15)

func _on_heal_applied(_source: Node, target: Node, amount: float) -> void:
	if target is Node2D:
		_spawn_floating_text((target as Node2D).global_position + Vector2(0.0, -88.0), "+%d" % int(round(amount)), Color("#79BCE0"), 19)

func _on_shield_applied(_source: Node, target: Node, amount: float, _dur: float, _sid: String) -> void:
	if target is Node2D:
		_spawn_floating_text((target as Node2D).global_position + Vector2(0.0, -94.0), "SHIELD +%d" % int(round(amount)), Color("#D979A5"), 18)

func _on_skill_scene_started(caster: Node, skill: SkillData, _duration: float) -> void:
	if caster == null or skill == null or caster.unit_data == null:
		return
	var u: UnitData = caster.unit_data
	var is_sup: bool = (u.unit_type == CombatEnums.UnitType.SUPPORT)
	var prefix := "SUPPORT EX SKILL" if is_sup else "EX SKILL"

	_skill_scene_sub_lbl.text = "%s  •  %s" % [prefix, u.display_name.to_upper()]
	_skill_scene_name_lbl.text = skill.display_name.to_upper()
	_skill_scene_kanji.text = u.japanese_name if not u.japanese_name.is_empty() else u.display_name.left(2).to_upper()
	_skill_scene_role_lbl.text = "%s • %s" % [CombatEnums.unit_class_name(u.unit_class).to_upper(), CombatEnums.rarity_name(u.rarity)]

	var strip_st := _skill_scene_strip.get_theme_stylebox("panel") as StyleBoxFlat
	if strip_st != null:
		strip_st.bg_color = Color(u.primary_color.r * 0.35, u.primary_color.g * 0.35, u.primary_color.b * 0.35, 0.94)
		strip_st.border_color = u.primary_color

	var port_st := _skill_scene_portrait.get_theme_stylebox("panel") as StyleBoxFlat
	if port_st != null:
		port_st.bg_color = u.primary_color
		port_st.border_color = u.secondary_color

	# Show T03-06 EX Skill Artwork (16:9) first, else built-in ex_cutin_texture_path, else clean Placeholder!
	var has_cutin_art := false
	var custom_ex_tex: Texture2D = artwork_manager.get_slot_texture(u.unit_id, "ex_skill_artwork", u.get_asset_character_id()) if artwork_manager != null else null
	if custom_ex_tex != null:
		_skill_scene_art.texture = custom_ex_tex
		_skill_scene_art.visible = true
		_skill_scene_portrait.visible = false
		_skill_scene_strip.anchor_left = 0.24
		_skill_scene_strip.anchor_top = 0.20
		_skill_scene_strip.anchor_bottom = 0.44
		has_cutin_art = true
	elif not u.ex_cutin_texture_path.is_empty() and ResourceLoader.exists(u.ex_cutin_texture_path):
		var tex := ResourceLoader.load(u.ex_cutin_texture_path) as Texture2D
		if tex != null:
			_skill_scene_art.texture = tex
			_skill_scene_art.visible = true
			_skill_scene_portrait.visible = false
			_skill_scene_strip.anchor_left = 0.24
			_skill_scene_strip.anchor_top = 0.20
			_skill_scene_strip.anchor_bottom = 0.44
			has_cutin_art = true

	if not has_cutin_art:
		_skill_scene_art.visible = false
		_skill_scene_portrait.visible = true
		_skill_scene_strip.anchor_left = 0.0
		_skill_scene_strip.anchor_top = 0.34
		_skill_scene_strip.anchor_bottom = 0.62

	_skill_scene_overlay.modulate.a = 1.0
	_skill_scene_overlay.visible = true

func _on_skill_scene_updated(progress: float) -> void:
	if not _skill_scene_overlay.visible:
		return
	# Crisp slide-in on the hero cut-in art + fade-in (0..0.15) and fade-out (0.82..1.0)
	if _skill_scene_art.visible:
		var slide_t := clampf(progress / 0.22, 0.0, 1.0)
		var ease_out := 1.0 - pow(1.0 - slide_t, 3.0)
		_skill_scene_art.offset_left = lerpf(-160.0, 12.0, ease_out)
	if progress < 0.15:
		_skill_scene_overlay.modulate.a = clampf(progress / 0.15, 0.0, 1.0)
	elif progress > 0.82:
		_skill_scene_overlay.modulate.a = clampf((1.0 - progress) / 0.18, 0.0, 1.0)
	else:
		_skill_scene_overlay.modulate.a = 1.0

func _on_skill_scene_ended(_caster: Node, _skill: SkillData) -> void:
	_skill_scene_overlay.visible = false
	_skill_scene_overlay.modulate.a = 1.0

func _on_toggle_skill_scene() -> void:
	battle_manager.config.enable_ex_skill_scene = not battle_manager.config.enable_ex_skill_scene
	_scene_toggle_btn.text = "EX Scene: ON" if battle_manager.config.enable_ex_skill_scene else "EX Scene: OFF"

func _on_skill_cast(caster: Node, skill: SkillData, _tpos: Vector2, _tunit: Node) -> void:
	if caster == null or skill == null:
		return
	var is_enemy: bool = (caster.faction == CombatEnums.Faction.ENEMY)
	var prefix := "[ENEMY AI] " if is_enemy else ""
	_cutin_label.text = "%s%s — %s!" % [prefix, caster.unit_data.display_name.to_upper(), skill.display_name]
	var st := _cutin_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if st != null:
		var col: Color = Color("#B5384E") if is_enemy else caster.unit_data.primary_color
		st.bg_color = Color(col.r, col.g, col.b, 0.92)
	_cutin_panel.visible = true
	_cutin_timer = 1.35

func _on_battle_ended(victory: bool, reason: String) -> void:
	_result_overlay.visible = true
	_result_title.text = "VICTORY" if victory else "DEFEAT"
	_result_title.add_theme_color_override("font_color", Color("#25966B") if victory else Color("#E05A5A"))
	var clear_s: float = battle_manager.battle_timer.elapsed if (battle_manager != null and battle_manager.battle_timer != null) else 0.0
	var lines: Array[String] = [reason]
	if battle_manager != null and battle_manager.stats_tracker != null:
		var st: CombatStatsTracker = battle_manager.stats_tracker
		var alive_p: int = battle_manager._count_alive_combat_units(CombatEnums.Faction.PLAYER)
		var total_p: int = battle_manager.player_combat_units.size()
		lines.append("Clear Time: %.2fs  |  Enemies Defeated: %d  |  Surviving Party: %d / %d" % [clear_s, st.total_enemies_defeated, alive_p, total_p])
		lines.append("Total Damage: %.0f  (Normal: %.0f  |  EX: %.0f)" % [st.total_player_damage, st.normal_attack_damage, st.ex_skill_damage])
		var brk := st.get_sorted_character_breakdown()
		if not brk.is_empty():
			var c_parts: Array[String] = []
			for row in brk:
				c_parts.append("%s: %.0f" % [str(row["name"]), float(row["total"])])
			lines.append("Damage / Char: " + "  •  ".join(c_parts))
		if battle_manager.pve_controller != null and battle_manager.pve_controller.active:
			var scfg: Dictionary = battle_manager.pve_controller.stage_config
			var stype: int = int(scfg.get("stage_type", 0))
			if stype == int(CombatEnums.StageType.EXP_FARM):
				var exp_r := CombatStatsTracker.compute_exp_reward_preview(scfg, victory, st.total_enemies_defeated)
				lines.append("EXP Reward Preview: +%d EXP  (Clear +%d + %d Slimes × %d)" % [
					int(exp_r["total_exp"]), int(exp_r["clear_bonus"]), st.total_enemies_defeated, int(exp_r["exp_per_enemy"])
				])
			elif stype == int(CombatEnums.StageType.MONEY_FARM):
				var t_limit: float = battle_manager.battle_timer.duration if battle_manager.battle_timer != null else 60.0
				var dps: float = st.get_average_dps(maxf(0.1, clear_s))
				var mon_r := CombatStatsTracker.compute_money_reward_preview(scfg, st.total_player_damage)
				lines.append("Rating: %s  [%s]  |  Time Limit: %.0fs  |  Average DPS: %.1f / s" % [
					str(mon_r["star_text"]), str(mon_r["tier_name"]).to_upper(), t_limit, dps
				])
				lines.append("Highest Single Hit: %.0f (%s)" % [
					st.highest_single_damage, st.highest_single_source if not st.highest_single_source.is_empty() else "-"
				])
				if not st.skill_timeline.is_empty():
					var tl_parts: Array[String] = []
					for ev in st.skill_timeline.slice(0, 6):
						tl_parts.append("%.1fs %s:%s" % [float(ev["time"]), str(ev["unit_name"]), str(ev["skill_name"])])
					if st.skill_timeline.size() > 6:
						tl_parts.append("(+%d more)" % (st.skill_timeline.size() - 6))
					lines.append("Skill Timeline: " + " → ".join(tl_parts))
				lines.append("Tier: [%s]  |  Money Reward Preview: +%d Gold  (Base %d + Dmg %d + Tier %d)" % [
					str(mon_r["tier_name"]).to_upper(), int(mon_r["total_money"]), int(mon_r["base_money"]), int(mon_r["damage_bonus"]), int(mon_r["tier_bonus"])
				])
			else:
				var st_stars: int = CombatStatsTracker.compute_stage_stars(victory, alive_p, total_p)
				lines.append("Stage Rating: %s (%d/3 Stars)" % [CombatStatsTracker.format_stars(st_stars), st_stars])
	else:
		lines.append("Stage Clear Time: %.2fs" % clear_s)
	_result_reason.text = "\n".join(lines)

func _build_pve_wave_hud() -> void:
	# Compact Sub-bar below Top Bar: Wave X/Y + Remaining Enemies + Clear Time + Dev Test Debug Toggles
	_wave_hud_panel = PanelContainer.new()
	_wave_hud_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_wave_hud_panel.offset_top = 54
	_wave_hud_panel.offset_bottom = 86
	var wst := StyleBoxFlat.new()
	wst.bg_color = Color(0.10, 0.09, 0.15, 0.78)
	wst.set_content_margin_all(4)
	_wave_hud_panel.add_theme_stylebox_override("panel", wst)
	add_child(_wave_hud_panel)

	var wh := HBoxContainer.new()
	wh.add_theme_constant_override("separation", 10)
	_wave_hud_panel.add_child(wh)

	_wave_status_lbl = Label.new()
	_wave_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wave_status_lbl.add_theme_font_size_override("font_size", 12)
	_wave_status_lbl.add_theme_color_override("font_color", Color("#C9F2E3"))
	wh.add_child(_wave_status_lbl)

	_dbg_spawn_btn = Button.new(); _dbg_spawn_btn.text = "Show Spawns: OFF"; _dbg_spawn_btn.custom_minimum_size = Vector2(124, 24); _dbg_spawn_btn.add_theme_font_size_override("font_size", 10)
	_dbg_spawn_btn.pressed.connect(func():
		if _pve_debug_overlay != null:
			_pve_debug_overlay.show_spawn_positions = not _pve_debug_overlay.show_spawn_positions
			_dbg_spawn_btn.text = "Show Spawns: ON" if _pve_debug_overlay.show_spawn_positions else "Show Spawns: OFF"
	); wh.add_child(_dbg_spawn_btn)

	_dbg_col_btn = Button.new(); _dbg_col_btn.text = "Show Collision: OFF"; _dbg_col_btn.custom_minimum_size = Vector2(126, 24); _dbg_col_btn.add_theme_font_size_override("font_size", 10)
	_dbg_col_btn.pressed.connect(func():
		if _pve_debug_overlay != null:
			_pve_debug_overlay.show_enemy_collision = not _pve_debug_overlay.show_enemy_collision
			_dbg_col_btn.text = "Show Collision: ON" if _pve_debug_overlay.show_enemy_collision else "Show Collision: OFF"
	); wh.add_child(_dbg_col_btn)

	_dbg_stats_btn = Button.new(); _dbg_stats_btn.text = "Enemy Stats: OFF"; _dbg_stats_btn.custom_minimum_size = Vector2(114, 24); _dbg_stats_btn.add_theme_font_size_override("font_size", 10)
	_dbg_stats_btn.pressed.connect(func():
		_show_enemy_stats_debug = not _show_enemy_stats_debug
		if _pve_debug_overlay != null:
			_pve_debug_overlay.show_enemy_stats = _show_enemy_stats_debug
		_dbg_stats_btn.text = "Enemy Stats: ON" if _show_enemy_stats_debug else "Enemy Stats: OFF"
	); wh.add_child(_dbg_stats_btn)

	# Large Top-Center Boss Multi-Bar HP HUD (x5 Stacked Colored Bars / x∞ Golden Slime Damage Gauge)
	_boss_hp_panel = PanelContainer.new()
	_boss_hp_panel.anchor_left = 0.21
	_boss_hp_panel.anchor_right = 0.79
	_boss_hp_panel.offset_top = 92
	_boss_hp_panel.offset_bottom = 148
	_boss_hp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_panel.visible = false
	var bhst := StyleBoxFlat.new()
	bhst.bg_color = Color(0.11, 0.08, 0.16, 0.92)
	bhst.set_border_width_all(2)
	bhst.border_color = Color("#F2C94C")
	bhst.set_corner_radius_all(8)
	bhst.set_content_margin_all(7)
	_boss_hp_panel.add_theme_stylebox_override("panel", bhst)
	add_child(_boss_hp_panel)

	var bhv := VBoxContainer.new()
	bhv.add_theme_constant_override("separation", 4)
	bhv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_panel.add_child(bhv)

	var bh_top := HBoxContainer.new()
	bh_top.add_theme_constant_override("separation", 8)
	bh_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bhv.add_child(bh_top)

	_boss_hp_name_lbl = Label.new()
	_boss_hp_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_hp_name_lbl.add_theme_font_size_override("font_size", 14)
	_boss_hp_name_lbl.add_theme_color_override("font_color", Color("#FFF3C4"))
	_boss_hp_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bh_top.add_child(_boss_hp_name_lbl)

	_boss_hp_val_lbl = Label.new()
	_boss_hp_val_lbl.add_theme_font_size_override("font_size", 12)
	_boss_hp_val_lbl.add_theme_color_override("font_color", Color("#E6E2F0"))
	_boss_hp_val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bh_top.add_child(_boss_hp_val_lbl)

	_boss_hp_count_lbl = Label.new()
	_boss_hp_count_lbl.add_theme_font_size_override("font_size", 15)
	_boss_hp_count_lbl.add_theme_color_override("font_color", Color("#FFD166"))
	_boss_hp_count_lbl.add_theme_color_override("font_outline_color", Color("#1C1524"))
	_boss_hp_count_lbl.add_theme_constant_override("outline_size", 3)
	_boss_hp_count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bh_top.add_child(_boss_hp_count_lbl)

	# Layered Multi-Bar Track (Background -> Next Bar Color -> Active Bar Color -> Shield -> 5-Segment Dividers -> Centered HP Number)
	_boss_hp_bar_bg = Control.new()
	_boss_hp_bar_bg.custom_minimum_size = Vector2(0, 22)
	_boss_hp_bar_bg.clip_contents = true
	_boss_hp_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bhv.add_child(_boss_hp_bar_bg)

	var track_bg := ColorRect.new()
	track_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	track_bg.color = Color(0.06, 0.05, 0.09, 0.96)
	track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_bar_bg.add_child(track_bg)

	_boss_hp_bar_next = ColorRect.new()
	_boss_hp_bar_next.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_hp_bar_next.color = Color(0.0, 0.0, 0.0, 0.0)
	_boss_hp_bar_next.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_bar_bg.add_child(_boss_hp_bar_next)

	_boss_hp_bar_cur = ColorRect.new()
	_boss_hp_bar_cur.anchor_left = 0.0
	_boss_hp_bar_cur.anchor_top = 0.0
	_boss_hp_bar_cur.anchor_bottom = 1.0
	_boss_hp_bar_cur.anchor_right = 1.0
	_boss_hp_bar_cur.color = Color("#E0475B")
	_boss_hp_bar_cur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_bar_bg.add_child(_boss_hp_bar_cur)

	_boss_hp_bar_shield = ColorRect.new()
	_boss_hp_bar_shield.anchor_left = 0.0
	_boss_hp_bar_shield.anchor_top = 0.0
	_boss_hp_bar_shield.anchor_bottom = 0.35
	_boss_hp_bar_shield.anchor_right = 0.0
	_boss_hp_bar_shield.color = Color("#F288BA")
	_boss_hp_bar_shield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_bar_bg.add_child(_boss_hp_bar_shield)

	_boss_hp_ticks = _BossBarTickOverlay.new()
	_boss_hp_ticks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_hp_ticks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_bar_bg.add_child(_boss_hp_ticks)

	_boss_hp_center_lbl = Label.new()
	_boss_hp_center_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_hp_center_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_hp_center_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_boss_hp_center_lbl.add_theme_font_size_override("font_size", 13)
	_boss_hp_center_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	_boss_hp_center_lbl.add_theme_color_override("font_outline_color", Color("#120E1A"))
	_boss_hp_center_lbl.add_theme_constant_override("outline_size", 4)
	_boss_hp_center_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_bar_bg.add_child(_boss_hp_center_lbl)

	# Wave Transition Indicator Banner (positioned cleanly below Boss Bar)
	_wave_banner_panel = PanelContainer.new()
	_wave_banner_panel.anchor_left = 0.28
	_wave_banner_panel.anchor_right = 0.72
	_wave_banner_panel.offset_top = 154
	_wave_banner_panel.offset_bottom = 196
	_wave_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_banner_panel.visible = false
	var bst := StyleBoxFlat.new()
	bst.bg_color = Color(0.16, 0.22, 0.32, 0.92)
	bst.set_border_width_all(2)
	bst.border_color = Color("#58D1A3")
	bst.set_corner_radius_all(8)
	bst.set_content_margin_all(6)
	_wave_banner_panel.add_theme_stylebox_override("panel", bst)
	add_child(_wave_banner_panel)

	_wave_banner_lbl = Label.new()
	_wave_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_banner_lbl.add_theme_font_size_override("font_size", 16)
	_wave_banner_lbl.add_theme_color_override("font_color", Color("#F8F8F5"))
	_wave_banner_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_banner_panel.add_child(_wave_banner_lbl)

	# T03-01 Boss Telegraph Warning Bar
	_boss_cast_panel = PanelContainer.new()
	_boss_cast_panel.anchor_left = 0.28
	_boss_cast_panel.anchor_right = 0.72
	_boss_cast_panel.offset_top = 154
	_boss_cast_panel.offset_bottom = 202
	_boss_cast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_cast_panel.visible = false
	var bcst := StyleBoxFlat.new()
	bcst.bg_color = Color(0.24, 0.08, 0.11, 0.94)
	bcst.set_border_width_all(2)
	bcst.border_color = Color("#FF595E")
	bcst.set_corner_radius_all(8)
	bcst.set_content_margin_all(6)
	_boss_cast_panel.add_theme_stylebox_override("panel", bcst)
	add_child(_boss_cast_panel)

	var bcv := VBoxContainer.new(); bcv.add_theme_constant_override("separation", 3); bcv.mouse_filter = Control.MOUSE_FILTER_IGNORE; _boss_cast_panel.add_child(bcv)
	_boss_cast_lbl = Label.new()
	_boss_cast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_cast_lbl.add_theme_font_size_override("font_size", 13)
	_boss_cast_lbl.add_theme_color_override("font_color", Color("#FFD166"))
	_boss_cast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bcv.add_child(_boss_cast_lbl)
	_boss_cast_bar = ProgressBar.new()
	_boss_cast_bar.max_value = 1.0
	_boss_cast_bar.show_percentage = false
	_boss_cast_bar.custom_minimum_size = Vector2(0, 10)
	_boss_cast_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bcv.add_child(_boss_cast_bar)

func _on_boss_telegraph_started(boss: Node, telegraph: Dictionary) -> void:
	if _boss_cast_panel == null:
		return
	var bname: String = str(boss.unit_data.display_name) if (boss != null and "unit_data" in boss and boss.unit_data != null) else "BOSS"
	_boss_cast_lbl.text = "⚠ %s — %s" % [bname.to_upper(), str(telegraph.get("skill_name", "BOSS SKILL")).to_upper()]
	_boss_cast_bar.value = 0.0
	_boss_cast_panel.visible = true

func _on_boss_telegraph_updated(_boss: Node, telegraph: Dictionary) -> void:
	if _boss_cast_bar != null:
		_boss_cast_bar.value = clampf(float(telegraph.get("progress", 0.0)), 0.0, 1.0)

func _on_boss_skill_done(_boss: Node, _sk: BossSkillData, _hits: Array, _dmg: float) -> void:
	if _boss_cast_panel != null:
		_boss_cast_panel.visible = false

func _on_boss_skill_cancelled(_boss: Node, _sk: BossSkillData, _interrupted: bool) -> void:
	if _boss_cast_panel != null:
		_boss_cast_panel.visible = false

func _get_boss_bar_layer_color(layer_idx: int) -> Color:
	var palette: Array[Color] = [
		Color("#E0475B"), # x1 (Final bar — Crimson)
		Color("#ED8A3E"), # x2 (Orange)
		Color("#F2C94C"), # x3 (Gold)
		Color("#39B886"), # x4 (Emerald)
		Color("#7B6CF6"), # x5 (Violet)
		Color("#4BB6E8"), # x6+ (Sky Cyan)
	]
	return palette[posmod(layer_idx, palette.size())]

func _refresh_boss_big_hp_hud() -> void:
	if _boss_hp_panel == null or battle_manager == null:
		return
	var active_boss: CombatUnit = null
	for e in battle_manager.enemy_combat_units:
		if is_instance_valid(e) and e.is_alive() and e.unit_data != null:
			if e.unit_data.enemy_tier == CombatEnums.EnemyTier.BOSS or e.unit_data.unit_class == CombatEnums.UnitClass.BOSS:
				active_boss = e
				break
	if active_boss == null:
		_boss_hp_panel.visible = false
		return

	_boss_hp_panel.visible = true
	var u: UnitData = active_boss.unit_data
	var def_tag := CombatEnums.defense_type_name(u.defense_type).to_upper()
	_boss_hp_name_lbl.text = "♛ %s   [%s]" % [u.display_name.to_upper(), def_tag]

	if active_boss.behavior_hp_mode == "INFINITE":
		# Money Farm Infinite-HP Boss: show x∞ + 3-Star Milestone Rating (★/★★/★★★) + Looping Golden Damage Bar!
		var total_dmg: float = battle_manager.stats_tracker.total_player_damage if battle_manager.stats_tracker != null else 0.0
		var bar_step: float = 2000.0
		var bars_broken: int = int(floor(total_dmg / bar_step))
		var cur_fill: float = clampf(fmod(total_dmg, bar_step) / bar_step, 0.0, 1.0)
		var tier_txt := "BRONZE"
		var star_txt := "☆☆☆"
		var next_txt := ""
		if battle_manager.pve_controller != null and battle_manager.pve_controller.active:
			var mon := CombatStatsTracker.compute_money_reward_preview(battle_manager.pve_controller.stage_config, total_dmg)
			tier_txt = str(mon["tier_name"]).to_upper()
			star_txt = str(mon["star_text"])
			var next_d: float = float(mon.get("next_star_damage", -1.0))
			next_txt = "  •  NEXT ★: %s" % _fmt_int(next_d) if next_d > 0.0 else "  •  MAX 3★!"
		_boss_hp_count_lbl.text = "%s  ×∞ (BREAK ×%d)" % [star_txt, bars_broken]
		_boss_hp_val_lbl.text = "DMG: %s  •  TIER: [%s]%s" % [_fmt_int(total_dmg), tier_txt, next_txt]
		if _boss_hp_center_lbl != null:
			_boss_hp_center_lbl.text = "HP: ∞   |   TOTAL DMG: %s" % _fmt_int(total_dmg)
		_boss_hp_bar_next.color = _get_boss_bar_layer_color(bars_broken).darkened(0.45)
		_boss_hp_bar_cur.color = _get_boss_bar_layer_color(bars_broken + 1)
		_boss_hp_bar_cur.anchor_right = cur_fill
		_boss_hp_bar_shield.anchor_right = 0.0
		return

	# Standard Multi-Bar Boss (e.g. x5 stacked HP bars) with bold formatted HP numbers directly ON the bar!
	var total_bars: int = maxi(1, u.boss_hp_bars)
	var hp_per_bar: float = maxf(1.0, active_boss.max_hp / float(total_bars))
	var cur_hp: float = clampf(active_boss.current_hp, 0.0, active_boss.max_hp)
	var bars_left: int = clampi(int(ceil(cur_hp / hp_per_bar)), 1, total_bars)
	var cur_bar_hp: float = cur_hp - float(bars_left - 1) * hp_per_bar
	var fill_ratio: float = clampf(cur_bar_hp / hp_per_bar, 0.0, 1.0)

	_boss_hp_count_lbl.text = "×%d" % bars_left
	_boss_hp_val_lbl.text = "%s / %s  (%.0f%%)" % [_fmt_int(cur_hp), _fmt_int(active_boss.max_hp), (cur_hp / maxf(1.0, active_boss.max_hp)) * 100.0]
	if _boss_hp_center_lbl != null:
		_boss_hp_center_lbl.text = "%s / %s" % [_fmt_int(cur_hp), _fmt_int(active_boss.max_hp)]
	_boss_hp_bar_cur.color = _get_boss_bar_layer_color(bars_left - 1)
	_boss_hp_bar_next.color = _get_boss_bar_layer_color(bars_left - 2) if bars_left > 1 else Color(0.06, 0.05, 0.09, 0.0)
	_boss_hp_bar_cur.anchor_right = fill_ratio

	var sh: float = active_boss.shield_manager.get_total_shield() if active_boss.shield_manager != null else 0.0
	_boss_hp_bar_shield.anchor_right = clampf(sh / hp_per_bar, 0.0, 1.0)

static func _fmt_int(val: float) -> String:
	var n: int = int(round(maxf(0.0, val)))
	var s: String = str(n)
	var out: String = ""
	var cnt: int = 0
	for i in range(s.length() - 1, -1, -1):
		if cnt > 0 and cnt % 3 == 0:
			out = "," + out
		out = s[i] + out
		cnt += 1
	return out

class _BossBarTickOverlay extends Control:
	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= 4.0 or h <= 2.0:
			return
		# Draw crisp 5-segment dividers + subtle top sheen
		draw_rect(Rect2(0, 0, w, h * 0.28), Color(1.0, 1.0, 1.0, 0.14), true)
		for i in range(1, 5):
			var x: float = w * float(i) / 5.0
			draw_line(Vector2(x, 0.0), Vector2(x, h), Color(0.05, 0.04, 0.08, 0.65), 1.5)
		draw_rect(Rect2(0, 0, w, h), Color(0.95, 0.85, 0.45, 0.55), false, 1.5)

func _on_pve_stage_started(stage_name: String, total_waves: int, single_wave_mode: bool) -> void:
	var suffix := " [Wave Debug]" if single_wave_mode else (" (%d Waves)" % total_waves)
	_stage_label.text = "PvE — %s%s" % [stage_name, suffix]

func _on_wave_started(wave_num: int, total_waves: int, wave_name: String, enemy_count: int) -> void:
	if _wave_banner_panel != null:
		_wave_banner_lbl.text = "WAVE %d / %d — %s (%d Enemies)" % [wave_num, total_waves, wave_name.to_upper(), enemy_count]
		_wave_banner_panel.visible = true
		_wave_banner_timer = 1.6

func _on_wave_transition_started(next_wave_num: int, total_waves: int, next_wave_name: String, delay_sec: float) -> void:
	if _wave_banner_panel != null:
		_wave_banner_lbl.text = "WAVE CLEARED!  NEXT: WAVE %d / %d — %s (%.1fs)" % [next_wave_num, total_waves, next_wave_name.to_upper(), delay_sec]
		_wave_banner_panel.visible = true
		_wave_banner_timer = maxf(1.2, delay_sec)

func _on_pause_pressed() -> void:
	battle_manager.toggle_pause()
	_pause_btn.text = "Resume" if battle_manager.battle_state == CombatEnums.BattleState.PAUSED else "Pause"

func _on_speed_pressed() -> void:
	_speed_is_2x = not _speed_is_2x
	battle_manager.set_battle_speed(2.0 if _speed_is_2x else 1.0)
	_speed_btn.text = "Speed x2" if _speed_is_2x else "Speed x1"

func _spawn_floating_text(world_pos: Vector2, text: String, color: Color, font_size: int) -> void:
	if battlefield == null:
		return
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floating_layer.add_child(lbl)
	lbl.position = battlefield.world_to_screen(world_pos) - Vector2(30, 10)
	_floating_numbers.append({ "label": lbl, "elapsed": 0.0, "duration": 0.95 })
