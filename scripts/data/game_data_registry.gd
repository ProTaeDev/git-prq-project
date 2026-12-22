class_name GameDataRegistry
extends RefCounted
## Data-driven factory/registry for PRQ 2D Combat Prototype.
## Class defines identity. CombatPosition defines initial placement. Attack Range defines movement.

var config: BattleConfig
var damage_matrix: DamageMatrixData
var wildflowers: Array[UnitData] = []
var wildflowers_by_id: Dictionary = {}
var custom_characters: Array[UnitData] = []
var custom_by_id: Dictionary = {}
var original_enemies: Array[UnitData] = []
var enemies_by_id: Dictionary = {}
var custom_enemies: Array[UnitData] = []
var custom_enemies_by_id: Dictionary = {}
var stages: Array[StageData] = []

func initialize() -> void:
	config = BattleConfig.new()
	damage_matrix = DamageMatrixData.new()
	_build_wildflowers()
	_build_enemies()
	_build_stages()

func _build_wildflowers() -> void:
	# 1. Nazuna — Fighter (R*, Slash, Combat, FRONT, Initial Party)
	var nazuna_ex := SkillData.new()
	nazuna_ex.skill_id = "ex_shepherds_arc"
	nazuna_ex.display_name = "Shepherd's Arc"
	nazuna_ex.description = "Directional 120 deg cone slash dealing 250% ATK Slash damage."
	nazuna_ex.cost = 2.0
	nazuna_ex.targeting_type = CombatEnums.TargetingType.DIRECTIONAL_CONE
	nazuna_ex.skill_reach = 2.2
	nazuna_ex.effect_angle_deg = 120.0
	nazuna_ex.attack_type = CombatEnums.AttackType.SLASH
	nazuna_ex.damage_multiplier = 2.5
	nazuna_ex.preparation_time = 0.40
	nazuna_ex.recovery_time = 0.30
	nazuna_ex.accent_color = Color("#25966B")

	var nazuna := UnitData.new()
	nazuna.unit_id = "nazuna"
	nazuna.display_name = "Nazuna"
	nazuna.japanese_name = "薺"
	nazuna.personality_tag = "Earnest Girl"
	nazuna.faction = CombatEnums.Faction.PLAYER
	nazuna.unit_type = CombatEnums.UnitType.COMBAT
	nazuna.unit_class = CombatEnums.UnitClass.FIGHTER
	nazuna.combat_position = CombatEnums.CombatPosition.FRONT # T02-01: Keep Frontline Fighter identity; increased attack_range gives Middle flexibility
	nazuna.rarity = CombatEnums.Rarity.R
	nazuna.is_initial_party = true
	nazuna.primary_color = Color("#25966B")
	nazuna.secondary_color = Color("#F0F1ED")
	nazuna.sprite_frames_dir = "res://assets/sprites/nazuna"
	nazuna.ex_cutin_texture_path = "res://assets/sprites/nazuna/ex_cutin.png"
	nazuna.ex_voice_path = "res://assets/audio/voices/nazuna/nazuna_ex_skill.wav"
	nazuna.run_anim_fps = 12.0
	nazuna.attack_type = CombatEnums.AttackType.SLASH
	nazuna.defense_type = CombatEnums.DefenseType.MEDIUM
	nazuna.max_hp = 1250.0
	nazuna.atk = 135.0
	nazuna.attack_speed = 1.05
	nazuna.move_speed = 2.05
	nazuna.attack_range = 1.75
	nazuna.is_ranged_projectile = false
	nazuna.ex_skill = nazuna_ex
	_register_wildflower(nazuna)

	# 2. Kanna — Archer (SR, Pierce, Combat, BACK, Initial Party)
	var kanna_ex := SkillData.new()
	kanna_ex.skill_id = "ex_thorn_shot"
	kanna_ex.display_name = "Thorn Shot"
	kanna_ex.description = "Long-range single target piercing shot dealing 500% ATK Pierce damage."
	kanna_ex.cost = 3.0
	kanna_ex.targeting_type = CombatEnums.TargetingType.SINGLE_ENEMY
	kanna_ex.cast_range = 8.0
	kanna_ex.attack_type = CombatEnums.AttackType.PIERCE
	kanna_ex.damage_multiplier = 5.0
	kanna_ex.projectile_speed = 14.0
	kanna_ex.preparation_time = 0.65
	kanna_ex.recovery_time = 0.35
	kanna_ex.accent_color = Color("#ED9250")

	var kanna := UnitData.new()
	kanna.unit_id = "kanna"
	kanna.display_name = "Kanna"
	kanna.japanese_name = "カンナ"
	kanna.personality_tag = "Chaotic Girl"
	kanna.faction = CombatEnums.Faction.PLAYER
	kanna.unit_type = CombatEnums.UnitType.COMBAT
	kanna.unit_class = CombatEnums.UnitClass.ARCHER
	kanna.combat_position = CombatEnums.CombatPosition.BACK
	kanna.rarity = CombatEnums.Rarity.SR
	kanna.is_initial_party = true
	kanna.primary_color = Color("#ED9250")
	kanna.secondary_color = Color("#F5E2C3")
	kanna.sprite_frames_dir = "res://assets/sprites/kanna"
	kanna.ex_cutin_texture_path = "res://assets/sprites/kanna/ex_cutin.png"
	kanna.ex_voice_path = "res://assets/audio/voices/kanna/kanna_ex_skill.wav"
	kanna.run_anim_fps = 8.0
	kanna.attack_type = CombatEnums.AttackType.PIERCE
	kanna.defense_type = CombatEnums.DefenseType.LIGHT
	kanna.max_hp = 920.0
	kanna.atk = 145.0
	kanna.attack_speed = 0.95
	kanna.attack_windup_time = 0.44
	kanna.attack_execution_time = 0.14
	kanna.attack_recovery_time = 0.30
	kanna.move_speed = 1.85
	kanna.attack_range = 5.0
	kanna.is_ranged_projectile = true
	kanna.projectile_speed = 11.0
	kanna.ex_skill = kanna_ex
	_register_wildflower(kanna)

	# 3. Hitomi — Priest (R, Off-field Support, Initial Party)
	var hitomi_ex := SkillData.new()
	hitomi_ex.skill_id = "ex_dewdrop_balm"
	hitomi_ex.display_name = "Dewdrop Balm"
	hitomi_ex.description = "Global single-ally heal from off-field."
	hitomi_ex.cost = 2.0
	hitomi_ex.targeting_type = CombatEnums.TargetingType.SINGLE_ALLY
	hitomi_ex.is_global_range = true
	hitomi_ex.heal_multiplier = 3.2
	hitomi_ex.preparation_time = 0.55
	hitomi_ex.recovery_time = 0.25
	hitomi_ex.accent_color = Color("#79BCE0")

	var hitomi_basic := SkillData.new()
	hitomi_basic.skill_id = "basic_lesser_heal"
	hitomi_basic.display_name = "Lesser Heal"
	hitomi_basic.category = CombatEnums.SkillCategory.BASIC
	hitomi_basic.trigger = CombatEnums.SkillTrigger.ON_INTERVAL
	hitomi_basic.internal_cooldown = 12.0
	hitomi_basic.heal_multiplier = 1.25

	var hitomi := UnitData.new()
	hitomi.unit_id = "hitomi"
	hitomi.display_name = "Hitomi"
	hitomi.japanese_name = "瞳"
	hitomi.personality_tag = "Kindhearted Girl"
	hitomi.faction = CombatEnums.Faction.PLAYER
	hitomi.unit_type = CombatEnums.UnitType.SUPPORT
	hitomi.unit_class = CombatEnums.UnitClass.PRIEST
	hitomi.combat_position = CombatEnums.CombatPosition.BACK
	hitomi.rarity = CombatEnums.Rarity.R
	hitomi.is_initial_party = true
	hitomi.primary_color = Color("#79BCE0")
	hitomi.secondary_color = Color("#F8F8F5")
	hitomi.ex_voice_path = "res://assets/audio/voices/hitomi/hitomi_ex_skill.wav"
	hitomi.attack_type = CombatEnums.AttackType.NONE
	hitomi.defense_type = CombatEnums.DefenseType.LIGHT
	hitomi.max_hp = 800.0
	hitomi.atk = 130.0
	hitomi.ex_skill = hitomi_ex
	hitomi.basic_skill = hitomi_basic
	_register_wildflower(hitomi)

	# 4. Sumire — Mage (SSR, Magic, Combat, BACK)
	var violet_slow := StatusEffectData.new()
	violet_slow.effect_id = "violet_mist_slow"
	violet_slow.display_name = "Violet Mist Slow"
	violet_slow.effect_type = CombatEnums.StatusEffectType.SLOW
	violet_slow.magnitude = 0.30
	violet_slow.duration = 6.0
	violet_slow.stack_policy = CombatEnums.StackPolicy.REFRESH_DURATION
	violet_slow.tint_color = Color("#7953B5")

	var sumire_ex := SkillData.new()
	sumire_ex.skill_id = "ex_violet_mist"
	sumire_ex.display_name = "Violet Mist"
	sumire_ex.description = "Circular Magic AoE (300% ATK) + 30% Movement Slow for 6s."
	sumire_ex.cost = 4.0
	sumire_ex.targeting_type = CombatEnums.TargetingType.CIRCULAR_GROUND
	sumire_ex.cast_range = 5.5
	sumire_ex.effect_radius = 2.2
	sumire_ex.attack_type = CombatEnums.AttackType.MAGIC
	sumire_ex.damage_multiplier = 3.0
	sumire_ex.status_effects = [violet_slow]
	sumire_ex.preparation_time = 0.90
	sumire_ex.impact_delay = 0.12
	sumire_ex.recovery_time = 0.40
	sumire_ex.accent_color = Color("#7953B5")

	var sumire := UnitData.new()
	sumire.unit_id = "sumire"
	sumire.display_name = "Sumire"
	sumire.japanese_name = "菫"
	sumire.personality_tag = "Mysterious Girl"
	sumire.faction = CombatEnums.Faction.PLAYER
	sumire.unit_type = CombatEnums.UnitType.COMBAT
	sumire.unit_class = CombatEnums.UnitClass.MAGE
	sumire.combat_position = CombatEnums.CombatPosition.BACK
	sumire.rarity = CombatEnums.Rarity.SSR
	sumire.is_initial_party = false
	sumire.primary_color = Color("#7953B5")
	sumire.secondary_color = Color("#34303E")
	sumire.ex_voice_path = "res://assets/audio/voices/sumire/sumire_ex_skill.wav"
	sumire.attack_type = CombatEnums.AttackType.MAGIC
	sumire.defense_type = CombatEnums.DefenseType.ARCANE
	sumire.max_hp = 960.0
	sumire.atk = 155.0
	sumire.attack_speed = 0.85
	sumire.move_speed = 1.75
	sumire.attack_range = 4.2
	sumire.is_ranged_projectile = true
	sumire.projectile_speed = 9.5
	sumire.ex_skill = sumire_ex
	_register_wildflower(sumire)

	# 5. Nadeshiko — Guardian (SR, Pierce [placeholder], Combat, FRONT)
	var nadeshiko_ex := SkillData.new()
	nadeshiko_ex.skill_id = "ex_pink_warden"
	nadeshiko_ex.display_name = "Pink Warden"
	nadeshiko_ex.description = "Self-Shield equal to 30% Max HP for 10s (replaces existing Pink Warden shield)."
	nadeshiko_ex.cost = 3.0
	nadeshiko_ex.targeting_type = CombatEnums.TargetingType.SELF
	nadeshiko_ex.shield_max_hp_ratio = 0.30
	nadeshiko_ex.shield_duration = 10.0
	nadeshiko_ex.preparation_time = 0.45
	nadeshiko_ex.recovery_time = 0.30
	nadeshiko_ex.accent_color = Color("#D979A5")

	var nadeshiko := UnitData.new()
	nadeshiko.unit_id = "nadeshiko"
	nadeshiko.display_name = "Nadeshiko"
	nadeshiko.japanese_name = "撫子"
	nadeshiko.personality_tag = "Cool Beauty"
	nadeshiko.faction = CombatEnums.Faction.PLAYER
	nadeshiko.unit_type = CombatEnums.UnitType.COMBAT
	nadeshiko.unit_class = CombatEnums.UnitClass.GUARDIAN
	nadeshiko.combat_position = CombatEnums.CombatPosition.FRONT
	nadeshiko.rarity = CombatEnums.Rarity.SR
	nadeshiko.is_initial_party = false
	nadeshiko.primary_color = Color("#D979A5")
	nadeshiko.secondary_color = Color("#F6DFE9")
	nadeshiko.ex_voice_path = "res://assets/audio/voices/nadeshiko/nadeshiko_ex_skill.wav"
	nadeshiko.attack_type = CombatEnums.AttackType.PIERCE
	nadeshiko.defense_type = CombatEnums.DefenseType.HEAVY
	nadeshiko.max_hp = 2150.0
	nadeshiko.atk = 105.0
	nadeshiko.attack_speed = 0.85
	nadeshiko.move_speed = 1.85
	nadeshiko.attack_range = 1.1
	nadeshiko.is_ranged_projectile = false
	nadeshiko.visual_scale = 1.06
	nadeshiko.ex_skill = nadeshiko_ex
	_register_wildflower(nadeshiko)

	# 6. [PROTOTYPE T03-05] MK09 — Guardian (Combat, FRONT, EX: AoE Provoke)
	var mk09_ex := SkillData.new()
	mk09_ex.skill_id = "ex_mk09_provoke"
	mk09_ex.display_name = "Provoke"
	mk09_ex.description = "[PROTOTYPE] AoE Taunt: Forces all enemies within radius (3.8) to target MK09 for 6.0s (no max target cap)."
	mk09_ex.cost = 3.0
	mk09_ex.targeting_type = CombatEnums.TargetingType.SELF
	mk09_ex.effect_radius = 3.8
	mk09_ex.provoke_radius = 3.8
	mk09_ex.provoke_duration = 6.0
	mk09_ex.provoke_affects_boss = true
	mk09_ex.preparation_time = 0.40
	mk09_ex.recovery_time = 0.28
	mk09_ex.accent_color = Color("#3AAED8")

	var mk09 := UnitData.new()
	mk09.unit_id = "mk09"
	mk09.display_name = "MK09 [PROTO]"
	mk09.japanese_name = "MK09"
	mk09.personality_tag = "Prototype Tank"
	mk09.faction = CombatEnums.Faction.PLAYER
	mk09.unit_type = CombatEnums.UnitType.COMBAT
	mk09.unit_class = CombatEnums.UnitClass.GUARDIAN
	mk09.combat_position = CombatEnums.CombatPosition.FRONT
	mk09.rarity = CombatEnums.Rarity.SR
	mk09.is_initial_party = false
	mk09.primary_color = Color("#3AAED8")
	mk09.secondary_color = Color("#D6F4FF")
	mk09.attack_type = CombatEnums.AttackType.STRIKE
	mk09.defense_type = CombatEnums.DefenseType.HEAVY
	mk09.max_hp = 2350.0
	mk09.atk = 95.0
	mk09.attack_speed = 0.80
	mk09.move_speed = 1.80
	mk09.attack_range = 1.15
	mk09.is_ranged_projectile = false
	mk09.visual_scale = 1.08
	mk09.ex_skill = mk09_ex
	_register_wildflower(mk09)

	# 7. [PROTOTYPE T03-05] MK10 — Priest (Off-field Support, EX: Interactive Supply Drop)
	var mk10_ex := SkillData.new()
	mk10_ex.skill_id = "ex_mk10_supply_drop"
	mk10_ex.display_name = "Supply Drop"
	mk10_ex.description = "[PROTOTYPE] Drops an interactive Supply Crate on the battlefield. An ally moves to pick it up for +420 HP, then resumes combat."
	mk10_ex.cost = 2.0
	mk10_ex.targeting_type = CombatEnums.TargetingType.CIRCULAR_GROUND
	mk10_ex.is_global_range = true
	mk10_ex.cast_range = 99.0
	mk10_ex.effect_radius = 1.1
	mk10_ex.spawns_supply_drop = true
	mk10_ex.supply_heal_amount = 420.0
	mk10_ex.supply_duration = 14.0
	mk10_ex.supply_pickup_radius = 54.0
	mk10_ex.supply_require_missing_hp = false
	mk10_ex.preparation_time = 0.45
	mk10_ex.recovery_time = 0.25
	mk10_ex.accent_color = Color("#F4B942")

	var mk10 := UnitData.new()
	mk10.unit_id = "mk10"
	mk10.display_name = "MK10 [PROTO]"
	mk10.japanese_name = "MK10"
	mk10.personality_tag = "Prototype Medic"
	mk10.faction = CombatEnums.Faction.PLAYER
	mk10.unit_type = CombatEnums.UnitType.SUPPORT
	mk10.unit_class = CombatEnums.UnitClass.PRIEST
	mk10.combat_position = CombatEnums.CombatPosition.BACK
	mk10.rarity = CombatEnums.Rarity.SR
	mk10.is_initial_party = false
	mk10.primary_color = Color("#F4B942")
	mk10.secondary_color = Color("#FFF4D4")
	mk10.attack_type = CombatEnums.AttackType.NONE
	mk10.defense_type = CombatEnums.DefenseType.LIGHT
	mk10.max_hp = 1000.0
	mk10.atk = 145.0
	mk10.ex_skill = mk10_ex
	_register_wildflower(mk10)

func _register_wildflower(u: UnitData) -> void:
	u.base_character_id = u.unit_id
	u.is_custom_config = false
	wildflowers.append(u)
	wildflowers_by_id[u.unit_id] = u

func is_original_character_id(character_id: String) -> bool:
	return wildflowers_by_id.has(character_id)

func register_custom_character(u: UnitData) -> bool:
	if u == null or u.unit_id.is_empty() or is_original_character_id(u.unit_id):
		return false
	u.is_custom_config = true
	if custom_by_id.has(u.unit_id):
		for i in range(custom_characters.size()):
			if custom_characters[i].unit_id == u.unit_id:
				custom_characters[i] = u
				break
	else:
		custom_characters.append(u)
	custom_by_id[u.unit_id] = u
	return true

func unregister_custom_character(config_id: String) -> void:
	custom_by_id.erase(config_id)
	for i in range(custom_characters.size() - 1, -1, -1):
		if custom_characters[i].unit_id == config_id:
			custom_characters.remove_at(i)

func get_all_playable_characters() -> Array[UnitData]:
	var all: Array[UnitData] = []
	all.append_array(wildflowers)
	all.append_array(custom_characters)
	return all

func _build_enemies() -> void:
	original_enemies.clear()
	enemies_by_id.clear()
	_register_original_enemy(_make_enemy(
		"thug_light", "Street Thug", CombatEnums.UnitClass.FIGHTER, CombatEnums.CombatPosition.FRONT,
		CombatEnums.AttackType.SLASH, CombatEnums.DefenseType.LIGHT,
		1100.0, 72.0, 0.9, 1.75, 1.1, false, Color("#B8505E")
	))
	_register_original_enemy(_make_enemy(
		"thug_archer", "Crossbow Punk", CombatEnums.UnitClass.ARCHER, CombatEnums.CombatPosition.BACK,
		CombatEnums.AttackType.PIERCE, CombatEnums.DefenseType.MEDIUM,
		1050.0, 78.0, 0.85, 1.55, 4.4, true, Color("#C47348")
	))
	_register_original_enemy(_make_enemy(
		"heavy_guardian", "Iron Guardian", CombatEnums.UnitClass.GUARDIAN, CombatEnums.CombatPosition.FRONT,
		CombatEnums.AttackType.STRIKE, CombatEnums.DefenseType.HEAVY,
		2600.0, 82.0, 0.72, 1.45, 1.15, false, Color("#6D7385"), 1.12
	))
	_register_original_enemy(_make_enemy(
		"backline_sniper", "Backline Sniper", CombatEnums.UnitClass.ARCHER, CombatEnums.CombatPosition.BACK,
		CombatEnums.AttackType.PIERCE, CombatEnums.DefenseType.MEDIUM,
		1150.0, 120.0, 0.78, 1.45, 5.2, true, Color("#D65A31")
	))
	_register_original_enemy(_make_enemy(
		"shadow_assassin", "Shadow Raider", CombatEnums.UnitClass.ASSASSIN, CombatEnums.CombatPosition.MIDDLE,
		CombatEnums.AttackType.SLASH, CombatEnums.DefenseType.LIGHT,
		1350.0, 112.0, 1.15, 2.20, 1.1, false, Color("#6A4C93")
	))
	_register_original_enemy(_make_enemy(
		"arcane_caster", "Arcane Acolyte", CombatEnums.UnitClass.MAGE, CombatEnums.CombatPosition.BACK,
		CombatEnums.AttackType.MAGIC, CombatEnums.DefenseType.ARCANE,
		1300.0, 105.0, 0.80, 1.5, 4.5, true, Color("#564787")
	))

	# T02-10 Initial Test Enemies (Experimental Defaults — editable via Duplicate in Enemy Editor)
	var green_slime := _make_enemy(
		"green_slime", "Green Slime", CombatEnums.UnitClass.FIGHTER, CombatEnums.CombatPosition.FRONT,
		CombatEnums.AttackType.NONE, CombatEnums.DefenseType.LIGHT,
		240.0, 20.0, 0.90, 1.90, 0.85, false, Color("#4EC98B"), 0.56
	)
	green_slime.secondary_color = Color("#D8FFF0")
	green_slime.enemy_tier = CombatEnums.EnemyTier.SMALL
	green_slime.visual_shape_id = "slime_green"
	green_slime.collision_radius_px = 18.0
	_register_original_enemy(green_slime)

	var blue_slime := _make_enemy(
		"blue_slime", "Blue Slime", CombatEnums.UnitClass.FIGHTER, CombatEnums.CombatPosition.FRONT,
		CombatEnums.AttackType.MAGIC, CombatEnums.DefenseType.ARCANE,
		280.0, 24.0, 0.95, 2.00, 1.00, false, Color("#4B9CE2"), 0.56
	)
	blue_slime.secondary_color = Color("#D6F0FF")
	blue_slime.enemy_tier = CombatEnums.EnemyTier.SMALL
	blue_slime.visual_shape_id = "slime_blue"
	blue_slime.collision_radius_px = 18.0
	_register_original_enemy(blue_slime)

	var orc := _make_enemy(
		"orc", "Orc", CombatEnums.UnitClass.FIGHTER, CombatEnums.CombatPosition.FRONT,
		CombatEnums.AttackType.STRIKE, CombatEnums.DefenseType.MEDIUM,
		1350.0, 88.0, 0.82, 1.65, 1.15, false, Color("#6E8F4E"), 1.06
	)
	orc.secondary_color = Color("#4B3F35")
	orc.enemy_tier = CombatEnums.EnemyTier.MEDIUM
	orc.visual_shape_id = "orc"
	orc.collision_radius_px = 38.0
	_register_original_enemy(orc)

	var giant_slime := _make_enemy(
		"giant_slime", "Giant Slime", CombatEnums.UnitClass.BOSS, CombatEnums.CombatPosition.FRONT,
		CombatEnums.AttackType.STRIKE, CombatEnums.DefenseType.HEAVY,
		5400.0, 125.0, 0.70, 1.25, 1.45, false, Color("#2EAD7D"), 1.55
	)
	giant_slime.secondary_color = Color("#B8FFE4")
	giant_slime.enemy_tier = CombatEnums.EnemyTier.BOSS
	giant_slime.visual_shape_id = "slime_boss"
	giant_slime.collision_radius_px = 58.0
	giant_slime.boss_skills = _build_giant_slime_boss_skills()
	_register_original_enemy(giant_slime)

	# T03-04 — Money Farm Target: Golden Giant Slime (Passive/Infinite HP configured via Enemy Behavior Override)
	var golden_slime := _make_enemy(
		"golden_giant_slime", "Golden Giant Slime", CombatEnums.UnitClass.BOSS, CombatEnums.CombatPosition.FRONT,
		CombatEnums.AttackType.NONE, CombatEnums.DefenseType.LIGHT,
		999999.0, 0.0, 0.60, 1.00, 1.40, false, Color("#F2C94C"), 1.65
	)
	golden_slime.secondary_color = Color("#FFF4C2")
	golden_slime.enemy_tier = CombatEnums.EnemyTier.BOSS
	golden_slime.visual_shape_id = "slime_boss"
	golden_slime.collision_radius_px = 60.0
	_register_original_enemy(golden_slime)

## T03-01 Section 5 — Initial Boss (Giant Slime) 4 AoE Skills + Conditional Rotation
func _build_giant_slime_boss_skills() -> Array[BossSkillData]:
	var s1 := BossSkillData.new()
	s1.skill_id = "boss_slime_slam"
	s1.skill_name = "Slime Slam"
	s1.trigger_type = CombatEnums.BossTriggerType.ROTATION
	s1.priority = 10
	s1.rotation_order = 1
	s1.cast_time = 1.5
	s1.recovery_time = 0.8
	s1.damage_multiplier = 1.85
	s1.attack_type = CombatEnums.AttackType.STRIKE
	s1.target_selection = CombatEnums.BossTargetPolicy.SELF_AROUND
	s1.attack_area_type = CombatEnums.BossAreaType.CIRCLE
	s1.attack_area_size = 2.6
	s1.normal_attacks_before = 1

	var s2 := BossSkillData.new()
	s2.skill_id = "boss_slime_charge"
	s2.skill_name = "Slime Charge"
	s2.trigger_type = CombatEnums.BossTriggerType.ROTATION
	s2.priority = 10
	s2.rotation_order = 2
	s2.cast_time = 1.7
	s2.recovery_time = 0.9
	s2.damage_multiplier = 2.10
	s2.attack_type = CombatEnums.AttackType.STRIKE
	s2.target_selection = CombatEnums.BossTargetPolicy.PRIMARY_TARGET
	s2.attack_area_type = CombatEnums.BossAreaType.LINE
	s2.attack_area_size = 5.5
	s2.attack_area_width = 1.25
	s2.normal_attacks_before = 1

	var s3 := BossSkillData.new()
	s3.skill_id = "boss_acid_rain"
	s3.skill_name = "Acid Rain"
	s3.trigger_type = CombatEnums.BossTriggerType.ROTATION
	s3.priority = 10
	s3.rotation_order = 3
	s3.cast_time = 1.8
	s3.recovery_time = 0.8
	s3.damage_multiplier = 1.65
	s3.attack_type = CombatEnums.AttackType.MAGIC
	s3.target_selection = CombatEnums.BossTargetPolicy.BACKLINE_PRIORITY
	s3.attack_area_type = CombatEnums.BossAreaType.MULTI_CIRCLE
	s3.attack_area_size = 1.35
	s3.multi_circle_count = 3
	s3.normal_attacks_before = 1

	var s4 := BossSkillData.new()
	s4.skill_id = "boss_slime_catastrophe"
	s4.skill_name = "Slime Catastrophe"
	s4.trigger_type = CombatEnums.BossTriggerType.HP_THRESHOLD
	s4.trigger_value = 0.50 # Triggers once at <= 50% HP, interrupts Rotation by Priority, then resumes!
	s4.priority = 100
	s4.rotation_order = 99
	s4.cast_time = 2.6
	s4.recovery_time = 1.2
	s4.damage_multiplier = 2.60
	s4.attack_type = CombatEnums.AttackType.MAGIC
	s4.target_selection = CombatEnums.BossTargetPolicy.ALL_OPPONENTS
	s4.attack_area_type = CombatEnums.BossAreaType.FULL_BATTLEFIELD
	s4.attack_area_size = 10.0
	s4.repeat_condition = false
	s4.interruptible = true
	s4.normal_attacks_before = 0

	return [s1, s2, s3, s4]

func _register_original_enemy(e: UnitData) -> void:
	e.base_character_id = e.unit_id
	e.is_custom_config = false
	original_enemies.append(e)
	enemies_by_id[e.unit_id] = e

func is_original_enemy_id(enemy_id: String) -> bool:
	return enemies_by_id.has(enemy_id)

func register_custom_enemy(u: UnitData) -> bool:
	if u == null or u.unit_id.is_empty() or is_original_enemy_id(u.unit_id) or is_original_character_id(u.unit_id):
		return false
	u.is_custom_config = true
	u.faction = CombatEnums.Faction.ENEMY
	if custom_enemies_by_id.has(u.unit_id):
		for i in range(custom_enemies.size()):
			if custom_enemies[i].unit_id == u.unit_id:
				custom_enemies[i] = u
				break
	else:
		custom_enemies.append(u)
	custom_enemies_by_id[u.unit_id] = u
	return true

func unregister_custom_enemy(enemy_id: String) -> void:
	custom_enemies_by_id.erase(enemy_id)
	for i in range(custom_enemies.size() - 1, -1, -1):
		if custom_enemies[i].unit_id == enemy_id:
			custom_enemies.remove_at(i)

func get_all_enemies() -> Array[UnitData]:
	var all: Array[UnitData] = []
	all.append_array(original_enemies)
	all.append_array(custom_enemies)
	return all

func find_enemy_by_id(enemy_id: String) -> UnitData:
	if enemies_by_id.has(enemy_id):
		return enemies_by_id[enemy_id]
	if custom_enemies_by_id.has(enemy_id):
		return custom_enemies_by_id[enemy_id]
	return null

func _make_enemy(
	id: String, dname: String, uclass: CombatEnums.UnitClass, cpos: CombatEnums.CombatPosition,
	atk_t: CombatEnums.AttackType, def_t: CombatEnums.DefenseType,
	hp: float, atk: float, aspd: float, mspd: float, rng: float,
	ranged: bool, col: Color, vscale: float = 1.0
) -> UnitData:
	var e := UnitData.new()
	e.unit_id = id
	e.display_name = dname
	e.faction = CombatEnums.Faction.ENEMY
	e.unit_type = CombatEnums.UnitType.COMBAT
	e.unit_class = uclass
	e.combat_position = cpos
	e.attack_type = atk_t
	e.defense_type = def_t
	e.max_hp = hp
	e.atk = atk
	e.attack_speed = aspd
	e.move_speed = mspd
	e.attack_range = rng
	e.is_ranged_projectile = ranged
	e.projectile_speed = 9.5
	e.primary_color = col
	e.secondary_color = Color("#2C2836")
	e.visual_scale = vscale
	return e

func _build_stages() -> void:
	# Stage 01 — First Encounter
	var s1 := StageData.new()
	s1.stage_id = "Stage 01"
	s1.stage_name = "First Encounter"
	s1.description = "2D Battlefield basics: Ordered Party Slots, Universal Combat AI, Cone AoE, Thorn Shot, and Heal."
	s1.enemy_intel_summary = "Enemies: 3× Street Thug (Light / Red), 1× Crossbow Punk (Medium / Yellow)."
	s1.default_combat_ids = ["nazuna", "kanna"]
	s1.default_support_ids = ["hitomi"]
	s1.enemy_unit_ids = ["thug_light", "thug_light", "thug_light", "thug_archer"]
	stages.append(s1)

	# Stage 02 — Backline Threat
	var s2 := StageData.new()
	s2.stage_id = "Stage 02"
	s2.stage_name = "Backline Threat"
	s2.description = "Test Kanna sniping backline enemies while melee engages Iron Guardian."
	s2.enemy_intel_summary = "Enemies: 1× Iron Guardian (Heavy), 1× Street Thug (Light), 2× Backline Sniper (Medium)."
	s2.default_combat_ids = ["nazuna", "kanna"]
	s2.default_support_ids = ["hitomi"]
	s2.enemy_unit_ids = ["heavy_guardian", "thug_light", "backline_sniper", "backline_sniper"]
	stages.append(s2)

	# Stage 03 — Violet Mist
	var s3 := StageData.new()
	s3.stage_id = "Stage 03"
	s3.stage_name = "Violet Mist"
	s3.description = "Test Sumire's Magic AoE + Slow against approaching Heavy Guardians."
	s3.enemy_intel_summary = "Enemies: 2× Iron Guardian (Heavy), 1× Street Thug (Light), 1× Crossbow Punk (Medium)."
	s3.default_combat_ids = ["nazuna", "kanna", "sumire"]
	s3.default_support_ids = ["hitomi"]
	s3.enemy_unit_ids = ["heavy_guardian", "heavy_guardian", "thug_light", "thug_archer"]
	stages.append(s3)

	# Stage 04 — Wildflowers Full Party (Tests Slot 1 Mage / Slot 2 Guardian Range Pass-Through!)
	var s4 := StageData.new()
	s4.stage_id = "Stage 04"
	s4.stage_name = "Wildflowers Full Party"
	s4.description = "Full Wildflowers team! Try putting Sumire in Slot 1 and Nadeshiko in Slot 2 to watch Universal AI range positioning."
	s4.enemy_intel_summary = "Enemies: 1× Iron Guardian (Heavy), 2× Shadow Raider (Light), 1× Arcane Acolyte (Arcane)."
	s4.default_combat_ids = ["nadeshiko", "nazuna", "kanna", "sumire"]
	s4.default_support_ids = ["hitomi"]
	s4.allow_full_roster_in_story = true
	s4.enemy_unit_ids = ["heavy_guardian", "shadow_assassin", "shadow_assassin", "arcane_caster"]
	stages.append(s4)

## Clones any UnitData (Enemy OR Original/Custom Playable) into an independent Enemy combatant/support instance.
## Core Competitive Principle: "Same Character, Same Combat Rules, Different Decision Logic."
func clone_as_enemy(template: UnitData) -> UnitData:
	var copy: UnitData = template.clone_unit_data()
	copy.display_name = template.display_name if template.faction == CombatEnums.Faction.ENEMY else ("%s [AI]" % template.display_name)
	copy.faction = CombatEnums.Faction.ENEMY
	return copy

## Returns all selectable enemy templates: Original Wildflowers, Custom Characters, Original Enemies, and Custom Enemies.
func get_enemy_template_catalog() -> Array[UnitData]:
	var catalog: Array[UnitData] = []
	for wf in wildflowers:
		catalog.append(wf)
	for cu in custom_characters:
		catalog.append(cu)
	for e in original_enemies:
		catalog.append(e)
	for ce in custom_enemies:
		catalog.append(ce)
	return catalog

## Looks up a canonical Character/Custom/Enemy UnitData template by ID across all pools.
func find_template_by_id(character_id: String) -> UnitData:
	if wildflowers_by_id.has(character_id):
		return wildflowers_by_id[character_id]
	if custom_by_id.has(character_id):
		return custom_by_id[character_id]
	if enemies_by_id.has(character_id):
		return enemies_by_id[character_id]
	if custom_enemies_by_id.has(character_id):
		return custom_enemies_by_id[character_id]
	return null

## Builds a default Competitive PvP Wildflowers opponent squad (4 Combat + 1 Support Hitomi).
func build_default_pvp_enemy_party() -> Dictionary:
	var combat: Array[UnitData] = []
	var supports: Array[UnitData] = []
	for uid in ["nadeshiko", "nazuna", "kanna", "sumire"]:
		if wildflowers_by_id.has(uid):
			combat.append(clone_as_enemy(wildflowers_by_id[uid]))
	if wildflowers_by_id.has("hitomi"):
		supports.append(clone_as_enemy(wildflowers_by_id["hitomi"]))
	return { "combat": combat, "supports": supports }
