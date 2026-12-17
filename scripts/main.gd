extends Node
## Main Entry Point for Party Re:Quest (PRQ) — Combat Prototype 001.
## Connects GameDataRegistry, Battlefield3D, BattleManager, TargetingVisuals, VFXController, PreBattleUI, and BattleUI.

var registry: GameDataRegistry
var formation_manager: FormationManager
var battlefield: Battlefield3D
var battle_manager: BattleManager
var targeting_visuals: SkillTargetingVisuals
var vfx_controller: VFXController
var pre_battle_ui: PreBattleUI
var battle_ui: BattleUI
var camera_debug_panel: CameraDebugPanel

var _current_stage: StageData
var _last_cursor_world: Vector3 = Vector3.ZERO
var _last_hovered_unit: CombatUnit = null

func _ready() -> void:
	registry = GameDataRegistry.new()
	registry.initialize()

	formation_manager = FormationManager.new(registry.config)

	battlefield = Battlefield3D.new()
	battlefield.name = "Battlefield3D"
	add_child(battlefield)
	battlefield.setup(registry.config, formation_manager)

	targeting_visuals = SkillTargetingVisuals.new()
	targeting_visuals.name = "SkillTargetingVisuals"
	battlefield.add_child(targeting_visuals)
	targeting_visuals.setup(registry.config)

	vfx_controller = VFXController.new()
	vfx_controller.name = "VFXController"
	add_child(vfx_controller)
	vfx_controller.setup(battlefield, registry.config)

	battle_manager = BattleManager.new()
	battle_manager.name = "BattleManager"
	add_child(battle_manager)
	battle_manager.setup(registry.config, registry.damage_matrix, formation_manager, battlefield.units_container)
	battle_manager.skill_selection_changed.connect(_on_skill_selection_changed)
	battlefield.set_tracked_units_provider(battle_manager.get_all_combat_units)
	CombatEvents.battle_state_changed.connect(_on_battle_state_changed)

	var ui_layer := CanvasLayer.new()
	ui_layer.name = "UILayer"
	add_child(ui_layer)

	battle_ui = BattleUI.new()
	battle_ui.name = "BattleUI"
	ui_layer.add_child(battle_ui)
	battle_ui.setup(battle_manager, battlefield)
	battle_ui.visible = false
	battle_ui.retry_requested.connect(_on_retry_battle)
	battle_ui.return_to_formation_requested.connect(_on_return_to_formation)
	battle_ui.respawn_enemies_requested.connect(_on_respawn_enemies)
	battle_ui.camera_debug_toggled.connect(_on_toggle_camera_debug)

	pre_battle_ui = PreBattleUI.new()
	pre_battle_ui.name = "PreBattleUI"
	ui_layer.add_child(pre_battle_ui)
	pre_battle_ui.stage_changed.connect(_on_stage_selected)
	pre_battle_ui.start_battle_requested.connect(_on_start_battle)
	pre_battle_ui.setup(registry.config, formation_manager, registry.wildflowers, registry.stages)

	camera_debug_panel = CameraDebugPanel.new()
	camera_debug_panel.name = "CameraDebugPanel"
	ui_layer.add_child(camera_debug_panel)
	camera_debug_panel.setup(battlefield)

func _on_stage_selected(stage: StageData) -> void:
	_current_stage = stage
	formation_manager.clear_enemy()
	for p in stage.enemy_placements:
		var uid: String = p["unit_id"]
		var slot: Vector2i = p["slot"]
		if registry.enemies_by_id.has(uid):
			formation_manager.place_enemy_combat(registry.enemies_by_id[uid], slot)

	# Auto-populate suggested player party for quick testing
	formation_manager.clear_player()
	for uid in stage.default_player_ids:
		if not registry.wildflowers_by_id.has(uid):
			continue
		var u: UnitData = registry.wildflowers_by_id[uid]
		if u.unit_type == CombatEnums.UnitType.SUPPORT:
			formation_manager.add_player_support(u)
		elif stage.default_player_slots.has(uid):
			formation_manager.place_player_combat(u, stage.default_player_slots[uid])

	pre_battle_ui.refresh_view()

func _on_start_battle(stage: StageData, _game_mode: CombatEnums.GameMode) -> void:
	_current_stage = stage
	vfx_controller.clear_all()
	targeting_visuals.hide_all()
	pre_battle_ui.visible = false
	battlefield.set_formation_grid_visible(true, true)
	battle_ui.show_for_battle(stage)
	battle_manager.start_battle(stage)

func _on_retry_battle() -> void:
	if _current_stage != null:
		vfx_controller.clear_all()
		targeting_visuals.hide_all()
		battle_ui.show_for_battle(_current_stage)
		battle_manager.start_battle(_current_stage)

func _on_respawn_enemies() -> void:
	battle_manager.respawn_enemies()

func _on_return_to_formation() -> void:
	vfx_controller.clear_all()
	targeting_visuals.hide_all()
	battle_manager.stop_to_pre_battle()
	battle_ui.visible = false
	pre_battle_ui.visible = true
	battlefield.set_formation_grid_visible(true, true)
	pre_battle_ui.refresh_view()

func _on_skill_selection_changed(selected_index: int, _card: SkillCardManager.CardEntry) -> void:
	battlefield.set_aiming_skill(selected_index >= 0)
	if selected_index < 0:
		targeting_visuals.hide_all()

func _on_battle_state_changed(new_state: CombatEnums.BattleState) -> void:
	battlefield.set_battle_phase(new_state)

func _on_toggle_camera_debug() -> void:
	if camera_debug_panel != null:
		camera_debug_panel.toggle_panel()

func _process(_delta: float) -> void:
	if battle_manager.battle_state != CombatEnums.BattleState.RUNNING:
		return

	var card := battle_manager.get_selected_card()
	if card != null:
		var mouse_pos := get_viewport().get_mouse_position()
		var ground := battlefield.raycast_ground(mouse_pos)
		if ground["hit"]:
			_last_cursor_world = ground["position"]
		_last_hovered_unit = battlefield.raycast_unit(mouse_pos)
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
			KEY_C:
				_on_toggle_camera_debug()

	if battle_manager.battle_state != CombatEnums.BattleState.RUNNING:
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if battle_manager.get_selected_card() != null:
				battle_manager.cancel_skill_selection()
				get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var mouse_pos: Vector2 = event.position
			var ground := battlefield.raycast_ground(mouse_pos)
			if ground["hit"]:
				_last_cursor_world = ground["position"]
			_last_hovered_unit = battlefield.raycast_unit(mouse_pos)

			if battle_manager.get_selected_card() != null:
				var res := battle_manager.confirm_selected_skill(_last_cursor_world, _last_hovered_unit)
				if res.get("executed", false):
					targeting_visuals.hide_all()
				else:
					battle_ui.set_aiming_status("Cannot cast: %s (Cost NOT spent)" % res.get("reason", "Invalid"), false)
				get_viewport().set_input_as_handled()
			elif _last_hovered_unit != null and _last_hovered_unit.faction == CombatEnums.Faction.ENEMY:
				# Focus Target toggle on enemy click
				if battle_manager.focus_target == _last_hovered_unit:
					battle_manager.set_focus_target(null)
				else:
					battle_manager.set_focus_target(_last_hovered_unit)
				get_viewport().set_input_as_handled()
