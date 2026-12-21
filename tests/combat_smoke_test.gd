extends Node
## Automated headless integration test for PRQ 2D Combat Migration (M2D-01 -> M2D-03).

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
	print("=== PRQ 2D Combat Prototype (M2D-01 -> M2D-03) — Integration Test ===")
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
	var ps: PartySetupManager = main.party_setup
	var reg: GameDataRegistry = main.registry
	var pb: PreBattleUI = main.pre_battle_ui
	var bf: Battlefield2D = main.battlefield

	# --- M2D-01: 2D Battlefield Foundation ---
	_assert(bf is Battlefield2D, "Battlefield2D active (replaced 3D arena)")
	_assert(bf.units_container.y_sort_enabled, "2D Units container has y_sort_enabled = true")
	_assert(bf.camera is Camera2D, "Wide 2D Camera2D active (no 3D Orbit Camera)")

	# --- Roster & Combat Position Checks ---
	_assert(reg.wildflowers.size() == 5, "Wildflowers roster has 5 characters")
	var all_ex_voices_ok := true
	for wf in reg.wildflowers:
		if wf.ex_voice_path.is_empty() or not ResourceLoader.exists(wf.ex_voice_path):
			all_ex_voices_ok = false
	_assert(all_ex_voices_ok, "All 5 Wildflowers have valid EX Skill voice files configured")
	_assert(reg.stages.size() == 4, "4 Test Scenarios loaded (Stages 01-04)")
	_assert(reg.wildflowers_by_id["nazuna"].combat_position == CombatEnums.CombatPosition.FRONT, "T02-01: Nazuna Preferred Position kept as FRONT")
	_assert(reg.wildflowers_by_id["nazuna"].attack_range >= 1.7, "T02-01: Nazuna-only attack_range increased for Middle flexibility (%.2f)" % reg.wildflowers_by_id["nazuna"].attack_range)
	_assert(reg.wildflowers_by_id["nadeshiko"].combat_position == CombatEnums.CombatPosition.FRONT, "Nadeshiko combat_position is FRONT")
	_assert(reg.wildflowers_by_id["kanna"].combat_position == CombatEnums.CombatPosition.BACK, "Kanna combat_position is BACK")
	_assert(reg.wildflowers_by_id["sumire"].combat_position == CombatEnums.CombatPosition.BACK, "Sumire combat_position is BACK")
	_assert(reg.wildflowers_by_id["nadeshiko"].rarity == CombatEnums.Rarity.SR, "Nadeshiko Rarity is SR")
	_assert(reg.wildflowers_by_id["hitomi"].unit_class == CombatEnums.UnitClass.PRIEST, "Hitomi Class is Priest (Off-field Support)")

	# --- M2D-02: Ordered Party Slots (NO 3x3 Grid) & Filters & Skill Order ---
	main._on_stage_selected(reg.stages[0])
	pb._on_library_card_clicked(reg.wildflowers_by_id["sumire"])
	_assert(ps.has_player_unit("sumire"), "Clicking Sumire adds her to Ordered Party Slots cleanly")
	pb._on_library_card_clicked(reg.wildflowers_by_id["nadeshiko"])
	_assert(ps.has_player_unit("nadeshiko"), "Clicking Nadeshiko adds her to Ordered Party Slots cleanly")
	ps.swap_combat_slots(0, 1)
	_assert(ps.combat_slots[0].unit_id == "kanna" and ps.combat_slots[1].unit_id == "nazuna", "Ordered Party Slots swap left-to-right cleanly")

	# Exercise Role & Attack Type Filters + Skill Order Modal
	for f_btn in pb._role_filter_btns.values():
		f_btn.pressed.emit()
	pb._role_filter_btns[PreBattleUI.RoleFilter.ALL].pressed.emit()
	for a_btn in pb._atk_filter_btns.values():
		a_btn.pressed.emit()
	pb._atk_filter_btns[-1].pressed.emit()
	pb._open_skill_order_modal()
	_assert(pb._skill_order_overlay.visible, "Skill Order Modal opens cleanly")
	pb._skill_order_overlay.visible = false

	# --- Version 2D 1.1 Round 2: Enemy Squad Customizer (Spawn Depth/Lane, Class, Attack Type, Playable Mirror Clone) ---
	pb._open_enemy_setup_modal()
	_assert(pb._enemy_setup_overlay.visible, "Enemy Squad Setup modal opens cleanly")
	var mirror_nazuna: UnitData = reg.clone_as_enemy(reg.wildflowers_by_id["nazuna"])
	mirror_nazuna.combat_position = CombatEnums.CombatPosition.BACK
	PartySetupManager.apply_class_to_enemy(mirror_nazuna, CombatEnums.UnitClass.ARCHER)
	mirror_nazuna.attack_type = CombatEnums.AttackType.MAGIC
	ps.clear_enemies()
	ps.add_enemy_entry(mirror_nazuna, PartySetupManager.SpawnLane.TOP)
	_assert(ps.enemy_entries.size() == 1 and ps.enemy_entries[0].unit_data.faction == CombatEnums.Faction.ENEMY, "Playable Nazuna cloned cleanly as Enemy")
	_assert(ps.enemy_entries[0].unit_data.unit_class == CombatEnums.UnitClass.ARCHER and ps.enemy_entries[0].unit_data.attack_type == CombatEnums.AttackType.MAGIC, "Enemy Class & Attack Type customized cleanly")
	var mirror_pos := ps.get_spawn_position_2d(CombatEnums.Faction.ENEMY, 0, 1, mirror_nazuna.combat_position, PartySetupManager.SpawnLane.TOP)
	_assert(mirror_pos.x > 400.0 and mirror_pos.y < 340.0, "Custom Enemy Spawn Point (BACK + TOP) positioned accurately (%.0f, %.0f)" % [mirror_pos.x, mirror_pos.y])
	pb._enemy_setup_overlay.visible = false

	# --- CRITICAL M2D-02 TEST: Mage (Slot 1) + Guardian (Slot 2) Universal Combat AI ---
	# Mage starts in Slot 1 (leads entry), stops when enemy enters Mage's Attack Range (4.2),
	# and Guardian (Attack Range 1.1) walks smoothly PAST Mage purely via range-based Universal AI!
	var stage4: StageData = reg.stages[3]
	main._on_stage_selected(stage4)
	ps.clear_player()
	ps.add_player_unit(reg.wildflowers_by_id["sumire"])    # Slot 1: Mage (Range 4.2)
	ps.add_player_unit(reg.wildflowers_by_id["nadeshiko"]) # Slot 2: Guardian (Range 1.1)
	ps.add_player_unit(reg.wildflowers_by_id["hitomi"])    # Off-field Support
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame

	var slot1_mage: CombatUnit = bm.player_combat_units[0]
	var slot2_guard: CombatUnit = bm.player_combat_units[1]
	_assert(slot1_mage.unit_data.unit_id == "sumire" and slot2_guard.unit_data.unit_id == "nadeshiko", "Ordered deployment: Slot 1 = Sumire (Mage), Slot 2 = Nadeshiko (Guardian)")
	_assert(slot1_mage.global_position.x > slot2_guard.global_position.x, "Slot 1 Mage starts physically ahead of Slot 2 Guardian (%.1f > %.1f)" % [slot1_mage.global_position.x, slot2_guard.global_position.x])
	_assert(slot1_mage.get_facing_sign() > 0.0 and bm.enemy_combat_units[0].get_facing_sign() < 0.0, "Single-direction facing: Player faces Right (+1), Enemy faces Left (-1)")

	# Step ~4.5 seconds so Mage enters attack range and stops while Guardian walks past Mage to frontline
	for i in range(90):
		slot1_mage.current_hp = slot1_mage.max_hp
		slot2_guard.current_hp = slot2_guard.max_hp
		for e in bm.enemy_combat_units:
			if is_instance_valid(e) and e.is_alive():
				e.current_hp = e.max_hp
		bm._process(0.05)
		bf._process(0.05)

	_assert(slot2_guard.global_position.x > slot1_mage.global_position.x, "Universal AI Range Positioning: Slot 2 Guardian walked past Slot 1 Mage to frontline (%.1f > %.1f)" % [slot2_guard.global_position.x, slot1_mage.global_position.x])
	_assert(slot1_mage.ai.state == CombatEnums.AIState.ATTACK, "Mage stopped within her Attack Range and entered ATTACK state")

	# --- M2D-03: Full 5-Member Wildflowers Combat Migration Test ---
	main._on_stage_selected(stage4)
	_assert(ps.get_player_combat_count() == 4, "Stage 04 auto-populated 4 Combat Units")
	_assert(ps.get_player_support_count() == 1, "Stage 04 auto-populated Hitomi Support Unit")
	_assert(ps.enemy_units.size() == 4, "Stage 04 loaded 4 Enemy Units")

	# Verify Skill Order passes exact Starting Hand & Queue to SkillCardManager
	ps.skill_order_ids = ["kanna", "hitomi", "sumire", "nazuna", "nadeshiko"]
	ps.swap_skill_order(0, 1) # -> ["hitomi", "kanna", "sumire", "nazuna", "nadeshiko"]

	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "Full party 2D battle started and RUNNING")
	_assert(bm.card_manager.hand[0].unit_data.unit_id == "hitomi" and bm.card_manager.hand[1].unit_data.unit_id == "kanna", "SkillCardManager Starting Hand matches configured Skill Order")
	_assert(bm.card_manager.get_next_card().unit_data.unit_id == "nazuna", "SkillCardManager Next Card matches configured Card Queue")
	_assert(main.battle_ui._card_buttons.size() == 3, "BattleUI rendered 3 Skill Card buttons")
	_assert(main.battle_ui._cost_blocks.size() == 10, "Shared Cost gauge renders 10 individual blocks")

	# --- Version 2D 1.1 Round 2: Dynamic Cost Regen (Scales with alive Combat Units; Support excluded!) ---
	var regen_4 := bm.cost_manager.get_effective_regen_per_second()
	_assert(is_equal_approx(regen_4, 4.0 * reg.config.cost_regen_per_combat_unit), "4 alive Combat Units regen = 4x (%.2f/s); off-field Hitomi excluded" % regen_4)

	# --- Version 2D 1.1 Round 2: BGM -5s Seek Test ---
	var bgm: BGMController = main.bgm_controller
	var sought_pos: float = bgm.seek_near_end(5.0)
	_assert(sought_pos > 60.0, "BGM -5s button jumps Battle BGM cleanly near track end (%.1fs)" % sought_pos)

	var start_x_map: Dictionary = {}
	for u in bm.player_combat_units:
		start_x_map[u.unit_data.unit_id] = u.global_position.x

	for i in range(45):
		bm._process(0.05)
		bf._process(0.05)
		main.vfx_controller._process(0.05)
		main.battle_ui._process(0.05)
		main._process(0.05)

	var moved_any := false
	for u in bm.player_combat_units:
		if absf(u.global_position.x - float(start_x_map[u.unit_data.unit_id])) > 10.0:
			moved_any = true
	_assert(moved_any, "2D Combat units moved automatically across X/Y battlefield")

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

	# --- M2D-04: Nazuna Real 2D Sprite Animation Verification (+50% scale, 8-frame Run, 5-frame Attack, EX Cut-in) ---
	_assert(nazuna_unit.animator.has_sprite_frames(), "Nazuna loaded real AnimatedSprite2D SpriteFrames from assets/sprites/nazuna")
	_assert(not nazuna_unit._chibi_drawer.visible and nazuna_unit._animated_sprite.visible, "Nazuna hides placeholder and renders real 2D Sprite")
	_assert(is_equal_approx(nazuna_unit._animated_sprite.scale.x, 0.72), "Nazuna sprite scaled up +50%% (0.48 -> 0.72)")
	var n_sf: SpriteFrames = nazuna_unit._animated_sprite.sprite_frames
	_assert(n_sf.has_animation(&"idle") and n_sf.get_frame_count(&"idle") == 4, "Nazuna Idle animation has 4 frames (looping)")
	_assert(n_sf.has_animation(&"run") and n_sf.get_frame_count(&"run") == 8, "Nazuna Run animation has 8 frames (looping at 12 FPS)")
	_assert(n_sf.has_animation(&"normal_attack") and n_sf.get_frame_count(&"normal_attack") == 5, "Nazuna Normal Attack Slash animation has 5 frames")
	_assert(ResourceLoader.exists(nazuna_unit.unit_data.ex_cutin_texture_path), "Nazuna Shepherd's Arc EX Cut-in art exists")
	_assert(n_sf.get_animation_loop(&"idle") and n_sf.get_animation_loop(&"run"), "Nazuna Idle and Run animations are set to Loop")
	_assert(kanna_unit.animator.has_sprite_frames(), "Kanna loaded real AnimatedSprite2D SpriteFrames from assets/sprites/kanna")
	var k_sf: SpriteFrames = kanna_unit._animated_sprite.sprite_frames
	_assert(k_sf.has_animation(&"idle") and k_sf.get_frame_count(&"idle") == 4, "Kanna Idle animation has 4 frames")
	_assert(k_sf.has_animation(&"run") and k_sf.get_frame_count(&"run") == 4, "Kanna Run animation has 4 frames")
	_assert(k_sf.has_animation(&"normal_attack") and k_sf.get_frame_count(&"normal_attack") == 8, "Kanna Bow Shoot animation has 8 frames")
	_assert(ResourceLoader.exists(kanna_unit.unit_data.ex_cutin_texture_path), "Kanna Thorn Shot EX Cut-in art exists")
	_assert(not sumire_unit.animator.has_sprite_frames() and sumire_unit._chibi_drawer.visible, "Other Wildflowers stay on clean placeholder without breaking")

	# Test 1: Invalid 2D Target MUST NOT consume cost
	bm.cost_manager.current_cost = 10.0
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(sumire_unit, sumire_unit.unit_data, sumire_unit.unit_data.ex_skill)
	_assert(bm.select_skill_card(0), "Select Sumire Violet Mist card")
	main._process(0.05)
	var cost_before := bm.cost_manager.current_cost
	var invalid_res := bm.confirm_selected_skill(Vector2(9999.0, 9999.0), null)
	_assert(not invalid_res["executed"], "Out-of-range 2D Violet Mist rejected")
	_assert(is_equal_approx(bm.cost_manager.current_cost, cost_before), "Cost NOT consumed on invalid 2D target")

	# Valid Sumire Violet Mist (M03D Short EX Skill Scene ON -> M03B Casting -> Slow -> Recovery)
	var first_enemy: CombatUnit = bm.enemy_combat_units[0]
	var cast_pos: Vector2 = sumire_unit.global_position + Vector2(180.0, 0.0)
	first_enemy.global_position = cast_pos
	var timer_before_scene := bm.battle_timer.remaining
	var valid_sumire := bm.confirm_selected_skill(cast_pos, null)
	_assert(valid_sumire["executed"], "Sumire Violet Mist confirmed in 2D")
	_assert(main.bgm_controller.get_last_voice_path() == sumire_unit.unit_data.ex_voice_path, "Sumire EX Skill voice played on Short EX Skill Scene")
	_assert(bm.is_in_skill_scene(), "BattleManager entered Short EX Skill Scene")
	_assert(main.battle_ui._skill_scene_overlay.visible, "Shared EX Skill Cut-in overlay visible")
	_assert(bf._skill_scene_active, "2D Camera zoomed toward CombatUnit caster")

	var cost_during_scene := bm.cost_manager.current_cost
	for i in range(8):
		bm._process(0.05)
		bf._process(0.05)
	_assert(is_equal_approx(bm.battle_timer.remaining, timer_before_scene), "Battle Timer paused during Short EX Skill Scene")
	_assert(is_equal_approx(bm.cost_manager.current_cost, cost_during_scene), "Cost Regeneration paused during Short EX Skill Scene")
	_assert(not first_enemy.status_manager.has_effect(CombatEnums.StatusEffectType.SLOW), "No effect applied during Short EX Skill Scene")

	# Finish remaining Skill Scene -> release zoom -> enter M03B Casting
	for i in range(10):
		bm._process(0.05)
		bf._process(0.05)
	_assert(not bm.is_in_skill_scene(), "Short EX Skill Scene finished cleanly")
	_assert(not bf._skill_scene_active, "2D Camera returned to Wide Battlefield View")
	_assert(sumire_unit.is_casting_skill and sumire_unit.ai.state == CombatEnums.AIState.CAST_SKILL, "Sumire entered CAST_SKILL state")

	# Overlap cast lock
	bm.cost_manager.current_cost = 10.0
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(sumire_unit, sumire_unit.unit_data, sumire_unit.unit_data.ex_skill)
	_assert(not bm.select_skill_card(0), "Blocked overlapping EX Skill cast while unit is casting")

	for i in range(32):
		kanna_unit.current_hp = kanna_unit.max_hp
		bm._process(0.05)
		main.battle_ui._process(0.05)
	_assert(first_enemy.status_manager.has_effect(CombatEnums.StatusEffectType.SLOW), "Violet Mist applied 30% Movement Slow in 2D")
	_assert(not sumire_unit.is_casting_skill, "Sumire returned to Auto Combat after Recovery")

	# Test 2: Nadeshiko Pink Warden with EX Scene OFF
	bm.config.enable_ex_skill_scene = false
	bm.cost_manager.current_cost = 10.0
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(nadeshiko_unit, nadeshiko_unit.unit_data, nadeshiko_unit.unit_data.ex_skill)
	bm.select_skill_card(0)
	var res_nade := bm.confirm_selected_skill(nadeshiko_unit.global_position, nadeshiko_unit)
	_assert(res_nade["executed"] and not bm.is_in_skill_scene(), "Nadeshiko Pink Warden skipped Skill Scene when disabled")
	_assert(main.bgm_controller.get_last_voice_path() == nadeshiko_unit.unit_data.ex_voice_path, "Nadeshiko EX Skill voice played even with EX Scene OFF")
	for i in range(20):
		bm._process(0.05)
	_assert(nadeshiko_unit.shield_manager.get_total_shield() > 0.0, "Pink Warden applied Self-Shield in 2D")
	var hp_before_hit := nadeshiko_unit.current_hp
	nadeshiko_unit.apply_damage(first_enemy, 100.0, 1.0, CombatEnums.AttackType.SLASH, false)
	_assert(is_equal_approx(nadeshiko_unit.current_hp, hp_before_hit), "Shield absorbed damage before HP")

	# Test 3: Nazuna Shepherd's Arc (2D Directional Cone)
	bm.cost_manager.current_cost = 10.0
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(nazuna_unit, nazuna_unit.unit_data, nazuna_unit.unit_data.ex_skill)
	bm.select_skill_card(0)
	var res_naz := bm.confirm_selected_skill(nazuna_unit.global_position + Vector2(120.0, 0.0), null)
	_assert(res_naz["executed"], "Nazuna Shepherd's Arc 2D Cone cast started")
	for i in range(18):
		bm._process(0.05)

	# Test 4: Kanna Thorn Shot (2D Projectile)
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
		alive_enemy.global_position = kanna_unit.global_position + Vector2(360.0, 0.0)
		var res_kan := bm.confirm_selected_skill(alive_enemy.global_position, alive_enemy)
		_assert(res_kan["executed"], "Kanna Thorn Shot 2D cast started")
		for i in range(30):
			bm._process(0.05)
			main.vfx_controller._process(0.05)
			main.battle_ui._process(0.05)

	# Test 5: Hitomi Dewdrop Balm (Off-field Support Cut-in without camera zoom)
	bm.config.enable_ex_skill_scene = true
	bm.cost_manager.current_cost = 10.0
	nazuna_unit.current_hp = nazuna_unit.max_hp * 0.5
	var heal_received := [false]
	var heal_cb := func(_src: Node, tgt: Node, amt: float):
		if tgt == nazuna_unit and amt > 0.0:
			heal_received[0] = true
	CombatEvents.heal_applied.connect(heal_cb)
	bm.card_manager.hand[0] = SkillCardManager.CardEntry.new(hitomi_unit, hitomi_unit.unit_data, hitomi_unit.unit_data.ex_skill)
	bm.select_skill_card(0)
	var res_hit := bm.confirm_selected_skill(nazuna_unit.global_position, nazuna_unit)
	_assert(res_hit["executed"] and bm.is_in_skill_scene(), "Hitomi Dewdrop Balm started Support EX Skill Scene")
	_assert(main.bgm_controller.get_last_voice_path() == hitomi_unit.unit_data.ex_voice_path, "Hitomi Support EX Skill voice played")
	_assert(not bf._skill_scene_active, "Support Unit EX Skill Scene does NOT zoom 2D camera")
	for i in range(42):
		if nazuna_unit.current_hp < nazuna_unit.max_hp * 0.35:
			nazuna_unit.current_hp = nazuna_unit.max_hp * 0.5
		bm._process(0.05)
		main.battle_ui._process(0.05)
	CombatEvents.heal_applied.disconnect(heal_cb)
	_assert(heal_received[0], "Dewdrop Balm healed target ally in 2D")

	# Test 6: Normal Attack Wind-up -> Impact Event -> Recovery
	nazuna_unit.current_hp = nazuna_unit.max_hp
	nazuna_unit.cancel_normal_attack()
	var test_enemy: CombatUnit = null
	for e in bm.enemy_combat_units:
		if e.is_alive():
			test_enemy = e
			break
	if test_enemy != null:
		test_enemy.current_hp = test_enemy.max_hp
		var enemy_hp_before := test_enemy.current_hp
		_assert(nazuna_unit.perform_normal_attack(test_enemy), "Nazuna started Normal Attack Wind-up")
		_assert(nazuna_unit.anim_state == CombatEnums.UnitAnimState.ATTACK_WINDUP, "Unit entered ATTACK_WINDUP state")
		_assert(is_equal_approx(test_enemy.current_hp, enemy_hp_before), "Normal Attack did NOT deal damage before Impact Event")
		for i in range(16):
			nazuna_unit.current_hp = nazuna_unit.max_hp
			bm._process(0.05)
		_assert(test_enemy.current_hp < enemy_hp_before, "Normal Attack dealt damage at Impact Event")

	# Test 7: Victory + Respawn Enemies (including mid-flight 2D projectile!) + Retry + Defeat
	_assert(main.bgm_controller != null and main.bgm_controller.get_current_track() == "battle", "Battle BGM (ready_set_quest.ogg) active during combat")
	for e in bm.enemy_combat_units:
		if e.is_alive():
			e.apply_damage(nazuna_unit, 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.VICTORY, "Victory triggered when all enemies defeated")
	_assert(main.bgm_controller.get_current_track() == "victory", "Victory BGM (quest_complete.ogg) triggered on Victory")

	bm.respawn_enemies()
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "Respawn Enemies resumed 2D battle seamlessly")
	kanna_unit.perform_normal_attack(bm.enemy_combat_units[0])
	bm.respawn_enemies()
	await get_tree().process_frame
	for i in range(20):
		bm._process(0.05)
		main.vfx_controller._process(0.05)
		main.battle_ui._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "Mid-flight 2D projectile + Respawn Enemies produced no crash")

	main._on_retry_battle()
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "Retry Battle restarted cleanly")

	var regen_before_death := bm.cost_manager.get_effective_regen_per_second()
	bm.player_combat_units[0].apply_damage(bm.enemy_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	var regen_after_one_death := bm.cost_manager.get_effective_regen_per_second()
	_assert(regen_after_one_death < regen_before_death and is_equal_approx(regen_after_one_death, 3.0 * reg.config.cost_regen_per_combat_unit), "Cost Regen slowed immediately when 1 Combat Unit died (%.2f -> %.2f/s)" % [regen_before_death, regen_after_one_death])
	for p in bm.player_combat_units:
		if p.is_alive():
			p.apply_damage(bm.enemy_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.DEFEAT, "Defeat triggered when all Combat Units fall despite Support unit")

	# --- Competitive AI & PvP Mode Integration Test (2D v1.1 Round 2) ---
	main._on_return_to_party()
	pb._on_toggle_pvp()
	_assert(ps.pvp_mode, "Pre-Battle PvP toggle button enables PvP Competitive AI Mode")
	_assert(ps.enemy_entries.size() == 4 and ps.enemy_support_slots.size() == 1, "PvP Mode populated 4 Playable Enemy Combat + 1 Off-field Enemy Support")
	var pvp_e_nazuna: UnitData = null
	for entry in ps.enemy_entries:
		if entry.unit_data.unit_id == "nazuna":
			pvp_e_nazuna = entry.unit_data
	var orig_nazuna: UnitData = reg.wildflowers_by_id["nazuna"]
	_assert(
		pvp_e_nazuna != null
		and is_equal_approx(pvp_e_nazuna.max_hp, orig_nazuna.max_hp)
		and is_equal_approx(pvp_e_nazuna.atk, orig_nazuna.atk)
		and pvp_e_nazuna.ex_skill != null
		and pvp_e_nazuna.ex_skill.skill_id == orig_nazuna.ex_skill.skill_id
		and is_equal_approx(pvp_e_nazuna.ex_skill.cost, orig_nazuna.ex_skill.cost)
		and is_equal_approx(pvp_e_nazuna.ex_skill.damage_multiplier, orig_nazuna.ex_skill.damage_multiplier),
		"Same Character, Same Combat Rules: Enemy Playable Nazuna has 100%% identical HP, ATK, and EX Skill"
	)

	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame
	_assert(bm.is_competitive_enemy_active(), "Competitive AI active in PvP battle")
	_assert(main.battle_ui._enemy_cost_blocks.size() == 10 and main.battle_ui._enemy_cost_panel.visible, "Separate Enemy 10-Block Cost Gauge visible in BattleUI")
	_assert(bm.enemy_card_manager.hand.size() == 3, "Enemy Competitive AI initialized 3-card EX Skill Hand")
	_assert(is_equal_approx(bm.enemy_cost_manager.get_effective_regen_per_second(), 4.0 * reg.config.cost_regen_per_combat_unit), "Enemy Cost Regen = 4x (off-field Enemy Support Hitomi excluded)")

	# Verify Competitive AI saves Cost when unable to afford a card
	bm.enemy_cost_manager.current_cost = 1.0
	var enemy_cast_count := [0]
	var enemy_cast_cb := func(caster: Node, _skill: SkillData, _prep: float):
		if caster != null and caster.faction == CombatEnums.Faction.ENEMY:
			enemy_cast_count[0] = int(enemy_cast_count[0]) + 1
	CombatEvents.skill_cast_started.connect(enemy_cast_cb)
	for i in range(20):
		bm._process(0.05)
	_assert(bm.enemy_cost_manager.current_cost > 1.0 and enemy_cast_count[0] == 0, "Competitive AI accumulates/saves Cost when below skill cost without invalid spends")

	# Give Competitive AI sufficient Shared Cost -> verify AI casts EX Skill using Shared Cost & Card Rotation
	bm.enemy_cost_manager.current_cost = 8.0
	var enemy_cost_before_ai_cast: float = bm.enemy_cost_manager.current_cost
	for i in range(60):
		for p in bm.player_combat_units:
			if is_instance_valid(p) and p.is_alive():
				p.current_hp = p.max_hp * 0.75
		for e in bm.enemy_combat_units:
			if is_instance_valid(e) and e.is_alive():
				e.current_hp = e.max_hp * 0.65
		bm._process(0.05)
		main.battle_ui._process(0.05)
		if enemy_cast_count[0] > 0:
			break
	CombatEvents.skill_cast_started.disconnect(enemy_cast_cb)
	_assert(enemy_cast_count[0] > 0, "Competitive AI executed EX Skill via same SkillEngine pipeline")
	_assert(bm.enemy_cost_manager.current_cost < enemy_cost_before_ai_cast + 0.5, "Competitive AI spent Shared Cost on EX Skill cast")

	# Verify killing 1 Enemy Combat Unit lowers ONLY Enemy Cost Regen (Player Cost Regen unaffected!)
	var p_regen_keep := bm.cost_manager.get_effective_regen_per_second()
	var e_regen_before := bm.enemy_cost_manager.get_effective_regen_per_second()
	bm.enemy_combat_units[0].apply_damage(bm.player_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	var e_regen_after := bm.enemy_cost_manager.get_effective_regen_per_second()
	_assert(e_regen_after < e_regen_before and is_equal_approx(e_regen_after, 3.0 * reg.config.cost_regen_per_combat_unit), "Enemy Cost Regen dropped from 4x to 3x when 1 Enemy Combat Unit died")
	_assert(is_equal_approx(bm.cost_manager.get_effective_regen_per_second(), p_regen_keep), "Player Cost Gauge remains fully independent from Enemy deaths")

	# --- T02-06: Enemy Party Preset System (Persistent JSON, Reference-Based Data, CRUD, Resilience) ---
	var test_preset_dir := "user://enemy_presets_smoke_test"
	var pm1 := EnemyPresetManager.new(test_preset_dir)
	# Clear any stale files in test dir
	for existing in pm1.list_presets():
		pm1.delete_preset(str(existing.get("preset_id", "")))

	# Build custom Enemy Configuration: Nazuna (no stat override) + Kanna (HP override 3000 + Neutral atk) + Support Hitomi
	ps.clear_enemies()
	ps.enemy_ai_profile = "COMPETITIVE"
	ps.pvp_mode = true
	var e_naz := reg.clone_as_enemy(reg.wildflowers_by_id["nazuna"])
	e_naz.combat_position = CombatEnums.CombatPosition.MIDDLE
	ps.add_enemy_entry(e_naz, PartySetupManager.SpawnLane.TOP)

	var e_kan := reg.clone_as_enemy(reg.wildflowers_by_id["kanna"])
	e_kan.combat_position = CombatEnums.CombatPosition.BACK
	ps.add_enemy_entry(e_kan, PartySetupManager.SpawnLane.BOT)
	var kan_entry: PartySetupManager.EnemySpawnEntry = ps.enemy_entries[1]
	kan_entry.attack_type_override = int(CombatEnums.AttackType.NONE) # Neutral override
	kan_entry.stat_overrides["max_hp"] = 3000.0
	PartySetupManager.apply_entry_overrides(kan_entry, reg.wildflowers_by_id["kanna"], reg)
	ps.add_enemy_support(reg.clone_as_enemy(reg.wildflowers_by_id["hitomi"]), true)

	# 1) Save As New
	var save_res := pm1.save_as_new("Round2 Mirror Test", ps)
	_assert(save_res.get("ok", false), "T02-06: Save As New wrote Enemy Preset JSON cleanly")
	var saved_id: String = str((save_res["preset"] as Dictionary)["preset_id"])
	_assert(int((save_res["preset"] as Dictionary)["schema_version"]) == EnemyPresetManager.SCHEMA_VERSION, "T02-06: Preset JSON includes schema_version")

	# 2) Simulate restart with brand-new EnemyPresetManager + verify Reference-Based Character Data Propagation
	var orig_naz_range: float = reg.wildflowers_by_id["nazuna"].attack_range
	var orig_naz_atk: float = reg.wildflowers_by_id["nazuna"].atk
	var orig_kan_hp: float = reg.wildflowers_by_id["kanna"].max_hp
	reg.wildflowers_by_id["nazuna"].attack_range = 2.15
	reg.wildflowers_by_id["nazuna"].atk = 188.0

	var pm2 := EnemyPresetManager.new(test_preset_dir)
	var listed := pm2.list_presets()
	_assert(listed.size() == 1 and str(listed[0]["preset_name"]) == "Round2 Mirror Test", "T02-06: Preset persisted on disk across new manager instance")
	ps.clear_enemies()
	var load_res := pm2.load_preset(saved_id, ps, reg)
	_assert(load_res.get("ok", false) and ps.enemy_entries.size() == 2 and ps.enemy_support_entries.size() == 1, "T02-06: Loaded Enemy Preset members & supports accurately")
	_assert(is_equal_approx(ps.enemy_entries[0].unit_data.attack_range, 2.15) and is_equal_approx(ps.enemy_entries[0].unit_data.atk, 188.0), "T02-06: Non-overridden Nazuna automatically inherited updated Character Data (range=2.15, atk=188)")
	_assert(is_equal_approx(ps.enemy_entries[1].unit_data.max_hp, 3000.0) and ps.enemy_entries[1].unit_data.attack_type == CombatEnums.AttackType.NONE, "T02-06: Explicit Kanna HP & Neutral overrides preserved on Load")
	_assert(is_equal_approx(reg.wildflowers_by_id["kanna"].max_hp, orig_kan_hp), "T02-06: Canonical Kanna Character Data never mutated by Preset overrides")
	reg.wildflowers_by_id["nazuna"].attack_range = orig_naz_range
	reg.wildflowers_by_id["nazuna"].atk = orig_naz_atk

	# 3) Overwrite, Rename, Duplicate, Delete
	ps.enemy_entries[0].ex_skill_enabled = false
	var ov_res := pm2.overwrite_preset(saved_id, ps)
	_assert(ov_res.get("ok", false), "T02-06: Overwrite Preset succeeded")
	var ren_res := pm2.rename_preset(saved_id, "Renamed Mirror Preset")
	_assert(ren_res.get("ok", false) and str((ren_res["preset"] as Dictionary)["preset_name"]) == "Renamed Mirror Preset", "T02-06: Rename Preset succeeded")
	var dup_res := pm2.duplicate_preset(saved_id)
	_assert(dup_res.get("ok", false), "T02-06: Duplicate Preset succeeded")
	var dup_id: String = str((dup_res["preset"] as Dictionary)["preset_id"])
	_assert(pm2.list_presets().size() == 2, "T02-06: Preset Library lists both original & duplicated preset")

	# 4) Corrupt JSON & Missing Character ID Resilience (NO crash!)
	var bad_json_file := FileAccess.open(test_preset_dir.path_join("corrupt_test.json"), FileAccess.WRITE)
	bad_json_file.store_string("{ broken json !!!")
	bad_json_file.close()
	var after_corrupt := pm2.list_presets()
	_assert(after_corrupt.size() == 2 and not pm2.last_warnings.is_empty(), "T02-06: Corrupt preset JSON reported warning without crashing")

	var missing_id_file := FileAccess.open(test_preset_dir.path_join("missing_char.json"), FileAccess.WRITE)
	missing_id_file.store_string(JSON.stringify({
		"schema_version": 1,
		"preset_id": "missing_char",
		"preset_name": "Missing Char Test",
		"ai_profile": "UNIVERSAL",
		"members": [
			{"order": 0, "character_id": "deleted_hero_999", "spawn_position": "FRONT", "spawn_lane": "AUTO", "overrides": {}, "ex_skill_config": {"enabled": true}},
			{"order": 1, "character_id": "nazuna", "spawn_position": "FRONT", "spawn_lane": "MID", "overrides": {}, "ex_skill_config": {"enabled": true}}
		],
		"supports": []
	}))
	missing_id_file.close()
	var miss_load := pm2.load_preset("missing_char", ps, reg)
	_assert(miss_load.get("ok", false) and ps.enemy_entries.size() == 1 and not (miss_load["warnings"] as Array).is_empty(), "T02-06: Missing Character ID skipped gracefully with warning (no crash)")

	# 5) Delete & cleanup test directory
	_assert(pm2.delete_preset(saved_id) and pm2.delete_preset(dup_id) and pm2.delete_preset("missing_char"), "T02-06: Delete Preset removed files cleanly")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_preset_dir.path_join("corrupt_test.json")))

	# 6) Verify loaded Preset starts battle cleanly with fresh Combat State
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING and bm.enemy_combat_units.size() == 1, "T02-06: Battle started cleanly with loaded Enemy Preset")

	# --- T02-08: Playable Character Editor & Config Library ---
	var test_cfg_dir := "user://character_configs_smoke_test"
	var ccm1 := CharacterConfigManager.new(test_cfg_dir)
	# Clear any stale test configs in isolated smoke test dir
	var stale_dir := DirAccess.open(test_cfg_dir)
	if stale_dir != null:
		stale_dir.list_dir_begin()
		var sfn := stale_dir.get_next()
		while not sfn.is_empty():
			if not stale_dir.current_is_dir() and sfn.to_lower().ends_with(".json"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(test_cfg_dir.path_join(sfn)))
			sfn = stale_dir.get_next()
		stale_dir.list_dir_end()

	# 1) Original Character Read-Only Protection (cannot edit/save/delete Original)
	var orig_naz: UnitData = reg.wildflowers_by_id["nazuna"]
	var orig_naz_range_before: float = orig_naz.attack_range
	var orig_naz_atk_before: float = orig_naz.atk
	var orig_naz_cost_before: float = orig_naz.ex_skill.cost
	var ro_save: Dictionary = ccm1.save_config(orig_naz, reg)
	_assert(not bool(ro_save.get("ok", true)), "T02-08: Original Character cannot be overwritten by save_config")
	_assert(not ccm1.delete_config("nazuna", reg), "T02-08: Original Character cannot be deleted")

	# 2) Duplicate Original -> Custom (shares Base Character assets, zero duplication)
	var dup_char_res: Dictionary = ccm1.duplicate_character(orig_naz, reg, "Nazuna — Range Test 01")
	_assert(bool(dup_char_res.get("ok", false)), "T02-08: Duplicated Original Nazuna into Custom Character")
	var custom_naz: UnitData = dup_char_res["unit"]
	var custom_naz_id: String = custom_naz.unit_id
	_assert(custom_naz.is_custom_config and custom_naz.base_character_id == "nazuna" and custom_naz_id != "nazuna", "T02-08: Custom Character separates custom_config_id from base_character_id")
	_assert(custom_naz.sprite_frames_dir == orig_naz.sprite_frames_dir and custom_naz.ex_voice_path == orig_naz.ex_voice_path and custom_naz.ex_cutin_texture_path == orig_naz.ex_cutin_texture_path, "T02-08: Custom Character shares all sprite/cut-in/voice assets with Base Character")

	# 3) Edit Attack Range, Combat Stats, and EX Cost -> Save -> Original stays 100% untouched
	custom_naz.attack_range = 2.60
	custom_naz.atk = 210.0
	custom_naz.ex_skill.cost = 3.0
	var c_save_res: Dictionary = ccm1.save_config(custom_naz, reg)
	_assert(bool(c_save_res.get("ok", false)), "T02-08: Saved edited Custom Character Config to JSON")
	_assert(is_equal_approx(orig_naz.attack_range, orig_naz_range_before) and is_equal_approx(orig_naz.atk, orig_naz_atk_before) and is_equal_approx(orig_naz.ex_skill.cost, orig_naz_cost_before), "T02-08: Editing Custom Character did NOT mutate Original Character")

	# 4) Persistence across restart (unregister -> fresh CharacterConfigManager -> auto-load)
	reg.unregister_custom_character(custom_naz_id)
	_assert(not reg.custom_by_id.has(custom_naz_id), "T02-08: Unregistered Custom Character before simulated restart")
	var ccm2 := CharacterConfigManager.new(test_cfg_dir)
	var reload_warns: Array[String] = ccm2.load_all_into_registry(reg)
	_assert(reload_warns.is_empty() and reg.custom_by_id.has(custom_naz_id), "T02-08: Custom Character persisted and auto-loaded into Character Library")
	var reloaded_naz: UnitData = reg.custom_by_id[custom_naz_id]
	_assert(is_equal_approx(reloaded_naz.attack_range, 2.60) and is_equal_approx(reloaded_naz.atk, 210.0) and is_equal_approx(reloaded_naz.ex_skill.cost, 3.0), "T02-08: Reloaded Custom Character kept Attack Range, ATK, and EX Cost")

	# 5) Export & Import JSON (including attempting to import Original ID -> safely remapped to new Custom ID)
	var exp_orig_path: String = test_cfg_dir.path_join("exports/nazuna_orig_export.json")
	var exp_res: Dictionary = ccm2.export_config_json(orig_naz, reg, exp_orig_path)
	_assert(bool(exp_res.get("ok", false)) and FileAccess.file_exists(exp_orig_path), "T02-08: Exported Character Config JSON cleanly")
	var imp_res: Dictionary = ccm2.import_config_json(exp_orig_path, reg)
	_assert(bool(imp_res.get("ok", false)), "T02-08: Imported Character Config JSON cleanly")
	var imp_unit: UnitData = imp_res["unit"]
	_assert(imp_unit.is_custom_config and imp_unit.unit_id != "nazuna" and imp_unit.base_character_id == "nazuna", "T02-08: Importing Original JSON creates a new Custom Config and NEVER overwrites Original")

	# 6) Corrupt / Invalid Base Character ID Import Resilience (NO crash!)
	var bad_imp: Dictionary = ccm2.import_config_json("{ broken json", reg)
	_assert(not bool(bad_imp.get("ok", true)), "T02-08: Invalid JSON rejected cleanly without crashing")
	var bad_base_imp: Dictionary = ccm2.import_config_json(JSON.stringify({
		"schema_version": 1,
		"base_character_id": "non_existent_hero",
		"custom_config_id": "bad_01",
		"display_name": "Bad Hero",
		"combat_stats": { "max_hp": 1000, "atk": 100, "attack_range": 1.5, "attack_speed": 1.0, "move_speed": 2.0 }
	}), reg)
	_assert(not bool(bad_base_imp.get("ok", true)), "T02-08: Unknown Base Character ID rejected cleanly without crashing")

	# 7) Party Slot Coexistence (Original + Custom in same Party) + Enemy Squad + Enemy Preset Reference Check + Battle Spawn
	ps.clear_player()
	ps.add_player_unit(orig_naz)
	ps.add_player_unit(reloaded_naz)
	_assert(ps.combat_slots.size() == 2 and ps.combat_slots[0].unit_id == "nazuna" and ps.combat_slots[1].unit_id == custom_naz_id, "T02-08: Both Original and Custom Nazuna can coexist in Player Party Slots in Dev Test Mode")

	ps.clear_enemies()
	ps.pvp_mode = true
	ps.enemy_ai_profile = "COMPETITIVE"
	var custom_enemy_clone: UnitData = reg.clone_as_enemy(reloaded_naz)
	ps.add_enemy_entry(custom_enemy_clone, PartySetupManager.SpawnLane.MID)
	var custom_preset_res: Dictionary = pm2.save_as_new("Custom Nazuna Test Preset", ps)
	_assert(bool(custom_preset_res.get("ok", false)), "T02-08: Enemy Party Preset saved Custom Character cleanly")
	var custom_preset_id: String = str((custom_preset_res["preset"] as Dictionary)["preset_id"])
	var preset_refs: Array[String] = ccm2.find_referencing_enemy_presets(custom_naz_id, pm2)
	_assert(preset_refs.size() == 1 and preset_refs[0] == "Custom Nazuna Test Preset", "T02-08: Delete reference checker detected Enemy Preset referencing Custom Character")

	# Reload Enemy Preset referencing Custom Character & run battle!
	ps.clear_enemies()
	var custom_preset_load: Dictionary = pm2.load_preset(custom_preset_id, ps, reg)
	_assert(bool(custom_preset_load.get("ok", false)) and ps.enemy_entries.size() == 1 and ps.enemy_entries[0].character_id == custom_naz_id, "T02-08: Enemy Party Preset loaded Custom Character cleanly")

	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame
	_assert(bm.player_combat_units.size() == 2 and bm.enemy_combat_units.size() == 1, "T02-08: Battle spawned Original + Custom on Player side and Custom on Enemy side")
	var spawned_p_custom: CombatUnit = bm.player_combat_units[1]
	var spawned_e_custom: CombatUnit = bm.enemy_combat_units[0]
	_assert(is_equal_approx(spawned_p_custom.unit_data.attack_range, 2.60) and is_equal_approx(spawned_e_custom.unit_data.attack_range, 2.60), "T02-08: Spawned Custom Nazuna units use edited Attack Range 2.60 on both Player & Enemy")
	_assert(spawned_p_custom.animator.has_sprite_frames() and spawned_e_custom.animator.has_sprite_frames(), "T02-08: Spawned Custom Nazuna units inherited real Base Nazuna SpriteFrames")

	# 8) CharacterEditorModal UI Open & Read-Only vs Editable Check
	var pb_ui: PreBattleUI = main.pre_battle_ui
	pb_ui._open_character_editor(orig_naz)
	_assert(pb_ui._char_editor_modal.visible and pb_ui._char_editor_modal._save_btn.disabled and pb_ui._char_editor_modal._del_btn.disabled, "T02-08: Character Editor opens Original Character in Read-Only mode")
	pb_ui._open_character_editor(reloaded_naz)
	_assert(not pb_ui._char_editor_modal._save_btn.disabled and not pb_ui._char_editor_modal._del_btn.disabled, "T02-08: Character Editor opens Custom Character in Editable mode")
	pb_ui._char_editor_modal.visible = false

	# 9) Reset to Original + Delete + Cleanup all test artifacts
	_assert(ccm2.reset_to_original(reloaded_naz, reg) and is_equal_approx(reloaded_naz.attack_range, orig_naz_range_before), "T02-08: Reset to Original restored base stats cleanly")
	_assert(pm2.delete_preset(custom_preset_id), "T02-08: Cleaned up Custom Enemy Preset")
	_assert(ccm2.delete_config(custom_naz_id, reg) and ccm2.delete_config(imp_unit.unit_id, reg), "T02-08: Deleted test Custom Configs cleanly")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(exp_orig_path))

	# --- T02-09: Normal Attack Pattern Experiment + Scope Amendment (No Max Targets + Slime Swarm) ---
	var t09_reports: Array[Dictionary] = []
	var t09_cb := func(rep: Dictionary): t09_reports.append(rep)
	CombatEvents.normal_attack_resolved.connect(t09_cb)

	# 1) Scenario A (Single Target) + Scenario B (Clustered) + Scenario C (Linear) + Scenario D (Spread)
	ps.disable_swarm()
	ps.clear_player()
	var test_hero: UnitData = orig_naz.clone_unit_data()
	test_hero.unit_id = "t09_tester"
	test_hero.display_name = "Pattern Tester"
	test_hero.atk = 100.0
	test_hero.attack_type = CombatEnums.AttackType.NONE # Neutral = 100% multiplier for exact damage math
	test_hero.attack_range = 3.0
	ps.add_player_unit(test_hero)

	# Spawn 4 enemies for controlled spatial tests
	ps.clear_enemies()
	ps.pvp_mode = false
	ps.enemy_ai_profile = "UNIVERSAL"
	for _k in range(4):
		var dummy: UnitData = reg.enemies_by_id["thug_light"].clone_unit_data()
		dummy.max_hp = 5000.0
		dummy.defense_type = CombatEnums.DefenseType.LIGHT
		ps.add_enemy_entry(dummy, PartySetupManager.SpawnLane.MID)
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame

	var hero_u: CombatUnit = bm.player_combat_units[0]
	var e0: CombatUnit = bm.enemy_combat_units[0]
	var e1: CombatUnit = bm.enemy_combat_units[1]
	var e2: CombatUnit = bm.enemy_combat_units[2]
	var e3: CombatUnit = bm.enemy_combat_units[3]

	# Scenario A — Single Pattern hits ONLY Primary even when 3 other enemies stand right beside it
	hero_u.global_position = Vector2(0.0, 400.0)
	e0.global_position = Vector2(110.0, 400.0)
	e1.global_position = Vector2(130.0, 385.0)
	e2.global_position = Vector2(130.0, 415.0)
	e3.global_position = Vector2(490.0, 520.0) # Far spread enemy outside all patterns!
	hero_u.unit_data.attack_pattern = CombatEnums.AttackPattern.SINGLE
	hero_u.unit_data.normal_primary_dmg_mult = 1.0
	hero_u.unit_data.normal_secondary_dmg_mult = 0.0
	t09_reports.clear()
	hero_u._deliver_normal_attack_damage(e0)
	_assert(t09_reports.size() == 1 and int(t09_reports[0]["targets_hit"]) == 1, "T02-09 Scenario A/B: Single pattern hits Primary Target only (1 target)")
	_assert(is_equal_approx(e0.current_hp, 4900.0) and is_equal_approx(e1.current_hp, 5000.0) and is_equal_approx(e2.current_hp, 5000.0) and is_equal_approx(e3.current_hp, 5000.0), "T02-09: Single pattern deals 100% to Primary and 0 to others")

	# Scenario B & D — Arc hits clustered e0/e1/e2 (Primary 100%, Secondary 40%) and does NOT hit far spread e3!
	for eu in [e0, e1, e2, e3]:
		eu.current_hp = 5000.0
	hero_u.unit_data.attack_pattern = CombatEnums.AttackPattern.ARC
	hero_u.unit_data.normal_primary_dmg_mult = 1.0
	hero_u.unit_data.normal_secondary_dmg_mult = 0.40
	hero_u.unit_data.normal_arc_angle_deg = 110.0
	hero_u.unit_data.normal_arc_range = 2.0
	t09_reports.clear()
	hero_u._deliver_normal_attack_damage(e0)
	_assert(int(t09_reports[0]["targets_hit"]) == 3 and is_equal_approx(e0.current_hp, 4900.0) and is_equal_approx(e1.current_hp, 4960.0) and is_equal_approx(e2.current_hp, 4960.0) and is_equal_approx(e3.current_hp, 5000.0), "T02-09 Scenario B/D: Arc hits clustered Primary(100%) + 2 Secondaries(40%) and ignores spread enemy")

	# Scenario B & D — Splash hits clustered around e0 (Primary 100%, Secondary 50%) and ignores far e3!
	for eu in [e0, e1, e2, e3]:
		eu.current_hp = 5000.0
	hero_u.unit_data.attack_pattern = CombatEnums.AttackPattern.SPLASH
	hero_u.unit_data.normal_primary_dmg_mult = 1.0
	hero_u.unit_data.normal_secondary_dmg_mult = 0.50
	hero_u.unit_data.normal_splash_radius = 1.5
	t09_reports.clear()
	hero_u._deliver_normal_attack_damage(e0)
	_assert(int(t09_reports[0]["targets_hit"]) == 3 and is_equal_approx(e0.current_hp, 4900.0) and is_equal_approx(e1.current_hp, 4950.0) and is_equal_approx(e2.current_hp, 4950.0) and is_equal_approx(e3.current_hp, 5000.0), "T02-09 Scenario B/D: Splash hits Primary(100%) + 2 nearby(50%) and ignores outside enemy")

	# Scenario C — Linear Formation (3 enemies in a straight line + 1 off-axis enemy outside width)
	for eu in [e0, e1, e2, e3]:
		eu.current_hp = 5000.0
	e0.global_position = Vector2(100.0, 400.0)
	e1.global_position = Vector2(190.0, 400.0)
	e2.global_position = Vector2(280.0, 400.0)
	e3.global_position = Vector2(190.0, 520.0) # Off-axis outside line width!
	hero_u.unit_data.attack_pattern = CombatEnums.AttackPattern.LINE
	hero_u.unit_data.normal_primary_dmg_mult = 1.0
	hero_u.unit_data.normal_secondary_dmg_mult = 0.50
	hero_u.unit_data.normal_line_length = 3.4
	hero_u.unit_data.normal_line_width = 0.8
	t09_reports.clear()
	hero_u._deliver_normal_attack_damage(e0)
	_assert(int(t09_reports[0]["targets_hit"]) == 3 and is_equal_approx(e0.current_hp, 4900.0) and is_equal_approx(e1.current_hp, 4950.0) and is_equal_approx(e2.current_hp, 4950.0) and is_equal_approx(e3.current_hp, 5000.0), "T02-09 Scenario C: Line (Spear) pierces all 3 aligned enemies (100%/50%) and ignores off-axis enemy")

	# 2) Scope Amendment: NO Max Targets (20+ Test Slimes inside Splash/Arc -> ALL 20 take damage, zero duplicates!)
	# Also verify all 4 Slime Swarm Test Presets (5, 15, 15 Linear, 30 Mass Invasion)
	_assert(ps.apply_swarm_preset("swarm_01_small", reg) and ps.swarm_count == 5, "T02-09 Swarm Preset 01 (5 Slimes Clustered) configured")
	_assert(ps.apply_swarm_preset("swarm_02_dense", reg) and ps.swarm_count == 15, "T02-09 Swarm Preset 02 (15 Slimes Clustered) configured")
	_assert(ps.apply_swarm_preset("swarm_03_linear", reg) and ps.swarm_count == 15 and ps.swarm_formation == CombatEnums.SwarmFormation.LINEAR, "T02-09 Swarm Preset 03 (15 Slimes Linear) configured")
	_assert(ps.apply_swarm_preset("swarm_04_mass", reg) and ps.swarm_count == 30, "T02-09 Swarm Preset 04 (30 Slimes Mass Invasion) configured")

	ps.configure_swarm(20, CombatEnums.SwarmFormation.CLUSTERED, reg.enemies_by_id["test_slime"], "20-Slime Spatial Stress")
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame
	_assert(bm.enemy_combat_units.size() == 20 and is_equal_approx(bm.enemy_combat_units[0].get_collision_radius(), 18.0), "T02-09 Swarm: Spawned 20 Test Slimes with small 18px collision radius")

	# Toggle Show Attack Pattern ON and test hitting ALL 20 Slimes in a single Splash attack!
	main.battle_ui.set_pattern_debug_enabled(true)
	_assert(main.attack_pattern_overlay.enabled and main.battle_ui._debug_metrics_panel.visible, "T02-09 Debug: Show Attack Pattern toggle enables 2D Overlay & Metrics HUD")
	var sw_hero: CombatUnit = bm.player_combat_units[0]
	sw_hero.unit_data.attack_pattern = CombatEnums.AttackPattern.SPLASH
	sw_hero.unit_data.normal_primary_dmg_mult = 1.0
	sw_hero.unit_data.normal_secondary_dmg_mult = 0.50
	sw_hero.unit_data.normal_splash_radius = 4.0
	sw_hero.global_position = Vector2(120.0, 400.0)
	t09_reports.clear()
	sw_hero._deliver_normal_attack_damage(bm.enemy_combat_units[0])
	_assert(t09_reports.size() == 1 and int(t09_reports[0]["targets_hit"]) == 20, "T02-09 Amendment: Splash hit ALL 20 Slimes inside area (NO Max Targets cap, zero duplicates)")
	_assert(not main.battle_ui.debug_attack_log.is_empty() and int(main.battle_ui.debug_metrics["last_targets_hit"]) == 20, "T02-09 Debug Metrics: Logged Attacker, Pattern, Targets Hit (20), and Damage cleanly")
	main.battle_ui.set_pattern_debug_enabled(false)
	_assert(not main.attack_pattern_overlay.enabled and not main.battle_ui._debug_metrics_panel.visible, "T02-09 Debug: Toggling Show Attack Pattern OFF hides Overlay & Metrics HUD cleanly")

	# 30-Slime Mass Invasion stability test (step simulation 20 frames)
	ps.apply_swarm_preset("swarm_04_mass", reg)
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame
	_assert(bm.enemy_combat_units.size() == 30 and not bm.is_competitive_enemy_active(), "T02-09 Swarm: 30-Slime Mass Invasion spawned cleanly without touching Competitive AI")
	for _tick in range(20):
		bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "T02-09 Swarm: 30 Slimes simulated 20 ticks smoothly with zero errors")
	ps.disable_swarm()

	# 3) Scenario F — Character Config Persistence + Dynamic Editor Visibility + Backward Compatibility
	var spear_dup: Dictionary = ccm2.duplicate_character(orig_naz, reg, "Nazuna — Spear Line Test")
	var spear_u: UnitData = spear_dup["unit"]
	spear_u.weapon_type = CombatEnums.WeaponType.SPEAR
	spear_u.attack_pattern = CombatEnums.AttackPattern.LINE
	spear_u.normal_primary_dmg_mult = 1.0
	spear_u.normal_secondary_dmg_mult = 0.55
	spear_u.normal_line_length = 3.6
	spear_u.normal_line_width = 1.05
	_assert(bool(ccm2.save_config(spear_u, reg).get("ok", false)), "T02-09 Scenario F: Saved Custom Spear Line pattern to JSON")
	var spear_exp_path: String = test_cfg_dir.path_join("exports/spear_line_export.json")
	_assert(bool(ccm2.export_config_json(spear_u, reg, spear_exp_path).get("ok", false)), "T02-09 Scenario F: Exported Custom Attack Pattern JSON cleanly")

	# Simulated restart & reload
	var spear_id: String = spear_u.unit_id
	reg.unregister_custom_character(spear_id)
	var ccm3 := CharacterConfigManager.new(test_cfg_dir)
	ccm3.load_all_into_registry(reg)
	var reloaded_spear: UnitData = reg.custom_by_id.get(spear_id, null)
	_assert(reloaded_spear != null and reloaded_spear.attack_pattern == CombatEnums.AttackPattern.LINE and is_equal_approx(reloaded_spear.normal_line_length, 3.6) and is_equal_approx(reloaded_spear.normal_secondary_dmg_mult, 0.55), "T02-09 Scenario F: Reloaded Custom Attack Pattern persisted accurately across restart")
	_assert(orig_naz.attack_pattern == CombatEnums.AttackPattern.ARC, "T02-09 Scenario F: Original Nazuna Attack Pattern remained untouched")

	# Backward Compatibility: Legacy JSON without normal_attack_pattern defaults cleanly to SINGLE
	var legacy_imp: Dictionary = ccm3.import_config_json(JSON.stringify({
		"schema_version": 1,
		"base_character_id": "nazuna",
		"custom_config_id": "legacy_no_pattern",
		"display_name": "Legacy Pre-T02-09 Config",
		"combat_stats": { "max_hp": 1200, "atk": 130, "attack_range": 1.75, "attack_speed": 1.0, "move_speed": 2.0 }
	}), reg)
	_assert(bool(legacy_imp.get("ok", false)) and (legacy_imp["unit"] as UnitData).attack_pattern == CombatEnums.AttackPattern.SINGLE, "T02-09 Backward Compatibility: Legacy JSON without Attack Pattern defaults cleanly to SINGLE")

	# CharacterEditorModal Dynamic Pattern Field Visibility Check
	pb_ui._open_character_editor(reloaded_spear)
	var ed: CharacterEditorModal = pb_ui._char_editor_modal
	_assert((ed._num_fields["nap_line_length"] as Control).visible and not (ed._num_fields["nap_arc_angle"] as Control).visible and not (ed._num_fields["nap_splash_radius"] as Control).visible, "T02-09 Editor UI: Line pattern shows ONLY Line fields (hides Arc & Splash)")
	ed._update_pattern_field_visibility(CombatEnums.AttackPattern.SINGLE)
	_assert(not (ed._num_fields["nap_secondary_mult"] as Control).visible and not (ed._num_fields["nap_arc_angle"] as Control).visible and not (ed._num_fields["nap_line_length"] as Control).visible and not (ed._num_fields["nap_splash_radius"] as Control).visible, "T02-09 Editor UI: Single pattern hides Secondary & Arc/Line/Splash fields")
	ed.visible = false

	# Scenario E — Player vs Competitive AI mirror with same Spear Line Custom Character
	ps.clear_player()
	ps.add_player_unit(reloaded_spear)
	ps.clear_enemies()
	ps.pvp_mode = true
	ps.enemy_ai_profile = "COMPETITIVE"
	ps.add_enemy_entry(reg.clone_as_enemy(reloaded_spear), PartySetupManager.SpawnLane.MID)
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame
	_assert(bm.is_competitive_enemy_active() and bm.player_combat_units[0].unit_data.attack_pattern == CombatEnums.AttackPattern.LINE and bm.enemy_combat_units[0].unit_data.attack_pattern == CombatEnums.AttackPattern.LINE, "T02-09 Scenario E: Player & Competitive AI share identical Custom Attack Pattern rules")

	# Cleanup T02-09 test configs
	CombatEvents.normal_attack_resolved.disconnect(t09_cb)
	ccm3.delete_config(spear_id, reg)
	ccm3.delete_config((legacy_imp["unit"] as UnitData).unit_id, reg)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(spear_exp_path))

	print("=== 2D Verification Complete: %d failure(s) ===" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
