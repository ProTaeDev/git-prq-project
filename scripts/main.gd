extends Node
## Main Entry Point for Party Re:Quest (PRQ) — 2D Tactical Semi-Auto Combat Prototype.
## Connects GameDataRegistry, PartySetupManager, Battlefield2D, BattleManager,
## SkillTargetingVisuals, VFXController, PreBattleUI, and BattleUI.

var registry: GameDataRegistry
var party_setup: PartySetupManager
var enemy_preset_manager: EnemyPresetManager
var character_config_manager: CharacterConfigManager
var character_artwork_manager: CharacterArtworkManager
var enemy_config_manager: EnemyConfigManager
var enemy_set_manager: EnemySetManager
var stage_config_manager: StageConfigManager
var battlefield: Battlefield2D
var battle_manager: BattleManager
var targeting_visuals: SkillTargetingVisuals
var boss_telegraph_overlay: BossTelegraphOverlay
var pve_debug_overlay: PveDebugOverlay
var vfx_controller: VFXController
var bgm_controller: BGMController
var pre_battle_ui: PreBattleUI
var battle_ui: BattleUI

var _current_stage: StageData
var _active_pve_stage_dict: Dictionary = {}
var _active_pve_single_wave: int = -1
var _active_test_enemy_set_dict: Dictionary = {}
var _last_cursor_world: Vector2 = Vector2.ZERO
var _last_hovered_unit: CombatUnit = null

func _ready() -> void:
	registry = GameDataRegistry.new()
	registry.initialize()

	character_config_manager = CharacterConfigManager.new()
	character_config_manager.load_all_into_registry(registry)

	character_artwork_manager = CharacterArtworkManager.new()
	character_artwork_manager.load_manifest()

	enemy_config_manager = EnemyConfigManager.new()
	enemy_config_manager.load_all_into_registry(registry)

	enemy_set_manager = EnemySetManager.new()
	enemy_set_manager.load_all()

	stage_config_manager = StageConfigManager.new()
	stage_config_manager.load_all()

	party_setup = PartySetupManager.new(registry.config)
	enemy_preset_manager = EnemyPresetManager.new()

	battlefield = Battlefield2D.new()
	battlefield.name = "Battlefield2D"
	add_child(battlefield)
	battlefield.setup(registry.config)

	targeting_visuals = SkillTargetingVisuals.new()
	targeting_visuals.name = "SkillTargetingVisuals"
	battlefield.add_child(targeting_visuals)
	targeting_visuals.setup(registry.config)

	boss_telegraph_overlay = BossTelegraphOverlay.new()
	boss_telegraph_overlay.name = "BossTelegraphOverlay"
	battlefield.add_child(boss_telegraph_overlay)
	boss_telegraph_overlay.setup(registry.config)

	vfx_controller = VFXController.new()
	vfx_controller.name = "VFXController"
	add_child(vfx_controller)
	vfx_controller.setup(battlefield, registry.config)

	bgm_controller = BGMController.new()
	bgm_controller.name = "BGMController"
	add_child(bgm_controller)
	bgm_controller.setup()

	battle_manager = BattleManager.new()
	battle_manager.name = "BattleManager"
	add_child(battle_manager)
	battle_manager.setup(registry.config, registry.damage_matrix, party_setup, battlefield.units_container)
	battle_manager.skill_selection_changed.connect(_on_skill_selection_changed)
	CombatEvents.battle_state_changed.connect(_on_battle_state_changed)

	pve_debug_overlay = PveDebugOverlay.new()
	pve_debug_overlay.name = "PveDebugOverlay"
	battlefield.add_child(pve_debug_overlay)
	pve_debug_overlay.setup(battle_manager, registry.config)

	var ui_layer := CanvasLayer.new()
	ui_layer.name = "UILayer"
	add_child(ui_layer)

	battle_ui = BattleUI.new()
	battle_ui.name = "BattleUI"
	ui_layer.add_child(battle_ui)
	battle_ui.setup(battle_manager, battlefield)
	battle_ui.set_artwork_manager(character_artwork_manager)
	battle_ui.set_pve_debug_overlay(pve_debug_overlay)
	battle_ui.visible = false
	battle_ui.retry_requested.connect(_on_retry_battle)
	battle_ui.return_to_party_requested.connect(_on_return_to_party)
	battle_ui.respawn_enemies_requested.connect(_on_respawn_enemies)
	battle_ui.bgm_seek_end_requested.connect(_on_bgm_seek_near_end)

	pre_battle_ui = PreBattleUI.new()
	pre_battle_ui.name = "PreBattleUI"
	ui_layer.add_child(pre_battle_ui)
	pre_battle_ui.stage_changed.connect(_on_stage_selected)
	pre_battle_ui.start_battle_requested.connect(_on_start_battle)
	pre_battle_ui.test_enemy_set_requested.connect(_on_test_enemy_set)
	pre_battle_ui.play_pve_stage_requested.connect(_on_play_pve_stage)
	pre_battle_ui.setup(registry.config, party_setup, registry.wildflowers, registry.stages, registry, enemy_preset_manager, character_config_manager, enemy_config_manager, enemy_set_manager, stage_config_manager, character_artwork_manager)

func _on_stage_selected(stage: StageData) -> void:
	_current_stage = stage
	party_setup.pvp_mode = false
	party_setup.enemy_ai_profile = "UNIVERSAL"
	party_setup.active_enemy_preset_id = ""
	party_setup.active_enemy_preset_name = ""
	var enemies: Array[UnitData] = []
	for uid in stage.enemy_unit_ids:
		if registry.enemies_by_id.has(uid):
			enemies.append(registry.clone_as_enemy(registry.enemies_by_id[uid]))
	party_setup.set_enemies(enemies)

	# Auto-populate suggested player party in ordered Slot 1 -> Slot 4 order
	party_setup.clear_player()
	for uid in stage.default_combat_ids:
		if registry.wildflowers_by_id.has(uid):
			party_setup.add_player_unit(registry.wildflowers_by_id[uid])
	for uid in stage.default_support_ids:
		if registry.wildflowers_by_id.has(uid):
			party_setup.add_player_unit(registry.wildflowers_by_id[uid])

	pre_battle_ui.refresh_view()

func _on_start_battle(stage: StageData, _game_mode: CombatEnums.GameMode) -> void:
	_current_stage = stage
	_active_pve_stage_dict.clear()
	_active_pve_single_wave = -1
	_active_test_enemy_set_dict.clear()
	battle_manager.clear_enemy_set_override()
	battlefield.reset_world_bounds()
	vfx_controller.clear_all()
	targeting_visuals.hide_all()
	pre_battle_ui.visible = false
	battle_ui.show_for_battle(stage)
	battle_manager.start_battle(stage)

func _on_test_enemy_set(set_dict: Dictionary) -> void:
	_active_pve_stage_dict.clear()
	_active_pve_single_wave = -1
	_active_test_enemy_set_dict = set_dict.duplicate(true)
	if party_setup.get_player_combat_count() <= 0:
		for uid in ["nazuna", "kanna", "hitomi"]:
			if registry.wildflowers_by_id.has(uid):
				party_setup.add_player_unit(registry.wildflowers_by_id[uid])
	vfx_controller.clear_all()
	targeting_visuals.hide_all()
	pre_battle_ui.visible = false
	var res := battle_manager.start_enemy_set_battle(set_dict, enemy_set_manager, registry, _current_stage)
	if bool(res.get("ok", false)):
		battle_ui.show_for_battle(_current_stage)
		battle_ui._stage_label.text = "Enemy Set Test — %s (%d)" % [str(set_dict.get("display_name", "Set")), int(res.get("spawned", 0))]
	else:
		pre_battle_ui.visible = true

func _on_play_pve_stage(stage_dict: Dictionary, single_wave_index: int = -1) -> void:
	_active_test_enemy_set_dict.clear()
	_active_pve_stage_dict = stage_dict.duplicate(true)
	_active_pve_single_wave = single_wave_index
	if party_setup.get_player_combat_count() <= 0:
		for uid in ["nadeshiko", "nazuna", "kanna", "sumire", "hitomi"]:
			if registry.wildflowers_by_id.has(uid):
				party_setup.add_player_unit(registry.wildflowers_by_id[uid])
	vfx_controller.clear_all()
	targeting_visuals.hide_all()
	pre_battle_ui.visible = false
	battle_ui.show_for_battle(null)
	var res := battle_manager.start_pve_stage_battle(stage_dict, enemy_set_manager, registry, single_wave_index)
	if not bool(res.get("ok", false)):
		battle_ui.visible = false
		pre_battle_ui.visible = true
		battlefield.reset_world_bounds()
	else:
		var layout: Dictionary = res.get("layout", {})
		var wmin: float = float(layout.get("world_min_x", -540.0))
		var wmax: float = float(layout.get("world_max_x", 540.0))
		var snap_x: float = (wmin + 576.0) if (wmax - wmin) > 1120.0 else ((wmin + wmax) * 0.5)
		if single_wave_index >= 0 and battle_manager.pve_controller != null:
			var blk := battle_manager.pve_controller.get_active_block()
			if not blk.is_empty():
				snap_x = float(blk["start_x"]) + 520.0
		battlefield.set_continuous_world_bounds(wmin, wmax, battle_manager.player_combat_units, snap_x)

func _on_retry_battle() -> void:
	if not _active_pve_stage_dict.is_empty():
		_on_play_pve_stage(_active_pve_stage_dict, _active_pve_single_wave)
	elif not _active_test_enemy_set_dict.is_empty():
		_on_test_enemy_set(_active_test_enemy_set_dict)
	elif _current_stage != null:
		vfx_controller.clear_all()
		targeting_visuals.hide_all()
		battle_ui.show_for_battle(_current_stage)
		battle_manager.start_battle(_current_stage)

func _on_respawn_enemies() -> void:
	battle_manager.respawn_enemies()

func _on_bgm_seek_near_end() -> void:
	if bgm_controller != null:
		bgm_controller.seek_near_end(5.0)

func _on_return_to_party() -> void:
	vfx_controller.clear_all()
	targeting_visuals.hide_all()
	boss_telegraph_overlay.clear_all()
	battle_manager.clear_enemy_set_override()
	battlefield.reset_world_bounds()
	battle_manager.stop_to_pre_battle()
	battle_ui.visible = false
	pre_battle_ui.visible = true
	pre_battle_ui.refresh_view()

func _on_skill_selection_changed(selected_index: int, _card: SkillCardManager.CardEntry) -> void:
	battlefield.set_aiming_skill(selected_index >= 0)
	if selected_index < 0:
		targeting_visuals.hide_all()

func _on_battle_state_changed(new_state: CombatEnums.BattleState) -> void:
	battlefield.set_battle_phase(new_state)

func _process(_delta: float) -> void:
	if battle_manager.battle_state != CombatEnums.BattleState.RUNNING:
		return

	var card := battle_manager.get_selected_card()
	if card != null:
		var mouse_pos := get_viewport().get_mouse_position()
		_last_cursor_world = battlefield.screen_to_world(mouse_pos)
		_last_hovered_unit = battlefield.pick_unit_at_screen(mouse_pos, battle_manager.get_all_combat_units())
		var validation := battle_manager.preview_selected_skill(_last_cursor_world, _last_hovered_unit)
		targeting_visuals.update_preview(card.owner_unit, card.skill_data, validation)
		if validation.get("valid", false):
			battle_ui.set_aiming_status("Cast %s (%s) — Left-Click to Confirm | Right-Click/ESC to Cancel" % [card.skill_data.display_name, card.unit_data.display_name], true)
		else:
			battle_ui.set_aiming_status("Invalid Target: %s (Cost will NOT be consumed)" % validation.get("reason", "Out of range"), false)

func _unhandled_input(event: InputEvent) -> void:
	if battle_manager.battle_state != CombatEnums.BattleState.RUNNING and battle_manager.battle_state != CombatEnums.BattleState.PAUSED:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				battle_manager.select_skill_card(0)
			KEY_2:
				battle_manager.select_skill_card(1)
			KEY_3:
				battle_manager.select_skill_card(2)
			KEY_ESCAPE:
				battle_manager.cancel_skill_selection()
			KEY_SPACE:
				battle_manager.toggle_pause()
			KEY_R:
				battle_manager.respawn_enemies()

	if battle_manager.battle_state != CombatEnums.BattleState.RUNNING:
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if battle_manager.get_selected_card() != null:
				battle_manager.cancel_skill_selection()
				get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var mouse_pos: Vector2 = event.position
			_last_cursor_world = battlefield.screen_to_world(mouse_pos)
			_last_hovered_unit = battlefield.pick_unit_at_screen(mouse_pos, battle_manager.get_all_combat_units())

			if battle_manager.get_selected_card() != null:
				var res := battle_manager.confirm_selected_skill(_last_cursor_world, _last_hovered_unit)
				if res.get("executed", false):
					targeting_visuals.hide_all()
				else:
					battle_ui.set_aiming_status("Cannot cast: %s (Cost NOT spent)" % res.get("reason", "Invalid"), false)
				get_viewport().set_input_as_handled()
			elif _last_hovered_unit != null and _last_hovered_unit.faction == CombatEnums.Faction.ENEMY:
				if battle_manager.focus_target == _last_hovered_unit:
					battle_manager.set_focus_target(null)
				else:
					battle_manager.set_focus_target(_last_hovered_unit)
				get_viewport().set_input_as_handled()
