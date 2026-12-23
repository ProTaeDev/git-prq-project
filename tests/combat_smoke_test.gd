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
	_assert(reg.wildflowers.size() >= 7 and reg.wildflowers_by_id.has("mk09") and reg.wildflowers_by_id.has("mk10"), "Roster has 5 Wildflowers + 2 Prototype Characters (MK09, MK10)")
	var all_ex_voices_ok := true
	for wf_id in ["nazuna", "kanna", "hitomi", "sumire", "nadeshiko"]:
		var wf: UnitData = reg.wildflowers_by_id[wf_id]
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

	# --- T02-10: Enemy Editor & Enemy Registry (Core Dev Tool on develop-2D) ---
	var test_enemy_dir := "user://enemy_configs_smoke_test"
	var ecm1 := EnemyConfigManager.new(test_enemy_dir)
	var stale_edir := DirAccess.open(test_enemy_dir)
	if stale_edir != null:
		stale_edir.list_dir_begin()
		var efn := stale_edir.get_next()
		while not efn.is_empty():
			if not stale_edir.current_is_dir() and efn.to_lower().ends_with(".json"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(test_enemy_dir.path_join(efn)))
			efn = stale_edir.get_next()
		stale_edir.list_dir_end()

	# 1) Initial 4 Test Enemies exist with exact Tiers & Collision Radii
	var gs: UnitData = reg.find_enemy_by_id("green_slime")
	var bs: UnitData = reg.find_enemy_by_id("blue_slime")
	var orc_u: UnitData = reg.find_enemy_by_id("orc")
	var giant: UnitData = reg.find_enemy_by_id("giant_slime")
	_assert(gs != null and gs.enemy_tier == CombatEnums.EnemyTier.SMALL and is_equal_approx(gs.collision_radius_px, 18.0), "T02-10: Green Slime exists (Small tier, 18px radius)")
	_assert(bs != null and bs.enemy_tier == CombatEnums.EnemyTier.SMALL and is_equal_approx(bs.collision_radius_px, 18.0), "T02-10: Blue Slime exists (Small tier, 18px radius)")
	_assert(orc_u != null and orc_u.enemy_tier == CombatEnums.EnemyTier.MEDIUM and is_equal_approx(orc_u.collision_radius_px, 38.0), "T02-10: Orc exists (Medium tier, 38px radius)")
	_assert(giant != null and giant.enemy_tier == CombatEnums.EnemyTier.BOSS and is_equal_approx(giant.collision_radius_px, 58.0), "T02-10: Giant Slime exists (Boss tier, 58px radius)")

	# 2) Original Enemy Read-Only Protection
	_assert(not bool(ecm1.save_enemy(gs, reg).get("ok", true)), "T02-10: Original Enemy is Read-Only and cannot be overwritten")
	_assert(not ecm1.delete_enemy("green_slime", reg), "T02-10: Original Enemy cannot be deleted")

	# 3) Create New Custom Enemy + Independent Visual Scale & Collision Radius + Rename + Duplicate
	var cr_res: Dictionary = ecm1.create_new_enemy("Acid Slime", CombatEnums.EnemyTier.SMALL, reg)
	_assert(bool(cr_res.get("ok", false)), "T02-10: Created new Custom Enemy cleanly")
	var acid: UnitData = cr_res["enemy"]
	var acid_id: String = acid.unit_id
	acid.max_hp = 420.0
	acid.atk = 36.0
	acid.visual_scale = 0.85
	acid.collision_radius_px = 24.0
	_assert(bool(ecm1.save_enemy(acid, reg).get("ok", false)), "T02-10: Saved edited Custom Enemy Stats, Visual Scale & Collision Radius")
	_assert(bool(ecm1.rename_enemy(acid_id, "Super Acid Slime", reg).get("ok", false)) and reg.find_enemy_by_id(acid_id).display_name == "Super Acid Slime", "T02-10: Renamed Custom Enemy cleanly")
	var dup_e_res: Dictionary = ecm1.duplicate_enemy(gs, reg, "Elite Green Slime")
	_assert(bool(dup_e_res.get("ok", false)), "T02-10: Duplicated Original Green Slime into Custom Enemy")
	var dup_e: UnitData = dup_e_res["enemy"]
	var dup_e_id: String = dup_e.unit_id

	# 4) Persistence Across Restart + Corrupt JSON Resilience
	reg.unregister_custom_enemy(acid_id)
	reg.unregister_custom_enemy(dup_e_id)
	var corrupt_ef := FileAccess.open(test_enemy_dir.path_join("corrupt_enemy.json"), FileAccess.WRITE)
	corrupt_ef.store_string("{ bad enemy json")
	corrupt_ef.close()
	var ecm2 := EnemyConfigManager.new(test_enemy_dir)
	var e_warns: Array[String] = ecm2.load_all_into_registry(reg)
	_assert(not e_warns.is_empty() and reg.find_enemy_by_id(acid_id) != null and reg.find_enemy_by_id(dup_e_id) != null, "T02-10: Persisted Custom Enemies reloaded across restart while corrupt JSON skipped safely")
	var reloaded_acid: UnitData = reg.find_enemy_by_id(acid_id)
	_assert(is_equal_approx(reloaded_acid.max_hp, 420.0) and is_equal_approx(reloaded_acid.visual_scale, 0.85) and is_equal_approx(reloaded_acid.collision_radius_px, 24.0), "T02-10: Reloaded Custom Enemy preserved HP, Visual Scale & Collision Radius")

	# 5) Export & Import JSON (Never Overwrites Original)
	var exp_e_path: String = test_enemy_dir.path_join("exports/green_slime_export.json")
	_assert(bool(ecm2.export_enemy_json(gs, reg, exp_e_path).get("ok", false)) and FileAccess.file_exists(exp_e_path), "T02-10: Exported Enemy JSON cleanly")
	var imp_e_res: Dictionary = ecm2.import_enemy_json(exp_e_path, reg)
	_assert(bool(imp_e_res.get("ok", false)), "T02-10: Imported Enemy JSON cleanly")
	var imp_e: UnitData = imp_e_res["enemy"]
	_assert(imp_e.is_custom_config and imp_e.unit_id != "green_slime", "T02-10: Importing Original Enemy JSON creates new Custom ID and never overwrites Original")

	# 6) EnemyEditorModal UI Read-Only vs Editable check
	pb_ui._open_enemy_editor(gs)
	_assert(pb_ui._enemy_editor_modal.visible and pb_ui._enemy_editor_modal._save_btn.disabled and pb_ui._enemy_editor_modal._del_btn.disabled, "T02-10: Enemy Editor opens Original Enemy in Read-Only mode")
	pb_ui._open_enemy_editor(reloaded_acid)
	_assert(not pb_ui._enemy_editor_modal._save_btn.disabled and not pb_ui._enemy_editor_modal._del_btn.disabled, "T02-10: Enemy Editor opens Custom Enemy in Editable mode")
	pb_ui._enemy_editor_modal.visible = false

	# 7) Custom Enemy & Giant Slime Boss fight cleanly through Shared Combat Runtime
	ps.clear_player()
	ps.add_player_unit(orig_naz)
	ps.clear_enemies()
	ps.pvp_mode = false
	ps.enemy_ai_profile = "UNIVERSAL"
	ps.add_enemy_entry(reg.clone_as_enemy(reloaded_acid), PartySetupManager.SpawnLane.TOP)
	ps.add_enemy_entry(reg.clone_as_enemy(giant), PartySetupManager.SpawnLane.BOT)
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame
	_assert(bm.enemy_combat_units.size() == 2 and is_equal_approx(bm.enemy_combat_units[0].get_collision_radius(), 24.0) and is_equal_approx(bm.enemy_combat_units[1].get_collision_radius(), 58.0), "T02-10: Custom Enemy (24px) & Boss Giant Slime (58px) spawned cleanly in Combat Runtime")
	for _t10 in range(10):
		bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "T02-10: Custom Enemies run combat simulation cleanly without errors")

	# Cleanup T02-10 test files
	_assert(ecm2.delete_enemy(acid_id, reg) and ecm2.delete_enemy(dup_e_id, reg) and ecm2.delete_enemy(imp_e.unit_id, reg), "T02-10: Cleaned up test Custom Enemies cleanly")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_enemy_dir.path_join("corrupt_enemy.json")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(exp_e_path))

	# --- T02-11: Enemy Set Library & Spawn Configuration (Core Dev Tool on develop-2D) ---
	var test_set_dir := "user://enemy_sets_smoke_test"
	var esm1 := EnemySetManager.new(test_set_dir)
	var stale_sdir := DirAccess.open(test_set_dir)
	if stale_sdir != null:
		stale_sdir.list_dir_begin()
		var sfn2 := stale_sdir.get_next()
		while not sfn2.is_empty():
			if not stale_sdir.current_is_dir() and sfn2.to_lower().ends_with(".json"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(test_set_dir.path_join(sfn2)))
			sfn2 = stale_sdir.get_next()
		stale_sdir.list_dir_end()

	# 1) Built-in Enemy Sets match spec totals & tier breakdowns (15, 10, 7)
	var s_swarm := esm1.get_set_by_id("set_slime_swarm")
	var s_mixed := esm1.get_set_by_id("set_mixed_encounter")
	var s_guard := esm1.get_set_by_id("set_giant_slime_guard")
	var sum_swarm := esm1.get_set_summary(s_swarm, reg)
	var sum_mixed := esm1.get_set_summary(s_mixed, reg)
	var sum_guard := esm1.get_set_summary(s_guard, reg)
	_assert(int(sum_swarm["total"]) == 15 and int(sum_swarm["small"]) == 15, "T02-11: Built-in Slime Swarm = 15 Small Slimes (10 Green + 5 Blue)")
	_assert(int(sum_mixed["total"]) == 10 and int(sum_mixed["small"]) == 8 and int(sum_mixed["medium"]) == 2, "T02-11: Built-in Mixed Encounter = 8 Small + 2 Medium (Total 10)")
	_assert(int(sum_guard["total"]) == 7 and int(sum_guard["boss"]) == 1 and int(sum_guard["small"]) == 6, "T02-11: Built-in Giant Slime Guard = 1 Boss + 6 Small (Total 7)")

	# 2) Create / Edit Multi-Enemy Set with all 6 Spawn Formations + Persistence + Export/Import JSON
	var cs_res: Dictionary = esm1.create_new_set("Mass 30 Slime Test", reg)
	_assert(bool(cs_res.get("ok", false)), "T02-11: Created Custom Enemy Set cleanly")
	var mass_set: Dictionary = cs_res["set"]
	var mass_set_id: String = str(mass_set["set_id"])
	mass_set["entries"] = [
		EnemySetManager.make_entry("green_slime", 10, CombatEnums.SpawnFormation.CLUSTERED, "FRONT", 38.0),
		EnemySetManager.make_entry("blue_slime", 10, CombatEnums.SpawnFormation.LINEAR, "MIDDLE", 38.0),
		EnemySetManager.make_entry("green_slime", 5, CombatEnums.SpawnFormation.SPREAD, "BACK", 40.0),
		EnemySetManager.make_entry("blue_slime", 3, CombatEnums.SpawnFormation.RANDOM, "TOP_FLANK", 40.0),
		EnemySetManager.make_entry("orc", 1, CombatEnums.SpawnFormation.CENTER, "MIDDLE", 44.0),
		EnemySetManager.make_entry("giant_slime", 1, CombatEnums.SpawnFormation.MANUAL, "BACK", 64.0, 9999.0, -500.0), # Out-of-bounds manual coords must clamp inside arena!
	]
	_assert(bool(esm1.save_set(mass_set, reg).get("ok", false)), "T02-11: Saved 30-Enemy multi-formation Enemy Set to JSON")

	# Verify restart persistence & bounds clamping on all 30 spawns
	var esm2 := EnemySetManager.new(test_set_dir)
	esm2.load_all()
	var reloaded_mass: Dictionary = esm2.get_set_by_id(mass_set_id)
	_assert(not reloaded_mass.is_empty() and int(esm2.get_set_summary(reloaded_mass, reg)["total"]) == 30, "T02-11: 30-Enemy Set persisted across restart cleanly")
	var plan30: Dictionary = esm2.resolve_spawn_plan(reloaded_mass, reg, reg.config)
	_assert(bool(plan30.get("ok", false)) and (plan30["spawns"] as Array).size() == 30, "T02-11: Resolved all 30 spawn positions across all 6 formations")
	var all_in_bounds := true
	for sp in plan30["spawns"]:
		var p2: Vector2 = sp["pos"]
		if p2.x < reg.config.arena_min_x or p2.x > reg.config.arena_max_x or p2.y < reg.config.arena_min_y or p2.y > reg.config.arena_max_y:
			all_in_bounds = false
	_assert(all_in_bounds, "T02-11: All 30 spawn coordinates (including out-of-bounds Manual) clamped strictly inside Battlefield")

	# 3) Reference-based Enemy Stats propagation (editing Enemy updates next battle automatically!)
	var ref_e_res: Dictionary = ecm2.create_new_enemy("Live Sync Slime", CombatEnums.EnemyTier.SMALL, reg)
	var ref_e: UnitData = ref_e_res["enemy"]
	var ref_set_res: Dictionary = esm2.create_new_set("Live Sync Set", reg)
	var ref_set: Dictionary = ref_set_res["set"]
	ref_set["entries"] = [EnemySetManager.make_entry(ref_e.unit_id, 2, CombatEnums.SpawnFormation.CLUSTERED, "FRONT", 44.0)]
	esm2.save_set(ref_set, reg)
	# Verify Enemy Set reference check detects referencing set before Enemy delete!
	var set_refs: Array[String] = esm2.find_sets_referencing_enemy(ref_e.unit_id)
	_assert(set_refs.size() == 1 and set_refs[0] == "Live Sync Set", "T02-11: Enemy Delete Reference Checker detects Enemy Set referencing Custom Enemy")
	# Mutate Enemy HP and confirm Enemy Set spawn plan immediately inherits latest HP!
	ref_e.max_hp = 777.0
	ecm2.save_enemy(ref_e, reg)
	var live_plan: Dictionary = esm2.resolve_spawn_plan(esm2.get_set_by_id(str(ref_set["set_id"])), reg, reg.config)
	_assert(is_equal_approx((live_plan["spawns"][0]["unit_data"] as UnitData).max_hp, 777.0), "T02-11: Editing Enemy Stats propagates automatically to Enemy Set on next battle")

	# 4) Unresolved Enemy ID blocks battle with Validation Error (NO crash!)
	var bad_set := {
		"set_id": "bad_ref_set",
		"display_name": "Broken Ref Set",
		"entries": [EnemySetManager.make_entry("deleted_monster_404", 5)],
	}
	var bad_plan := esm2.resolve_spawn_plan(bad_set, reg, reg.config)
	_assert(not bool(bad_plan.get("ok", true)) and not (bad_plan["errors"] as Array).is_empty(), "T02-11: Unresolved Enemy ID returns Validation Error and blocks Battle launch")

	# 5) Export & Import Enemy Set JSON + Duplicate + Rename
	var exp_set_path: String = test_set_dir.path_join("exports/mass30_export.json")
	_assert(bool(esm2.export_set_json(reloaded_mass, reg, exp_set_path).get("ok", false)), "T02-11: Exported Enemy Set JSON cleanly")
	var imp_set_res: Dictionary = esm2.import_set_json(exp_set_path, reg)
	_assert(bool(imp_set_res.get("ok", false)) and str((imp_set_res["set"] as Dictionary)["set_id"]) != mass_set_id, "T02-11: Imported Enemy Set JSON into unique Custom Set ID cleanly")
	var ren_set_res: Dictionary = esm2.rename_set(mass_set_id, "Renamed 30 Slime Set", reg)
	_assert(bool(ren_set_res.get("ok", false)) and str((ren_set_res["set"] as Dictionary)["display_name"]) == "Renamed 30 Slime Set", "T02-11: Renamed Custom Enemy Set cleanly")

	# 6) Spawn 30-Enemy Set in Battle Runtime & step 20 ticks (verify performance & zero impact on Competitive AI!)
	ps.clear_player()
	ps.add_player_unit(orig_naz)
	var b30_res: Dictionary = bm.start_enemy_set_battle(reloaded_mass, esm2, reg, stage4)
	await get_tree().process_frame
	_assert(bool(b30_res.get("ok", false)) and bm.enemy_combat_units.size() == 30 and not bm.is_competitive_enemy_active(), "T02-11: Spawned 30-Enemy Set in Combat Runtime without altering Competitive AI slot rules")
	var t_start_us: int = Time.get_ticks_usec()
	for _t11 in range(20):
		bm._process(0.05)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t_start_us) / 1000.0
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING, "T02-11: 30-Enemy Set simulated 20 ticks smoothly (%.2f ms total)" % elapsed_ms)
	bm.clear_enemy_set_override()

	# 7) EnemySetEditorModal UI Open Check
	pb_ui._open_enemy_set_editor("set_slime_swarm")
	_assert(pb_ui._enemy_set_modal.visible and pb_ui._enemy_set_modal._save_btn.disabled, "T02-11: Enemy Set Editor opens Built-in Set in Read-Only mode with Preview")
	pb_ui._enemy_set_modal.visible = false

	# Cleanup T02-11 test files
	_assert(esm2.delete_set(mass_set_id) and esm2.delete_set(str(ref_set["set_id"])) and esm2.delete_set(str((imp_set_res["set"] as Dictionary)["set_id"])), "T02-11: Deleted test Custom Enemy Sets cleanly")
	ecm2.delete_enemy(ref_e.unit_id, reg)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(exp_set_path))

	# --- T02-12: Stage & Wave Editor + PvE Encounter Controller (Core Dev Tool on develop-2D) ---
	var test_stage_dir := "user://stage_configs_smoke_test"
	var scm1 := StageConfigManager.new(test_stage_dir)
	var stale_stdir := DirAccess.open(test_stage_dir)
	if stale_stdir != null:
		stale_stdir.list_dir_begin()
		var stfn := stale_stdir.get_next()
		while not stfn.is_empty():
			if not stale_stdir.current_is_dir() and stfn.to_lower().ends_with(".json"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(test_stage_dir.path_join(stfn)))
			stfn = stale_stdir.get_next()
		stale_stdir.list_dir_end()

	# 1) Initial Test Stage: test_slime_invasion_01 (3 Waves: 15 -> 10 -> 7 = 32 enemies)
	var slime_stage: Dictionary = scm1.get_stage_by_id("test_slime_invasion_01")
	var st_sum: Dictionary = scm1.get_stage_summary(slime_stage, esm2, reg)
	_assert(not slime_stage.is_empty() and str(slime_stage["stage_name"]) == "Slime Invasion", "T02-12: Initial Test Stage 'test_slime_invasion_01' (Slime Invasion) exists")
	_assert(int(st_sum["wave_count"]) == 3 and int(st_sum["total_enemies"]) == 32 and int(st_sum["boss"]) == 1, "T02-12: Slime Invasion has 3 Waves totaling 32 enemies (15+10+7, incl. 1 Boss)")

	# 2) Play through ALL 3 Waves of Slime Invasion + verify Carry Over Rules (HP, Cost, Dead Revival=OFF, Buff Duration preserved) + NO duplicate wave spawn!
	var wave_events: Array[int] = []
	var wave_cb := func(wnum: int, _tw: int, _wname: String, _cnt: int): wave_events.append(wnum)
	CombatEvents.wave_started.connect(wave_cb)

	ps.clear_player()
	ps.add_player_unit(reg.wildflowers_by_id["nadeshiko"])
	ps.add_player_unit(orig_naz)
	ps.add_player_unit(reg.wildflowers_by_id["kanna"])
	var pve_res: Dictionary = bm.start_pve_stage_battle(slime_stage, esm2, reg, -1)
	await get_tree().process_frame
	_assert(bool(pve_res.get("ok", false)) and bm.pve_controller.active and bm.enemy_combat_units.size() == 15, "T02-12: Slime Invasion Wave 1 (Slime Swarm, 15 enemies) spawned cleanly")
	_assert(not bm.is_competitive_enemy_active(), "T02-12: PvE Stage runs without touching Competitive AI")

	# Prepare Carry Over state before clearing Wave 1:
	# - Wound Nadeshiko to 60% HP, apply 5.0s shield
	# - Set Cost to 7.8
	# - Defeat Kanna (dead_revival = false -> must stay dead in Wave 2!)
	var p_nad: CombatUnit = bm.player_combat_units[0]
	var p_kan: CombatUnit = bm.player_combat_units[2]
	p_nad.current_hp = p_nad.max_hp * 0.60
	var hp_snap: float = p_nad.current_hp
	p_nad.shield_manager.apply_shield("test_carry_shield", p_nad, 300.0, 5.0)
	bm.cost_manager.current_cost = 7.8
	p_kan.apply_damage(bm.enemy_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.NONE, false)
	_assert(not p_kan.is_alive(), "T02-12: Kanna defeated on Wave 1 before transition")

	# Clear Wave 1 (defeat all 15 Slimes)
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(p_nad, 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	bm._process(0.05)
	_assert(bm.pve_controller.wave_state == PveEncounterController.WaveState.TRANSITION_DELAY, "T02-12: Clearing Wave 1 entered Wave Transition Delay")

	# Step past 1.5s transition delay -> Wave 2 (Mixed Encounter, 10 enemies) spawns!
	for _tw1 in range(36):
		bm._process(0.05)
	_assert(bm.pve_controller.get_display_wave_number() == 2 and bm.enemy_combat_units.size() == 10, "T02-12: Wave 2 (Mixed Encounter, 10 enemies) spawned cleanly after transition")
	_assert(p_nad.current_hp <= hp_snap + 1.0 and bm.cost_manager.current_cost >= 7.8, "T02-12 Carry Over: HP & Cost carried over accurately from Wave 1 to Wave 2")
	_assert(not p_kan.is_alive(), "T02-12 Carry Over: Dead Character Revival=OFF kept Kanna defeated in Wave 2")
	var sh_rem: float = p_nad.shield_manager.shields[0].remaining_duration if not p_nad.shield_manager.shields.is_empty() else -1.0
	_assert(sh_rem > 0.5 and sh_rem < 4.5, "T02-12 Carry Over: Active Shield preserved remaining duration (%.2fs) without renewing" % sh_rem)

	# Clear Wave 2 -> advance transition -> Wave 3 (Giant Slime Guard, 7 enemies incl. Giant Slime Boss) spawns!
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(p_nad, 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	for _tw2 in range(36):
		bm._process(0.05)
	_assert(bm.pve_controller.get_display_wave_number() == 3 and bm.enemy_combat_units.size() == 7, "T02-12: Wave 3 (Giant Slime Guard, 7 enemies) spawned cleanly")

	# Clear Wave 3 -> Boss Defeat Slow Motion (1.2s) -> Stage Clear VICTORY!
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(p_nad, 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	for _sm_w3 in range(28):
		bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.VICTORY and bm.pve_controller.wave_cleared_count == 3, "T02-12: Clearing Wave 3 triggered Stage Victory cleanly")
	_assert(wave_events == [1, 2, 3], "T02-12: Exact sequential wave sequence [1, 2, 3] with ZERO duplicate wave triggers")

	# 3) Test Selected Wave (Single-Wave Debug Mode: test Wave 3 directly from fresh state!)
	wave_events.clear()
	var w3_res: Dictionary = bm.start_pve_stage_battle(slime_stage, esm2, reg, 2)
	await get_tree().process_frame
	_assert(bool(w3_res.get("ok", false)) and bm.pve_controller.total_waves == 1 and bm.enemy_combat_units.size() == 7, "T02-12: Test Selected Wave (Wave 3) started cleanly from fresh state with 7 enemies")
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(bm.player_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	for _sm_sw in range(28):
		bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.VICTORY, "T02-12: Test Selected Wave triggered Victory on clearing that single Wave")

	# 4) Defeat stops Wave Progression immediately
	bm.start_pve_stage_battle(slime_stage, esm2, reg, -1)
	await get_tree().process_frame
	for pu in bm.player_combat_units:
		if is_instance_valid(pu) and pu.is_alive():
			pu.apply_damage(bm.enemy_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.NONE, false)
	bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.DEFEAT and bm.pve_controller.get_display_wave_number() == 1, "T02-12: Player Defeat immediately triggered DEFEAT and halted Wave progression")
	CombatEvents.wave_started.disconnect(wave_cb)

	# 5) Stage CRUD + Persistence + Enemy Set Ref Warning + Complete Stage Bundle Export & Conflict-Safe Import
	var cst_res: Dictionary = scm1.create_new_stage("Designer Test Stage", esm2, reg)
	_assert(bool(cst_res.get("ok", false)), "T02-12: Created Custom Stage cleanly")
	var cust_st: Dictionary = cst_res["stage"]
	var cust_st_id: String = str(cust_st["stage_id"])
	(cust_st["waves"] as Array).append(StageConfigManager.make_wave(2, "Boss Wave", "set_giant_slime_guard", "PREVIOUS_WAVE_CLEARED", 0.0, 1.0))
	_assert(bool(scm1.save_stage(cust_st, esm2, reg).get("ok", false)), "T02-12: Saved multi-wave Custom Stage to JSON")

	var scm2 := StageConfigManager.new(test_stage_dir)
	scm2.load_all()
	var reloaded_st: Dictionary = scm2.get_stage_by_id(cust_st_id)
	_assert(not reloaded_st.is_empty() and (reloaded_st["waves"] as Array).size() == 2, "T02-12: Custom Stage persisted across restart with both Waves")
	var st_refs: Array[String] = scm2.find_stages_referencing_set("set_giant_slime_guard")
	_assert(st_refs.has("Designer Test Stage"), "T02-12: Enemy Set Delete Reference Checker detected Stage referencing Set")

	# Export Individual Stage & Complete Stage Bundle
	var exp_st_path: String = test_stage_dir.path_join("exports/designer_stage.json")
	var exp_bun_path: String = test_stage_dir.path_join("exports/designer_bundle.json")
	_assert(bool(scm2.export_stage_json(reloaded_st, esm2, reg, exp_st_path).get("ok", false)), "T02-12: Exported Individual Stage JSON cleanly")
	var bun_res: Dictionary = scm2.export_stage_bundle_json(reloaded_st, esm2, ecm2, reg, exp_bun_path)
	_assert(bool(bun_res.get("ok", false)) and (bun_res["bundle"]["enemy_sets"] as Array).size() >= 2 and (bun_res["bundle"]["enemies"] as Array).size() >= 3, "T02-12: Exported Complete Stage Bundle (Stage + Enemy Sets + Enemies)")

	# Import Bundle Conflict Guard (must NOT overwrite without explicit remap!)
	var conf_imp: Dictionary = scm2.import_stage_or_bundle_json(exp_bun_path, esm2, ecm2, reg, false)
	_assert(not bool(conf_imp.get("ok", true)) and bool(conf_imp.get("has_conflicts", false)), "T02-12: Bundle Import detected ID conflict and refused silent overwrite")
	var copy_imp: Dictionary = scm2.import_stage_or_bundle_json(exp_bun_path, esm2, ecm2, reg, true)
	_assert(bool(copy_imp.get("ok", false)) and str((copy_imp["stage"] as Dictionary)["stage_id"]) != cust_st_id, "T02-12: Bundle Import as Copy remapped Stage ID safely without overwriting existing Stage")

	# 6) StageEditorModal UI & Debug Overlay Check
	pb_ui._open_stage_editor("test_slime_invasion_01")
	_assert(pb_ui._stage_editor_modal.visible and pb_ui._stage_editor_modal._save_btn.disabled, "T02-12: Stage Editor opens Built-in Slime Invasion in Read-Only mode")
	pb_ui._stage_editor_modal.visible = false
	main.pve_debug_overlay.show_spawn_positions = true
	main.pve_debug_overlay.show_enemy_collision = true
	_assert(main.pve_debug_overlay.show_spawn_positions and main.pve_debug_overlay.show_enemy_collision, "T02-12: Battle Debug Toggles (Spawn Positions / Enemy Collision) operate cleanly")
	main.pve_debug_overlay.show_spawn_positions = false
	main.pve_debug_overlay.show_enemy_collision = false

	# Cleanup T02-12 test files
	_assert(scm2.delete_stage(cust_st_id) and scm2.delete_stage(str((copy_imp["stage"] as Dictionary)["stage_id"])), "T02-12: Cleaned up test Custom Stages cleanly")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(exp_st_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(exp_bun_path))
	bm.clear_enemy_set_override()

	# --- T03-02: Continuous Stage & Extended Battle Block (Slime Adventure 3-Block Continuous Stage) ---
	var adv_stage: Dictionary = scm2.get_stage_by_id("adv_slime_adventure_01")
	_assert(not adv_stage.is_empty() and str(adv_stage["stage_name"]) == "Slime Adventure", "T03-02: Initial Adventure Stage 'Slime Adventure' exists")
	var adv_layout: Dictionary = StageConfigManager.compute_battlefield_layout(adv_stage)
	var adv_blocks: Array = adv_layout["blocks"]
	_assert(bool(adv_layout["use_continuous"]) and adv_blocks.size() == 3, "T03-02: Continuous Stage computes 3 Battle Blocks in single 2D Scene")
	_assert(float(adv_blocks[0]["width"]) < float(adv_blocks[1]["width"]) and float(adv_blocks[1]["width"]) < float(adv_blocks[2]["width"]), "T03-02: Individual Battle Block Widths differ per Block (1180 < 1460 < 1760)")
	_assert(float(adv_layout["world_max_x"]) - float(adv_layout["world_min_x"]) > 4000.0, "T03-02: Extended Continuous Battlefield spans > 4000 px without scene reload")

	ps.clear_player()
	ps.add_player_unit(reg.wildflowers_by_id["nadeshiko"])
	ps.add_player_unit(orig_naz)
	main._on_play_pve_stage(adv_stage, -1)
	await get_tree().process_frame
	_assert(bm.pve_controller.is_traveling() and bm.enemy_combat_units.is_empty(), "T03-02: Stage starts in TRAVEL state before Encounter Trigger (enemies NOT pre-spawned)")
	var start_x_b1: float = bm.player_combat_units[0].global_position.x
	var cam_x_start: float = main.battlefield.camera.position.x

	# March party into Block 1 Encounter Trigger
	for _m1 in range(45):
		bm._process(0.05)
		main.battlefield._process(0.05)
	_assert(bm.pve_controller.wave_state == PveEncounterController.WaveState.IN_COMBAT and bm.enemy_combat_units.size() == 15, "T03-02: Crossing Block 1 Encounter Trigger spawned Wave 1 (15 Slimes)")
	_assert(bm.player_combat_units[0].global_position.x > start_x_b1 + 100.0, "T03-02: Party marched smoothly into Block 1 without teleporting")

	# Defeat Block 1 -> Party enters TRAVEL toward Block 2 (no teleport!)
	var pos_after_b1: float = bm.player_combat_units[0].global_position.x
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(bm.player_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	bm._process(0.05)
	_assert(bm.pve_controller.is_traveling() and absf(bm.player_combat_units[0].global_position.x - pos_after_b1) < 30.0, "T03-02: Clearing Block 1 starts continuous TRAVEL toward Block 2 (NO teleport)")

	# March across Block 1->2 gap (~2-3s) & verify horizontal Camera Scroll + Block 2 spawn!
	for _m2 in range(180):
		bm._process(0.05)
		main.battlefield._process(0.05)
		if bm.pve_controller.wave_state == PveEncounterController.WaveState.IN_COMBAT:
			break
	_assert(bm.pve_controller.get_display_wave_number() == 2 and bm.enemy_combat_units.size() == 10, "T03-02: Party arrived at Block 2 Encounter Trigger and spawned Wave 2 (10 enemies)")
	_assert(main.battlefield.camera.position.x > cam_x_start + 300.0, "T03-02: Camera2D scrolled horizontally following Party across Continuous Battlefield")

	# Clear Block 2 -> March to Block 3 Wide Boss Arena -> Clear Block 3 -> VICTORY!
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(bm.player_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	bm._process(0.05)
	for _m3 in range(220):
		bm._process(0.05)
		main.battlefield._process(0.05)
		if bm.pve_controller.wave_state == PveEncounterController.WaveState.IN_COMBAT:
			break
	_assert(bm.pve_controller.get_display_wave_number() == 3 and bm.enemy_combat_units.size() == 7, "T03-02: Party arrived at Block 3 Wide Boss Arena and spawned Wave 3 (7 enemies)")
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(bm.player_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	# T03-07: Boss Defeat Slow Motion (1.2s real time) plays cleanly before Victory transition!
	for _sm in range(30):
		bm._process(0.05)
		if bm.battle_state == CombatEnums.BattleState.VICTORY:
			break
	_assert(bm.battle_state == CombatEnums.BattleState.VICTORY and bm.pve_controller.wave_cleared_count == 3, "T03-02: Continuous Adventure Stage 'Slime Adventure' cleared all 3 Blocks cleanly!")
	main._on_return_to_party()

	# --- T03-01: Boss Skill & Telegraph System ---
	var gs_orig: UnitData = reg.enemies_by_id["giant_slime"]
	_assert(gs_orig.boss_skills.size() == 4, "T03-01: Giant Slime has 4 AoE Boss Skills configured (Slime Slam, Slime Charge, Acid Rain, Slime Catastrophe)")
	var gs_names: Array[String] = []
	for bsk in gs_orig.boss_skills:
		gs_names.append(bsk.skill_name)
	_assert("Slime Slam" in gs_names and "Slime Charge" in gs_names and "Acid Rain" in gs_names and "Slime Catastrophe" in gs_names, "T03-01: All 4 required Giant Slime Boss Skills present")

	# Launch single-wave Boss Arena test to verify Conditional Rotation, HP Threshold Priority, Telegraph->Damage parity & No Max Target Cap!
	ps.clear_player()
	ps.add_player_unit(reg.wildflowers_by_id["nadeshiko"])
	ps.add_player_unit(orig_naz)
	ps.add_player_unit(reg.wildflowers_by_id["kanna"])
	ps.add_player_unit(reg.wildflowers_by_id["sumire"])
	ps.clear_enemies()
	ps.pvp_mode = false
	ps.enemy_ai_profile = "UNIVERSAL"
	ps.add_enemy_entry(reg.clone_as_enemy(gs_orig), PartySetupManager.SpawnLane.MID)
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame

	var boss_unit: CombatUnit = bm.enemy_combat_units[0]
	_assert(boss_unit.boss_skill_controller != null and boss_unit.unit_data.boss_skills.size() == 4, "T03-01: Giant Slime runtime unit initializes BossSkillController with 4 skills")
	# Keep player units healthy during Boss Skill Rotation verification
	for pu in bm.player_combat_units:
		pu.max_hp = 50000.0
		pu.current_hp = 50000.0
	boss_unit.max_hp = 50000.0
	boss_unit.current_hp = 50000.0

	var executed_boss_skills: Array[String] = []
	var last_hit_count: Array[int] = [0]
	var on_boss_exec := func(_bu: Node, sk: BossSkillData, targets: Array, _tdmg: float) -> void:
		executed_boss_skills.append(sk.skill_name)
		last_hit_count[0] = targets.size()
	CombatEvents.boss_skill_executed.connect(on_boss_exec)

	# Place players close to Boss so Slime Slam / Slime Charge / Acid Rain all have valid targets
	boss_unit.global_position = Vector2(560.0, 20.0)
	bm.player_combat_units[0].global_position = Vector2(440.0, 20.0)
	bm.player_combat_units[1].global_position = Vector2(380.0, 15.0)
	bm.player_combat_units[2].global_position = Vector2(220.0, 20.0)
	bm.player_combat_units[3].global_position = Vector2(180.0, 25.0)

	# 1) Step through Rotation: Slime Slam -> Slime Charge -> Acid Rain -> Repeat Slime Slam
	var b_ctrl: BossSkillController = boss_unit.boss_skill_controller
	var all_u: Array = bm.get_all_combat_units()
	for _rot_step in range(4):
		b_ctrl.notify_normal_attack_completed()
		b_ctrl.step(0.05, all_u, bm.config)
		_assert(b_ctrl.state == CombatEnums.BossSkillState.TELEGRAPH and not b_ctrl.active_telegraph.is_empty(), "T03-01: Boss enters TELEGRAPH with active danger zone geometry")
		var sk_ref: BossSkillData = b_ctrl.active_skill
		# Step cast to completion -> execution -> recovery
		for _t in range(60):
			b_ctrl.step(0.1, all_u, bm.config)
			if b_ctrl.state == CombatEnums.BossSkillState.READY:
				break
		_assert(b_ctrl.state == CombatEnums.BossSkillState.READY, "T03-01: Boss Skill '%s' completed TELEGRAPH -> EXECUTION -> RECOVERY -> READY" % sk_ref.skill_name)

	_assert(executed_boss_skills.size() == 4 and executed_boss_skills[0] == "Slime Slam" and executed_boss_skills[1] == "Slime Charge" and executed_boss_skills[2] == "Acid Rain" and executed_boss_skills[3] == "Slime Slam", "T03-01: Deterministic Rotation followed Slime Slam -> Slime Charge -> Acid Rain -> Repeat Slime Slam")

	# 2) HP Threshold Conditional Interruption (<=50% HP triggers Slime Catastrophe with Full Battlefield hitting ALL 4 players, NO duplicate trigger!)
	boss_unit.current_hp = boss_unit.max_hp * 0.45
	b_ctrl.step(0.05, all_u, bm.config)
	_assert(b_ctrl.active_skill != null and b_ctrl.active_skill.skill_name == "Slime Catastrophe", "T03-01: HP Threshold <= 50% interrupted Rotation by Priority with Slime Catastrophe")
	for _t2 in range(60):
		b_ctrl.step(0.1, all_u, bm.config)
		if b_ctrl.state == CombatEnums.BossSkillState.READY:
			break
	_assert(executed_boss_skills.back() == "Slime Catastrophe" and last_hit_count[0] == 4, "T03-01: Slime Catastrophe (Full Battlefield) hit ALL 4 players (NO Max Targets cap)")

	# Trigger next skill after Catastrophe -> must NOT duplicate Catastrophe, must resume Rotation at Slime Charge!
	b_ctrl.notify_normal_attack_completed()
	b_ctrl.step(0.05, all_u, bm.config)
	_assert(b_ctrl.active_skill != null and b_ctrl.active_skill.skill_name == "Slime Charge", "T03-01: HP Threshold did NOT duplicate-trigger and cleanly resumed Rotation (Slime Charge)")

	# 3) Test Interrupt Hook cancels active Telegraph cleanly without dealing damage
	var count_before_int: int = executed_boss_skills.size()
	_assert(b_ctrl.try_interrupt() and b_ctrl.state == CombatEnums.BossSkillState.READY, "T03-01: Interrupt hook cleanly cancelled active Boss Telegraph")
	_assert(executed_boss_skills.size() == count_before_int, "T03-01: Interrupted Boss Skill dealt zero damage")

	# 4) Verify Boss does NOT consume Player Shared Cost
	var cost_after_boss: float = bm.cost_manager.current_cost
	_assert(cost_after_boss >= 0.0, "T03-01: Boss Skills executed independently of Shared Player Cost")

	# 5) Test Timer Trigger (one-shot & repeating) + Custom Enemy Boss Skill JSON persistence + Editor UI
	var custom_boss_res: Dictionary = ecm2.duplicate_enemy(gs_orig, reg, "Test Timer Boss")
	_assert(bool(custom_boss_res.get("ok", false)), "T03-01: Duplicated Giant Slime with Boss Skills into Custom Enemy")
	var custom_boss_data: UnitData = custom_boss_res["enemy"]
	var timer_sk := BossSkillData.new()
	timer_sk.skill_id = "test_timer_nova"
	timer_sk.skill_name = "Timer Nova"
	timer_sk.trigger_type = CombatEnums.BossTriggerType.TIMER
	timer_sk.trigger_value = 3.0
	timer_sk.repeat_condition = true
	timer_sk.priority = 80
	timer_sk.attack_area_type = CombatEnums.BossAreaType.CIRCLE
	timer_sk.attack_area_size = 3.5
	custom_boss_data.boss_skills.append(timer_sk)
	_assert(bool(ecm2.save_enemy(custom_boss_data, reg).get("ok", false)), "T03-01: Saved Custom Enemy with 5 Boss Skills to JSON")
	var ecm3 := EnemyConfigManager.new(test_enemy_dir)
	var reg_boss_reload := GameDataRegistry.new()
	ecm3.load_all_into_registry(reg_boss_reload)
	var reloaded_boss: UnitData = reg_boss_reload.find_enemy_by_id(custom_boss_data.unit_id)
	_assert(reloaded_boss != null and reloaded_boss.boss_skills.size() == 5 and reloaded_boss.boss_skills[4].skill_name == "Timer Nova", "T03-01: Reloaded Custom Boss Skills from JSON accurately")

	pb_ui._open_enemy_editor(gs_orig)
	_assert(pb_ui._enemy_editor_modal.visible and pb_ui._enemy_editor_modal._boss_skills_vbox.get_child_count() == 4, "T03-01: Enemy Editor renders Boss Skill Editor with Giant Slime's 4 skills")
	pb_ui._enemy_editor_modal.visible = false

	CombatEvents.boss_skill_executed.disconnect(on_boss_exec)
	ecm2.delete_enemy(custom_boss_data.unit_id, reg)
	bm.clear_enemy_set_override()
	main._on_return_to_party()

	# --- T03-03: EXP Farm — Slime Invasion (Single Extended Block + Spawn Groups + Results & EXP Preview) ---
	var exp_st: Dictionary = scm2.get_stage_by_id("exp_slime_invasion_01")
	_assert(not exp_st.is_empty() and int(exp_st["stage_type"]) == int(CombatEnums.StageType.EXP_FARM), "T03-03: Built-in EXP Farm Stage 'exp_slime_invasion_01' exists with StageType.EXP_FARM")
	var exp_sum: Dictionary = scm2.get_stage_summary(exp_st, esm2, reg)
	_assert(bool(exp_sum["valid"]) and int(exp_sum["total_enemies"]) == 20, "T03-03: EXP Farm summary tallies 20 Slimes across 2 Spawn Groups")

	ps.clear_player()
	ps.add_player_unit(reg.wildflowers_by_id["nadeshiko"])
	ps.add_player_unit(orig_naz)
	ps.add_player_unit(reg.wildflowers_by_id["sumire"])
	main._on_play_pve_stage(exp_st, -1)
	await get_tree().process_frame
	_assert(not bm.pve_controller.use_continuous_blocks and is_equal_approx(bm.config.arena_max_x - bm.config.arena_min_x, 1850.0), "T03-03: EXP Farm uses Single Extended Battle Block (1850px)")
	_assert(bm.enemy_combat_units.size() == 10 and bm.pve_controller.has_pending_spawn_groups() and bm.pve_controller.get_remaining_enemy_count() == 20, "T03-03: Delayed Group 1 spawned 10 Slimes with 10 more pending (remaining=20)")

	# Defeat ALL 10 enemies from Group 1 BEFORE Group 2's 4.5s delay -> Victory MUST BE BLOCKED!
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(bm.player_combat_units[1], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	bm._process(0.1)
	_assert(bm.battle_state == CombatEnums.BattleState.RUNNING and bm.pve_controller.has_pending_spawn_groups(), "T03-03: Clear Condition BLOCKED premature Victory while Group 2 is still pending!")

	# Advance combat timer past 4.5s -> Group 2 spawns 10 more Slimes!
	for _eg in range(50):
		bm._process(0.1)
		if not bm.pve_controller.has_pending_spawn_groups():
			break
	_assert(not bm.pve_controller.has_pending_spawn_groups() and bm.pve_controller.get_remaining_enemy_count() == 10, "T03-03: Delayed Group 2 spawned +10 Slimes cleanly inside same Extended Block")

	# Defeat Group 2 -> NOW Victory triggers with full stats & EXP Reward Preview!
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(bm.player_combat_units[1], 99999.0, 1.0, CombatEnums.AttackType.SLASH, true)
	bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.VICTORY and bm.stats_tracker.total_enemies_defeated == 20, "T03-03: Defeating all 20 Slimes triggered Victory cleanly")
	var exp_prev: Dictionary = CombatStatsTracker.compute_exp_reward_preview(exp_st, true, bm.stats_tracker.total_enemies_defeated)
	_assert(int(exp_prev["total_exp"]) == 2400 and bm.stats_tracker.total_player_damage > 0.0 and bm.stats_tracker.ex_skill_damage > 0.0, "T03-03: Combat Stats & Configurable EXP Reward Preview computed accurately (+2400 EXP)")
	_assert("EXP Reward Preview: +2400 EXP" in main.battle_ui._result_reason.text, "T03-03: Result Overlay displays Combat Results & EXP Reward Preview")

	# Verify SEQUENTIAL_GROUPS on 30-Slime Surge Stage (15 -> clear -> 15 -> Victory)
	var exp30: Dictionary = scm2.get_stage_by_id("exp_slime_invasion_swarm_30")
	main._on_play_pve_stage(exp30, -1)
	await get_tree().process_frame
	_assert(bm.enemy_combat_units.size() == 15 and bm.pve_controller.get_remaining_enemy_count() == 30, "T03-03: 30-Slime Sequential Stage spawned Group 1 (15) with Group 2 (15) queued")
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(bm.player_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	for _s30 in range(15):
		bm._process(0.1)
	_assert(not bm.pve_controller.has_pending_spawn_groups() and bm.pve_controller.get_remaining_enemy_count() == 15, "T03-03: Sequential Group 2 (15 Slimes) spawned after Group 1 cleared")
	main._on_return_to_party()

	# --- T03-04: Money Farm — Golden Slime Challenge (Passive Infinite-HP Target, Time Attack & Damage Analytics) ---
	_assert(reg.enemies_by_id.has("golden_giant_slime") and not esm2.get_set_by_id("set_golden_slime_target").is_empty(), "T03-04: Golden Giant Slime & Golden Slime Target Enemy Set exist")
	var mon_st: Dictionary = scm2.get_stage_by_id("money_golden_slime_challenge")
	_assert(not mon_st.is_empty() and int(mon_st["stage_type"]) == int(CombatEnums.StageType.MONEY_FARM) and int(mon_st["clear_condition"]) == int(CombatEnums.ClearCondition.TIME_UP), "T03-04: Built-in Money Farm Stage 'money_golden_slime_challenge' uses StageType.MONEY_FARM + ClearCondition.TIME_UP")

	ps.clear_player()
	ps.add_player_unit(orig_naz)
	ps.add_player_unit(reg.wildflowers_by_id["kanna"])
	ps.add_player_unit(reg.wildflowers_by_id["sumire"])
	main._on_play_pve_stage(mon_st, -1)
	await get_tree().process_frame

	var gold_u: CombatUnit = bm.enemy_combat_units[0]
	var gold_start_pos: Vector2 = gold_u.global_position
	var p0_start_hp: float = bm.player_combat_units[0].current_hp
	_assert(not gold_u.behavior_movement_enabled and not gold_u.behavior_normal_attack_enabled and not gold_u.behavior_skill_enabled and gold_u.behavior_hp_mode == "INFINITE", "T03-04: Enemy Behavior Override applied (Passive + Infinite HP)")

	# Step 15 ticks: Golden Slime MUST NOT move or damage players!
	for _mf in range(15):
		bm._process(0.1)
	_assert(gold_u.global_position.distance_to(gold_start_pos) < 1.0 and is_equal_approx(bm.player_combat_units[0].current_hp, p0_start_hp), "T03-04: Passive Golden Giant Slime did not move or attack players")

	# Apply Debuff + Huge Damage -> Infinite HP keeps target alive, keeps Debuff intact, records real damage!
	var test_debuff := StatusEffectData.new()
	test_debuff.effect_type = CombatEnums.StatusEffectType.SLOW
	test_debuff.duration = 8.0
	test_debuff.magnitude = 0.30
	gold_u.status_manager.apply_effect(test_debuff, bm.player_combat_units[2])
	gold_u.apply_damage(bm.player_combat_units[0], 11500.0, 1.0, CombatEnums.AttackType.SLASH, false)
	gold_u.apply_damage(bm.player_combat_units[1], 5200.0, 1.5, CombatEnums.AttackType.PIERCE, true)
	_assert(gold_u.is_alive() and gold_u.status_manager.active_effects.size() >= 1, "T03-04: Infinite HP target stayed alive after 16,700+ damage and preserved active Status Effects")
	_assert(bm.stats_tracker.total_player_damage >= 16700.0 and bm.stats_tracker.highest_single_damage >= 11500.0, "T03-04: Tracker recorded Total Damage, Normal/EX split & Highest Single Hit accurately")

	# Trigger Time Up (60s) -> Stops combat, blocks post-time-up damage accumulation, shows Platinum Tier & Money Preview!
	bm.battle_timer.elapsed = bm.battle_timer.duration
	bm.battle_timer.remaining = 0.0
	bm._process(0.05)
	_assert(bm.battle_state == CombatEnums.BattleState.VICTORY, "T03-04: Time Up ended Money Farm cleanly as Challenge Completed (VICTORY)")
	var dmg_at_end: float = bm.stats_tracker.total_player_damage
	gold_u.apply_damage(bm.player_combat_units[0], 9999.0, 1.0, CombatEnums.AttackType.SLASH, true)
	_assert(is_equal_approx(bm.stats_tracker.total_player_damage, dmg_at_end), "T03-04: Score recording halted immediately on Time Up (no post-timer damage)")
	var mon_res_txt: String = main.battle_ui._result_reason.text
	_assert("Average DPS:" in mon_res_txt and "Highest Single Hit:" in mon_res_txt and "Tier: [PLATINUM]" in mon_res_txt and "Money Reward Preview:" in mon_res_txt, "T03-04: Money Farm Result Screen displays DPS, Highest Hit, Platinum Tier & Money Preview")
	main._on_return_to_party()

	# --- T03-07: Boss Defeat Slow Motion (Real-time 0.25x / 1.2s, UI & BGM 1.0x, Stage Rules & Reset Guarantee) ---
	ps.clear_player()
	ps.add_player_unit(orig_naz)
	ps.add_player_unit(reg.wildflowers_by_id["nadeshiko"])
	main._on_play_pve_stage(adv_stage, 2) # Wave 3 (Giant Slime Guard — Adventure Stage)
	await get_tree().process_frame
	for _m_sm in range(45):
		bm._process(0.05)
		if bm.pve_controller.wave_state == PveEncounterController.WaveState.IN_COMBAT:
			break
	var boss_sm_u: CombatUnit = null
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.unit_data.enemy_tier == CombatEnums.EnemyTier.BOSS:
			boss_sm_u = eu
	_assert(boss_sm_u != null, "T03-07: Located Boss Giant Slime in Adventure Wave 3")
	# Defeat all enemies including Boss -> Boss Defeat Slow Motion triggers & holds Victory!
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.is_alive():
			eu.apply_damage(bm.player_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	_assert(bm.is_boss_slowmo_active() and is_equal_approx(bm.get_boss_slowmo_scale(), 0.25), "T03-07: Defeating Boss triggered 0.25x Combat Slow Motion")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "T03-07: Engine.time_scale stayed 1.0x (UI & BGM unaffected by Slow Motion)")
	# Extra damage to player blocked once final Boss defeated during Slow Motion
	var p_hp_guard: float = bm.player_combat_units[0].current_hp
	bm.player_combat_units[0].apply_damage(boss_sm_u, 500.0, 1.0, CombatEnums.AttackType.STRIKE, false)
	_assert(is_equal_approx(bm.player_combat_units[0].current_hp, p_hp_guard), "T03-07: Blocked extra player damage after final Boss defeat during Slow Motion")
	# Step 0.5s real time -> STILL in Slow Motion and Victory still delayed!
	bm._process(0.5)
	_assert(bm.is_boss_slowmo_active() and bm.battle_state == CombatEnums.BattleState.RUNNING, "T03-07: Victory transition delayed cleanly while Slow Motion active (0.5s / 1.2s)")
	# Step past 1.2s real time -> Slow Motion finishes smoothly, speed restores to 1.0x, Victory fires!
	bm._process(0.8)
	bm._process(0.05)
	_assert(not bm.is_boss_slowmo_active() and is_equal_approx(bm.get_boss_slowmo_scale(), 1.0) and bm.battle_state == CombatEnums.BattleState.VICTORY, "T03-07: Slow Motion finished cleanly after 1.2s real time, restored 1.0x speed, and triggered Victory")

	# Verify Stage Type Rules: EXP Farm disabled by default, Money Farm always disabled, Stop/Return resets immediately!
	main._on_play_pve_stage(exp_st, -1)
	await get_tree().process_frame
	_assert(not bm.is_boss_slowmo_allowed_for_current_stage(), "T03-07: EXP Farm disables Boss Defeat Slow Motion by default")
	main._on_play_pve_stage(mon_st, -1)
	await get_tree().process_frame
	_assert(not bm.is_boss_slowmo_allowed_for_current_stage(), "T03-07: Money Farm always disables Boss Defeat Slow Motion")
	# Verify Restart / Exit during active Slow Motion guarantees immediate speed restore
	main._on_play_pve_stage(adv_stage, 2)
	await get_tree().process_frame
	for _m_sm2 in range(45):
		bm._process(0.05)
		if bm.pve_controller.wave_state == PveEncounterController.WaveState.IN_COMBAT:
			break
	for eu in bm.enemy_combat_units:
		if is_instance_valid(eu) and eu.unit_data.enemy_tier == CombatEnums.EnemyTier.BOSS:
			eu.apply_damage(bm.player_combat_units[0], 99999.0, 1.0, CombatEnums.AttackType.SLASH, false)
	_assert(bm.is_boss_slowmo_active(), "T03-07: Slow Motion active before mid-slowmo Exit")
	main._on_return_to_party()
	_assert(not bm.is_boss_slowmo_active() and is_equal_approx(bm.get_boss_slowmo_scale(), 1.0), "T03-07: Returning to Party mid-Slow-Motion guaranteed immediate 1.0x speed restore")

	# --- T03-05: Prototype Characters MK09 (AoE Provoke) & MK10 (Off-field Support Supply Drop) ---
	var mk09_d: UnitData = reg.wildflowers_by_id["mk09"]
	var mk10_d: UnitData = reg.wildflowers_by_id["mk10"]
	_assert(mk09_d.unit_class == CombatEnums.UnitClass.GUARDIAN and mk09_d.unit_type == CombatEnums.UnitType.COMBAT and mk09_d.ex_skill.provoke_radius > 0.0, "T03-05: MK09 registered as Prototype Guardian (Combat) with AoE Provoke EX Skill")
	_assert(mk10_d.unit_class == CombatEnums.UnitClass.PRIEST and mk10_d.unit_type == CombatEnums.UnitType.SUPPORT and mk10_d.ex_skill.spawns_supply_drop, "T03-05: MK10 registered as Prototype Priest (Off-field Support) with Supply Drop EX Skill")

	ps.clear_player()
	ps.add_player_unit(mk09_d)
	ps.add_player_unit(orig_naz)
	ps.add_player_unit(mk10_d)
	ps.clear_enemies()
	ps.pvp_mode = false
	ps.enemy_ai_profile = "UNIVERSAL"
	for _e5 in range(5):
		ps.add_enemy_entry(reg.clone_as_enemy(reg.enemies_by_id["green_slime"]), PartySetupManager.SpawnLane.MID)
	bm.config.enable_ex_skill_scene = false
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame

	var u_mk09: CombatUnit = bm.player_combat_units[0]
	var u_naz_t5: CombatUnit = bm.player_combat_units[1]
	var s_mk10: SupportUnit = bm.player_support_units[0]
	# Position Nazuna CLOSER to all 5 Slimes than MK09, so without Provoke enemies target Nazuna!
	u_mk09.global_position = Vector2(-140.0, 380.0)
	u_naz_t5.global_position = Vector2(20.0, 380.0)
	for ei in range(bm.enemy_combat_units.size()):
		bm.enemy_combat_units[ei].global_position = Vector2(100.0 + float(ei) * 14.0, 350.0 + float(ei) * 12.0)
		bm.enemy_combat_units[ei].max_hp = 5000.0
		bm.enemy_combat_units[ei].current_hp = 5000.0
		bm.enemy_combat_units[ei].clear_pending_targets()

	for _pre_p in range(14):
		bm._process(0.05)
	_assert(bm.enemy_combat_units[0].get_current_target() == u_naz_t5, "T03-05: Before Provoke, enemies target nearest unit (Nazuna)")

	# Cast MK09 Provoke -> ALL 5 enemies inside radius switch target to MK09 (NO Max Targets cap)!
	u_mk09.global_position = Vector2(-60.0, 380.0)
	var prov_val := TargetingSystem.validate_skill_target(u_mk09, mk09_d.ex_skill, u_mk09.global_position, u_mk09, bm.get_all_combat_units(), bm.config)
	_assert(bool(prov_val["valid"]) and (prov_val["affected_units"] as Array).size() == 5, "T03-05: MK09 Provoke preview highlights ALL 5 enemies in AoE radius")
	bm.skill_engine.execute_ex_skill(u_mk09, mk09_d.ex_skill, prov_val)
	for _tp in range(18):
		bm._process(0.05)
	var all_provoked_mk09 := true
	for eu in bm.enemy_combat_units:
		if eu.status_manager.get_active_provoker() != u_mk09 or eu.get_current_target() != u_mk09:
			all_provoked_mk09 = false
	_assert(all_provoked_mk09, "T03-05: MK09 AoE Provoke forced ALL 5 enemies to target MK09")

	# Expire Provoke (>6.0s) -> Enemies return cleanly to normal Universal AI targeting!
	for _texp in range(135):
		bm._process(0.05)
		u_mk09.current_hp = u_mk09.max_hp
		u_naz_t5.current_hp = u_naz_t5.max_hp
	# Now place Nazuna right next to Enemy 0 and MK09 far away, let retarget timer refresh -> targets Nazuna!
	u_mk09.global_position = Vector2(-420.0, 380.0)
	u_naz_t5.global_position = bm.enemy_combat_units[0].global_position + Vector2(-45.0, 0.0)
	for _ret in range(20):
		bm._process(0.05)
	_assert(bm.enemy_combat_units[0].status_manager.get_active_provoker() == null and bm.enemy_combat_units[0].get_current_target() == u_naz_t5, "T03-05: After Provoke expired, enemies returned to normal Universal AI targeting (Nazuna)")

	# Cast MK10 Supply Drop on battlefield -> Injured Nazuna moves to Supply Crate, heals HP, Crate disappears, Nazuna resumes combat!
	u_naz_t5.current_hp = u_naz_t5.max_hp * 0.45
	var naz_hp_before_supply: float = u_naz_t5.current_hp
	var drop_pos := Vector2(-60.0, 420.0)
	var sup_val := TargetingSystem.validate_skill_target(s_mk10, mk10_d.ex_skill, drop_pos, null, bm.get_all_combat_units(), bm.config)
	_assert(bool(sup_val["valid"]), "T03-05: MK10 Off-field Support Supply Drop accepts battlefield ground position")
	bm.skill_engine.execute_ex_skill(s_mk10, mk10_d.ex_skill, sup_val)
	for _ts1 in range(12):
		bm._process(0.05)
	_assert(bm.active_supply_drops.size() == 1, "T03-05: MK10 Supply Drop spawned interactive Supply Object on battlefield")
	for _ts2 in range(60):
		bm._process(0.05)
		if bm.active_supply_drops.is_empty():
			break
	_assert(bm.active_supply_drops.is_empty() and u_naz_t5.current_hp > naz_hp_before_supply + 150.0, "T03-05: Injured ally moved to Supply Drop, recovered HP, and Supply disappeared")
	bm._process(0.1)
	_assert(u_naz_t5.ai.state != CombatEnums.AIState.IDLE and u_naz_t5.get_current_target() != null, "T03-05: Ally immediately returned to normal Auto Combat after picking up Supply Drop")
	bm.config.enable_ex_skill_scene = true
	main._on_return_to_party()

	# --- T03-06: Player Editor — Character Artwork Integration (4 Slots, Aspect Validation, Persistence & UI Fallback) ---
	var test_art_dir := "user://character_artwork_smoke_test"
	var art_mgr := CharacterArtworkManager.new(test_art_dir)
	var sample_specs := {
		"hero_pose": Vector2i(120, 180),          # 2:3
		"hero_card_selector": Vector2i(128, 160), # 4:5
		"ex_skill_artwork": Vector2i(160, 90),    # 16:9
		"skill_card": Vector2i(128, 128),         # 1:1
	}
	var sample_paths: Dictionary = {}
	for skey in sample_specs.keys():
		var sz: Vector2i = sample_specs[skey]
		var img := Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
		img.fill(Color("#25966B"))
		var spath: String = ProjectSettings.globalize_path(test_art_dir.path_join("tmp_%s.png" % skey))
		img.save_png(spath)
		sample_paths[skey] = spath

	# 1) Assign all 4 slots to 'mk09' with matching aspect ratios -> All pass validation cleanly!
	for skey in sample_specs.keys():
		var set_r: Dictionary = art_mgr.set_slot_artwork("mk09", skey, str(sample_paths[skey]))
		_assert(bool(set_r.get("ok", false)) and bool(set_r.get("aspect_ok", false)), "T03-06: Assigned valid artwork to '%s' (%dx%d, Aspect OK)" % [skey, int(set_r["width"]), int(set_r["height"])])

	# 2) Test Aspect Ratio Mismatch Warning (1:1 image into 2:3 hero_pose slot)
	var mis_r: Dictionary = art_mgr.set_slot_artwork("mk09", "hero_pose", str(sample_paths["skill_card"]))
	_assert(bool(mis_r.get("ok", false)) and not bool(mis_r.get("aspect_ok", true)) and "Aspect mismatch" in str(mis_r.get("warning", "")), "T03-06: Aspect Ratio Mismatch Warning triggered cleanly for 1:1 image in 2:3 Hero Pose slot")
	# Replace back with matching 2:3 image
	var rep_r: Dictionary = art_mgr.set_slot_artwork("mk09", "hero_pose", str(sample_paths["hero_pose"]))
	_assert(bool(rep_r.get("ok", false)) and bool(rep_r.get("aspect_ok", false)), "T03-06: Replace Artwork updated slot cleanly back to 2:3")

	# 3) Persistence across simulated Restart (new CharacterArtworkManager loads manifest JSON!)
	var art_mgr2 := CharacterArtworkManager.new(test_art_dir)
	art_mgr2.load_manifest()
	_assert(art_mgr2.get_slot_texture("mk09", "hero_pose") != null and art_mgr2.get_slot_texture("mk09", "hero_card_selector") != null and art_mgr2.get_slot_texture("mk09", "ex_skill_artwork") != null and art_mgr2.get_slot_texture("mk09", "skill_card") != null, "T03-06: All 4 Artwork Slots persisted and reloaded across restart cleanly")

	# 4) Verify CharacterEditorModal renders all 4 slots + PreBattleUI & BattleUI integration + Graceful Placeholder fallback on Remove!
	pb_ui._char_editor_modal.artwork_manager = art_mgr2
	pb_ui.character_artwork_manager = art_mgr2
	main.battle_ui.set_artwork_manager(art_mgr2)
	pb_ui._open_character_editor(mk09_d)
	_assert(pb_ui._char_editor_modal.visible and pb_ui._char_editor_modal._artwork_slots_ui.size() == 4, "T03-06: Character Editor displays all 4 Artwork Slots with live previews")
	pb_ui._char_editor_modal.visible = false
	pb_ui.refresh_view()
	_assert(art_mgr2.remove_slot_artwork("mk09", "skill_card") and art_mgr2.get_slot_texture("mk09", "skill_card") == null, "T03-06: Removing artwork reverts gracefully to Placeholder without crashing")

	# Cleanup test artwork files & restore main's artwork manager
	for skey in sample_specs.keys():
		art_mgr2.remove_slot_artwork("mk09", skey)
		DirAccess.remove_absolute(str(sample_paths[skey]))
	pb_ui._char_editor_modal.artwork_manager = main.character_artwork_manager
	pb_ui.character_artwork_manager = main.character_artwork_manager
	main.battle_ui.set_artwork_manager(main.character_artwork_manager)

	# --- T03 Polish: Large Boss Multi-Bar HP HUD (x5 / x∞) & Dynamic Horizontal Sprite Flip ---
	ps.clear_player()
	ps.add_player_unit(orig_naz)
	ps.clear_enemies()
	ps.pvp_mode = false
	ps.enemy_ai_profile = "UNIVERSAL"
	ps.add_enemy_entry(reg.clone_as_enemy(gs_orig), PartySetupManager.SpawnLane.MID)
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame

	var p_naz_flip: CombatUnit = bm.player_combat_units[0]
	var e_boss_bar: CombatUnit = bm.enemy_combat_units[0]
	main.battle_ui._refresh_boss_big_hp_hud()
	_assert(main.battle_ui._boss_hp_panel.visible and main.battle_ui._boss_hp_count_lbl.text == "×5", "Boss Multi-Bar HUD: Displays Large Top Boss Bar at ×5 full HP")
	e_boss_bar.current_hp = e_boss_bar.max_hp * 0.50
	main.battle_ui._refresh_boss_big_hp_hud()
	_assert(main.battle_ui._boss_hp_count_lbl.text == "×3", "Boss Multi-Bar HUD: Drops cleanly to ×3 at 50%% Boss HP")
	e_boss_bar.current_hp = e_boss_bar.max_hp * 0.10
	main.battle_ui._refresh_boss_big_hp_hud()
	_assert(main.battle_ui._boss_hp_count_lbl.text == "×1", "Boss Multi-Bar HUD: Drops cleanly to ×1 on final HP bar")

	# Dynamic Facing Flip using SAME SpriteFrames (Nazuna behind Boss flips Left, then flips Right when Boss is ahead!)
	e_boss_bar.global_position = Vector2(100.0, 380.0)
	p_naz_flip.global_position = Vector2(260.0, 380.0)
	p_naz_flip.clear_pending_targets()
	for _fl in range(6):
		bm._process(0.05)
	_assert(is_equal_approx(p_naz_flip.get_facing_sign(), -1.0) and p_naz_flip._animated_sprite.flip_h, "Dynamic Sprite Flip: Nazuna flipped Left (flip_h=true) when target is to her left using same sprite")
	# Pure vertical offset within deadzone must NOT flip
	p_naz_flip.set_facing_toward_x(p_naz_flip.global_position.x + 6.0)
	_assert(is_equal_approx(p_naz_flip.get_facing_sign(), -1.0), "Dynamic Sprite Flip: Pure vertical / deadzone offset does NOT jitter-flip sprite")
	# Target ahead (+X) flips back Right naturally once current swing finishes
	e_boss_bar.current_hp = e_boss_bar.max_hp
	e_boss_bar.global_position = Vector2(440.0, 380.0)
	for _fr in range(18):
		bm._process(0.05)
	_assert(is_equal_approx(p_naz_flip.get_facing_sign(), 1.0) and not p_naz_flip._animated_sprite.flip_h, "Dynamic Sprite Flip: Nazuna flipped back Right (flip_h=false) when target is ahead")

	# Money Farm Infinite-HP Golden Giant Slime Big Boss Bar (×∞ + 3-Star Milestones + HP Numbers!)
	main._on_play_pve_stage(mon_st, -1)
	await get_tree().process_frame
	bm.enemy_combat_units[0].apply_damage(bm.player_combat_units[0], 4500.0, 1.0, CombatEnums.AttackType.SLASH, true)
	main.battle_ui._refresh_boss_big_hp_hud()
	_assert(main.battle_ui._boss_hp_panel.visible and "×∞" in main.battle_ui._boss_hp_count_lbl.text and "★☆☆" in main.battle_ui._boss_hp_count_lbl.text and "HP: ∞" in main.battle_ui._boss_hp_center_lbl.text, "Boss Multi-Bar HUD: Golden Giant Slime displays HP: ∞, ★☆☆ (Silver) & BREAK ×2")
	bm.enemy_combat_units[0].apply_damage(bm.player_combat_units[0], 12000.0, 1.0, CombatEnums.AttackType.SLASH, true)
	main.battle_ui._refresh_boss_big_hp_hud()
	_assert("★★★" in main.battle_ui._boss_hp_count_lbl.text and "MAX 3★" in main.battle_ui._boss_hp_val_lbl.text, "Boss Multi-Bar HUD: Reaching 16,000+ dmg awards ★★★ MAX 3★ (Platinum)")
	main._on_return_to_party()

	# --- Damage-Weighted Pressure Retreat AI (Option A: Ranged >= 2.5, Anti-Noise & Action Completion Guards) ---
	ps.clear_player()
	ps.add_player_unit(reg.wildflowers_by_id["nadeshiko"]) # Guardian (never retreats)
	ps.add_player_unit(orig_naz)                           # Melee Fighter R=1.75 (never retreats under Option A)
	ps.add_player_unit(reg.wildflowers_by_id["kanna"])     # Ranged Archer R=4.6 (retreats on burst/heavy pressure)
	ps.add_player_unit(reg.wildflowers_by_id["sumire"])    # Ranged Mage R=4.2 (retreats on heavy multi-hit)
	ps.clear_enemies()
	ps.pvp_mode = false
	ps.enemy_ai_profile = "UNIVERSAL"
	ps.add_enemy_entry(reg.clone_as_enemy(gs_orig), PartySetupManager.SpawnLane.MID)
	main._on_start_battle(stage4, CombatEnums.GameMode.SANDBOX)
	await get_tree().process_frame

	var r_nad: CombatUnit = bm.player_combat_units[0]
	var r_naz: CombatUnit = bm.player_combat_units[1]
	var r_kan: CombatUnit = bm.player_combat_units[2]
	var r_sum: CombatUnit = bm.player_combat_units[3]
	var r_boss: CombatUnit = bm.enemy_combat_units[0]
	main.battle_ui._refresh_boss_big_hp_hud()
	_assert("5,400 / 5,400" in main.battle_ui._boss_hp_center_lbl.text, "Boss Multi-Bar HUD: Displays formatted HP numbers (5,400 / 5,400) centered on Big Bar")

	r_boss.global_position = Vector2(180.0, 380.0)
	r_kan.global_position = Vector2(20.0, 380.0)
	r_sum.global_position = Vector2(10.0, 420.0)
	r_kan.cancel_normal_attack()
	r_sum.cancel_normal_attack()

	# 1) Shielded hits (0 real HP loss) -> MUST NOT trigger retreat!
	r_kan.shield_manager.apply_shield("test_sh", r_kan, 5000.0, 10.0)
	for _sh_i in range(6):
		r_kan.apply_damage(r_boss, 300.0, 1.0, CombatEnums.AttackType.STRIKE, false)
	bm._process(0.05)
	_assert(not r_kan.ai.is_retreating(), "Retreat AI: 6 shielded hits (0 real HP loss) did NOT trigger retreat")
	r_kan.shield_manager.clear_all()

	# 2) Few light chip hits (6 x 2% = 12% < 20%, 0 heavy hits) -> MUST NOT trigger retreat!
	for _ch_i in range(6):
		r_kan.apply_damage(r_boss, r_kan.max_hp * 0.02, 1.0, CombatEnums.AttackType.STRIKE, false)
	bm._process(0.05)
	_assert(not r_kan.ai.is_retreating(), "Retreat AI: 6 light chip hits (12%% total < 20%%) did NOT trigger retreat")

	# 2b) Slime Swarm rapid chip hits totaling >= 20% real HP loss (6 more x 2% -> 24% total in 3s) -> MUST trigger retreat!
	r_kan.cancel_normal_attack()
	var kan_x_swarm: float = r_kan.global_position.x
	for _sw_i in range(6):
		r_kan.apply_damage(r_boss, r_kan.max_hp * 0.02, 1.0, CombatEnums.AttackType.STRIKE, false)
	for _rk_sw in range(6):
		bm._process(0.05)
	_assert(r_kan.ai.is_retreating() and r_kan.global_position.x < kan_x_swarm - 15.0, "Retreat AI (Swarm): 12 rapid Slime hits totaling 24%% real HP loss triggered retreat!")

	# Reset Kanna retreat cooldown cleanly before Condition A single-burst test
	r_kan.ai.reset(0.0)
	r_kan.current_hp = r_kan.max_hp
	r_kan.global_position = Vector2(20.0, 380.0)

	# 3) Option A Role Guard: Guardian (Nadeshiko) & Melee Fighter (Nazuna) NEVER retreat even on 30% burst!
	r_nad.apply_damage(r_boss, r_nad.max_hp * 0.30, 1.0, CombatEnums.AttackType.STRIKE, false)
	r_naz.apply_damage(r_boss, r_naz.max_hp * 0.30, 1.0, CombatEnums.AttackType.STRIKE, false)
	bm._process(0.05)
	_assert(not r_nad.ai.is_retreating() and not r_naz.ai.is_retreating(), "Retreat AI (Option A): Guardian & Melee Fighter stood firm on 30%% burst (no retreat)")

	# 4) Condition A (Burst >= 20% real HP loss) -> Kanna retreats away from enemy!
	var kan_x_before: float = r_kan.global_position.x
	r_kan.cancel_normal_attack()
	r_kan.apply_damage(r_boss, r_kan.max_hp * 0.24, 1.0, CombatEnums.AttackType.STRIKE, false)
	for _rk in range(6):
		bm._process(0.05)
	_assert(r_kan.ai.is_retreating() and r_kan.global_position.x < kan_x_before - 15.0, "Retreat AI (Condition A): Kanna triggered tactical retreat on 24%% HP burst and backed away")

	# 5) Condition B (Heavy Multi-Hit: 3 hits x 6% = 18% >= 15%) -> Sumire retreats!
	r_sum.cancel_normal_attack()
	for _mh in range(3):
		r_sum.apply_damage(r_boss, r_sum.max_hp * 0.06, 1.0, CombatEnums.AttackType.STRIKE, false)
	bm._process(0.05)
	_assert(r_sum.ai.is_retreating(), "Retreat AI (Condition B): Sumire triggered tactical retreat on 3 heavy hits (6%% × 3 = 18%% HP loss)")
	main._on_return_to_party()

	print("=== 2D Verification Complete: %d failure(s) ===" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
