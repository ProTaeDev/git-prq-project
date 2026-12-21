extends Node
## Automated headless integration test for PRQ Combat Prototype 001 (M01-M03).

var failures: Array[String] = []

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append("FAIL: " + msg)
		printerr("FAIL: ", msg)
	else:
		print("PASS: ", msg)

func _ready() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	print("=== PRQ Combat Prototype 001 — Integration Test ===")
	var main_scene := load("res://scenes/Main.tscn") as PackedScene
	_assert(main_scene != null, "Load Main.tscn")
	if main_scene == null:
		get_tree().quit(1)
		return

	var main := main_scene.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame

	var bm: BattleManager = main.battle_manager
	var fm: FormationManager = main.formation_manager
	var reg: GameDataRegistry = main.registry

	_assert(reg.wildflowers.size() == 5, "Wildflowers roster has 5 characters")
	_assert(reg.stages.size() == 4, "4 Test Scenarios loaded (Stages 01-04)")
	_assert(reg.wildflowers_by_id["nadeshiko"].attack_type == CombatEnums.AttackType.PIERCE, "Nadeshiko Attack Type is Pierce")
	_assert(reg.wildflowers_by_id["nadeshiko"].rarity == CombatEnums.Rarity.SR, "Nadeshiko Rarity updated to SR")

	# Regression test: On Stage 01 (Nazuna + Kanna + Hitomi), click Sumire (ranged) & Nadeshiko (melee) to auto-place
	var pb: PreBattleUI = main.pre_battle_ui
	main._on_stage_selected(reg.stages[0]) # Stage 01
	pb._on_library_card_clicked(reg.wildflowers_by_id["sumire"])
	_assert(fm.has_player_unit("sumire"), "Clicking Sumire auto-placed her into Formation without error")
	pb._on_library_card_clicked(reg.wildflowers_by_id["nadeshiko"])
	_assert(fm.has_player_unit("nadeshiko"), "Clicking Nadeshiko auto-placed her into Formation without error")
	# Click Nadeshiko again while selected to toggle-remove
	pb._on_library_card_clicked(reg.wildflowers_by_id["nadeshiko"])
	_assert(not fm.has_player_unit("nadeshiko"), "Clicking selected character card removes from party cleanly")

	# Test Stage 04 with full 5 Wildflowers party + Skill Order + Player/Enemy Toggle
	var stage4: StageData = reg.stages[3]
	main._on_stage_selected(stage4)
	_assert(fm.get_player_combat_count() == 4, "Stage 04 auto-placed 4 Combat Units")
	_assert(fm.get_player_support_count() == 1, "Stage 04 auto-placed Hitomi Support Unit")
	_assert(fm.enemy_grid.size() == 4, "Stage 04 loaded 4 Enemy Units")

	# Exercise EVERY interactive UI control on PreBattleUI (Filters, Cards, Slots, Tabs, Mode, Skill Order Modal)
	for f_btn in pb._role_filter_btns.values():
		f_btn.pressed.emit()
	pb._role_filter_btns[PreBattleUI.RoleFilter.ALL].pressed.emit()
	for a_btn in pb._atk_filter_btns.values():
		a_btn.pressed.emit()
	pb._atk_filter_btns[-1].pressed.emit()

	# Toggle Story <-> Sandbox and Player <-> Enemy tabs
	pb._on_toggle_mode() # Story
	pb._tab_enemy_btn.pressed.emit()
	_assert(pb._enemy_story_intel.visible and not pb._formation_grid.visible, "Story Mode Enemy tab hides 3x3 grid and shows Intel")
	pb._on_toggle_mode() # Back to Sandbox
	_assert(pb._formation_grid.visible, "Sandbox Mode Enemy tab reveals 3x3 Enemy grid")
	# Move/swap enemy in Sandbox Mode, then restore Stage 04 defaults for combat tests
	pb._on_formation_slot_clicked(Vector2i(0, 1))
	pb._on_formation_slot_clicked(Vector2i(1, 2))
	pb._tab_player_btn.pressed.emit()
	_assert(fm.get_player_combat_count() == 4, "Player Formation preserved after toggling & editing Enemy tab")
	main._on_stage_selected(stage4)

	# Exercise Library Card click & Skill Order Modal
	pb._on_library_card_clicked(reg.wildflowers_by_id["nazuna"])
	pb._open_skill_order_modal()
	_assert(pb._skill_order_overlay.visible, "Skill Order Modal opens cleanly")
	pb._skill_order_overlay.visible = false

	# Verify Skill Order passes exact Starting Hand & Queue to SkillCardManager
	fm.skill_order_ids = ["kanna", "hitomi", "sumire", "nazuna", "nadeshiko"]
	fm.swap_skill_order(0, 1) # Now ["hitomi", "kanna", "sumire", "nazuna", "nadeshiko"]

	# Start Battle
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "Battle started and RUNNING")
	_assert(bm.card_manager.hand[0].unit_data.unit_id == "hitomi" and bm.card_manager.hand[1].unit_data.unit_id == "kanna", "SkillCardManager Starting Hand matches configured Skill Order")
	_assert(bm.card_manager.get_next_card().unit_data.unit_id == "nazuna", "SkillCardManager Next Card matches configured Card Queue")
	_assert(bm.player_combat_units.size() == 4, "Spawned 4 player combat units")
	_assert(bm.player_support_units.size() == 1, "Spawned 1 off-field support unit")
	_assert(bm.card_manager.hand.size() == 3, "Skill Card Hand has 3 cards")
	_assert(bm.card_manager.get_next_card() != null, "Next Card preview populated (5-member party)")
	_assert(main.battle_ui.size.x >= 1000.0 and main.battle_ui.size.y >= 600.0, "BattleUI spans full viewport (%.0fx%.0f)" % [main.battle_ui.size.x, main.battle_ui.size.y])
	_assert(main.battle_ui._card_buttons.size() == 3, "BattleUI rendered 3 Skill Card buttons")
	var first_card_rect: Rect2 = main.battle_ui._card_buttons[0].get_global_rect()
	_assert(first_card_rect.position.y > 400.0 and first_card_rect.size.x > 100.0, "Skill Card buttons are visibly positioned at bottom of screen (y=%.0f, w=%.0f)" % [first_card_rect.position.y, first_card_rect.size.x])

	# Simulate 2.5 seconds of combat (auto movement + attacks + cost regen + VFX + HUD + Dynamic Camera)
	for i in range(50):
		bm._process(0.05)
		main.battlefield._process(0.05)
		main.vfx_controller._process(0.05)
		main.battle_ui._process(0.05)
		main._process(0.05)
	_assert(main.battlefield.get_current_distance() >= main.battlefield.camera_config.min_zoom and main.battlefield.get_current_distance() <= main.battlefield.camera_config.max_zoom, "Dynamic Camera distance within Min/Max Zoom bounds")
	main.camera_debug_panel.toggle_panel()
	_assert(main.camera_debug_panel.visible, "Camera Debug Panel opens cleanly")
	main.camera_debug_panel.toggle_panel()

	var moved_any := false
	for u in bm.player_combat_units:
		var start_p := fm.get_slot_world_position(CombatEnums.Faction.PLAYER, u.start_slot)
		if u.global_position.distance_to(start_p) > 0.1:
			moved_any = true
	_assert(moved_any, "Combat units moved automatically during battle")

	var sumire_unit: CombatUnit = null
	var nadeshiko_unit: CombatUnit = null
	var nazuna_unit: CombatUnit = null
	var kanna_unit: CombatUnit = null
	for u in bm.player_combat_units:
		match u.unit_data.unit_id:
			"sumire": sumire_unit = u
			"nadeshiko": nadeshiko_unit = u
			"nazuna": nazuna_unit = u
			"kanna": kanna_unit = u
	var hitomi_unit: SupportUnit = bm.player_support_units[0]
	var glb_node: Node = nazuna_unit._body_pivot.get_node_or_null("ImportedGLB")
	_assert(glb_node != null, "Nazuna loaded ImportedGLB from assets/models/nazuna.glb")
	_assert(not nazuna_unit._flash_materials.is_empty() and nazuna_unit._flash_materials[0].albedo_texture != null, "ImportedGLB loaded with embedded color texture intact")

	# Test 1: Invalid Target MUST NOT consume cost
	bm.cost_manager.current_cost = 10.0
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(sumire_unit, sumire_unit.unit_data, sumire_unit.unit_data.ex_skill)
	_assert(bm.select_skill_card(0), "Select Sumire Violet Mist card")
	var cam_pos_before_aim: Vector3 = main.battlefield.camera.position
	main.battlefield._process(0.1)
	_assert(main.battlefield.camera.position.is_equal_approx(cam_pos_before_aim), "Dynamic Camera stays steady during EX Skill target selection")
	main._process(0.05) # Exercise raycast + SkillTargetingVisuals.update_preview
	var cost_before := bm.cost_manager.current_cost
	var invalid_res := bm.confirm_selected_skill(Vector3(999.0, 0.0, 999.0), null)
	_assert(not invalid_res["executed"], "Out-of-range Violet Mist rejected")
	_assert(is_equal_approx(bm.cost_manager.current_cost, cost_before), "Cost NOT consumed on invalid target")

	# Valid Sumire Violet Mist cast (M03D Short EX Skill Scene ON -> M03B Casting -> Recovery -> Auto Combat)
	var first_enemy: CombatUnit = bm.enemy_combat_units[0]
	var cast_pos := sumire_unit.global_position.move_toward(first_enemy.global_position, 2.0)
	first_enemy.global_position = cast_pos
	var timer_before_scene := bm.battle_timer.remaining
	var valid_sumire := bm.confirm_selected_skill(cast_pos, null)
	_assert(valid_sumire["executed"], "Sumire Violet Mist confirmed (M03D Skill Scene started)")
	_assert(bm.is_in_skill_scene(), "BattleManager entered Short EX Skill Scene")
	_assert(main.battle_ui._skill_scene_overlay.visible, "Shared EX Skill Cut-in overlay visible")
	_assert(main.battlefield._skill_scene_focus_unit == sumire_unit, "Camera zoomed focus to on-field CombatUnit caster")

	# Step 0.4s into the 0.8s Skill Scene: Battle Timer and Cost MUST remain frozen, Slow not yet applied
	var cost_during_scene := bm.cost_manager.current_cost
	for i in range(8):
		bm._process(0.05)
		main.battlefield._process(0.05)
	_assert(is_equal_approx(bm.battle_timer.remaining, timer_before_scene), "Battle Timer paused during Short EX Skill Scene")
	_assert(is_equal_approx(bm.cost_manager.current_cost, cost_during_scene), "Cost Regeneration paused during Short EX Skill Scene")
	_assert(not first_enemy.status_manager.has_effect(CombatEnums.StatusEffectType.SLOW), "No effect applied during Short EX Skill Scene")

	# Finish remaining 0.45s of Skill Scene -> should end scene, release camera zoom, and start M03B Casting Pipeline
	for i in range(10):
		bm._process(0.05)
		main.battlefield._process(0.05)
	_assert(not bm.is_in_skill_scene(), "Short EX Skill Scene finished cleanly")
	_assert(not main.battle_ui._skill_scene_overlay.visible, "Cut-in overlay hidden after Skill Scene")
	_assert(main.battlefield._skill_scene_focus_unit == null, "Camera returned to Dynamic Battle Camera")
	_assert(sumire_unit.is_casting_skill and sumire_unit.ai.state == CombatEnums.AIState.CAST_SKILL, "Sumire entered CAST_SKILL state after Skill Scene")
	_assert(not first_enemy.status_manager.has_effect(CombatEnums.StatusEffectType.SLOW), "Violet Mist did NOT apply Slow immediately on cast start")

	# Overlapping cast prevention on same caster
	bm.cost_manager.current_cost = 10.0
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(sumire_unit, sumire_unit.unit_data, sumire_unit.unit_data.ex_skill)
	_assert(not bm.select_skill_card(0), "Blocked overlapping EX Skill cast on same unit while casting")

	# Step through Sumire's preparation (0.90s) + impact_delay (0.12s) + recovery (0.40s)
	for i in range(32):
		kanna_unit.current_hp = kanna_unit.max_hp
		bm._process(0.05)
		main.battle_ui._process(0.05)
	_assert(first_enemy.status_manager.has_effect(CombatEnums.StatusEffectType.SLOW), "Violet Mist applied Slow after Magic Casting Time")
	_assert(is_equal_approx(first_enemy.status_manager.get_move_speed_multiplier(), 0.70), "Slow reduces movement speed by 30%")
	_assert(not sumire_unit.is_casting_skill, "Sumire returned to Auto Combat after Recovery")

	# Test 2: Nadeshiko Pink Warden with EX Skill Scene toggled OFF (must work cleanly without scene)
	bm.config.enable_ex_skill_scene = false
	bm.cost_manager.current_cost = 10.0
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(nadeshiko_unit, nadeshiko_unit.unit_data, nadeshiko_unit.unit_data.ex_skill)
	bm.select_skill_card(0)
	var res_nade := bm.confirm_selected_skill(nadeshiko_unit.global_position, nadeshiko_unit)
	_assert(res_nade["executed"] and not bm.is_in_skill_scene(), "Nadeshiko Pink Warden skipped Skill Scene when disabled")
	_assert(nadeshiko_unit.shield_manager.get_total_shield() == 0.0, "Pink Warden Shield did NOT apply immediately before preparation")
	for i in range(20):
		bm._process(0.05)
	_assert(nadeshiko_unit.shield_manager.get_total_shield() > 0.0, "Pink Warden applied Self-Shield after preparation")
	var hp_before_hit := nadeshiko_unit.current_hp
	nadeshiko_unit.apply_damage(first_enemy, 100.0, 1.0, CombatEnums.AttackType.SLASH, false)
	_assert(is_equal_approx(nadeshiko_unit.current_hp, hp_before_hit), "Shield absorbed damage before HP")

	# Test 3: Nazuna Shepherd's Arc (Directional Cone)
	bm.cost_manager.current_cost = 10.0
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(nazuna_unit, nazuna_unit.unit_data, nazuna_unit.unit_data.ex_skill)
	bm.select_skill_card(0)
	var res_naz := bm.confirm_selected_skill(nazuna_unit.global_position + Vector3(2.0, 0.0, 0.0), null)
	_assert(res_naz["executed"], "Nazuna Shepherd's Arc cast started")
	for i in range(18):
		bm._process(0.05)

	# Test 4: Kanna Thorn Shot (Preparation -> Projectile Launch -> Impact on Arrival -> Recovery)
	bm.cost_manager.current_cost = 10.0
	kanna_unit.current_hp = kanna_unit.max_hp
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(kanna_unit, kanna_unit.unit_data, kanna_unit.unit_data.ex_skill)
	bm.select_skill_card(0)
	var alive_enemy: CombatUnit = null
	for e in bm.enemy_combat_units:
		if e.is_alive():
			alive_enemy = e
			break
	if alive_enemy != null:
		alive_enemy.global_position = kanna_unit.global_position + Vector3(5.0, 0.0, 0.0)
		var res_kan := bm.confirm_selected_skill(alive_enemy.global_position, alive_enemy)
		_assert(res_kan["executed"], "Kanna Thorn Shot cast started")
		for i in range(30):
			bm._process(0.05)
			main.vfx_controller._process(0.05)
			main.battle_ui._process(0.05)

	# Test 5: Hitomi Dewdrop Balm with EX Skill Scene ON (Cut-in without camera zoom -> Off-field Preparation -> Heal)
	bm.config.enable_ex_skill_scene = true
	bm.cost_manager.current_cost = 10.0
	nazuna_unit.current_hp = nazuna_unit.max_hp * 0.5
	var hp_before_heal := nazuna_unit.current_hp
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(hitomi_unit, hitomi_unit.unit_data, hitomi_unit.unit_data.ex_skill)
	bm.select_skill_card(0)
	var res_hit := bm.confirm_selected_skill(nazuna_unit.global_position, nazuna_unit)
	_assert(res_hit["executed"] and bm.is_in_skill_scene(), "Hitomi Dewdrop Balm started Support EX Skill Scene")
	_assert(main.battlefield._skill_scene_focus_unit == null, "Support Unit EX Skill Scene does NOT zoom camera off-field")
	for i in range(20):
		bm._process(0.05)
	_assert(nazuna_unit.current_hp <= hp_before_heal + 0.01, "Dewdrop Balm did NOT heal before preparation completes")
	var hp_pre_heal_complete := nazuna_unit.current_hp
	for i in range(20):
		bm._process(0.05)
		main.battle_ui._process(0.05)
	_assert(nazuna_unit.current_hp > hp_pre_heal_complete, "Dewdrop Balm healed target ally HP after preparation")

	# Test 5B (M03C): Normal Attack Wind-up -> Impact Event -> Recovery -> Idle & No Overlap
	nazuna_unit.cancel_normal_attack()
	var test_enemy: CombatUnit = null
	for e in bm.enemy_combat_units:
		if e.is_alive():
			test_enemy = e
			break
	if test_enemy != null:
		var enemy_hp_before_swing := test_enemy.current_hp
		var timings := nazuna_unit.get_scaled_attack_timings()
		_assert(float(timings["windup"]) + float(timings["execution"]) + float(timings["recovery"]) <= float(timings["cycle"]), "Normal Attack animation duration fits within 1/attack_speed")
		_assert(nazuna_unit.perform_normal_attack(test_enemy), "Nazuna started Normal Attack Wind-up")
		nazuna_unit.ai._attack_cooldown = float(timings["cycle"])
		_assert(nazuna_unit.anim_state == CombatEnums.UnitAnimState.ATTACK_WINDUP, "Unit entered ATTACK_WINDUP state")
		_assert(is_equal_approx(test_enemy.current_hp, enemy_hp_before_swing), "Normal Attack did NOT deal damage before Impact Event")
		_assert(not nazuna_unit.perform_normal_attack(test_enemy), "Blocked overlapping Normal Attack during wind-up")
		var returned_to_idle := false
		for i in range(16):
			bm._process(0.05)
			if not nazuna_unit.is_performing_normal_attack():
				returned_to_idle = true
		_assert(test_enemy.current_hp < enemy_hp_before_swing, "Normal Attack dealt damage at Impact Event")
		_assert(returned_to_idle, "Unit returned to Idle / Auto Combat after Attack Recovery")

	# Test 6: Victory condition + Respawn Enemies resumes seamlessly
	_assert(is_equal_approx(bm.battle_timer.duration, 120.0), "Stage Battle Timer is 2 minutes (120s)")
	for e in bm.enemy_combat_units:
		if e.is_alive():
			e.apply_damage(nazuna_unit, 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.VICTORY, "Victory triggered when all enemies defeated")

	bm.respawn_enemies()
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "Respawn Enemies resumed battle seamlessly")
	_assert(bm.enemy_combat_units.size() == 4, "Respawned full wave of 4 enemies")

	# Regression test: Fire ranged attack projectile, then immediately Respawn Enemies mid-flight and step after queue_free
	kanna_unit.perform_normal_attack(bm.enemy_combat_units[0])
	bm.respawn_enemies()
	await get_tree().process_frame
	for i in range(20):
		bm._process(0.05)
		main.vfx_controller._process(0.05)
		main.battle_ui._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "Mid-flight projectile + Respawn Enemies produced no crash")

	# Test 7: Retry Battle
	main._on_retry_battle()
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "Retry Battle restarted cleanly")

	# Test 8: Defeat when all Combat Units fall (even if Support remains)
	for p in bm.player_combat_units:
		if p.is_alive():
			p.apply_damage(bm.enemy_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.DEFEAT, "Defeat triggered when all Combat Units fall despite Support unit")

	print("=== Verification Complete: %d failure(s) ===" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
