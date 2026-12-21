class_name GameDataRegistry
extends RefCounted
## Data-driven factory/registry for PRQ Combat Prototype 001.
## Builds all Wildflowers characters, EX Skills, Behavior Profiles, Enemies, and Test Scenarios.
## Every value is a Resource property so it can be edited via Inspector or Debug Panel.

var config: BattleConfig
var damage_matrix: DamageMatrixData
var behaviors: Dictionary = {} # id -> BehaviorProfileData
var wildflowers: Array[UnitData] = []
var wildflowers_by_id: Dictionary = {}
var enemies_by_id: Dictionary = {}
var stages: Array[StageData] = []

func initialize() -> void:
	config = BattleConfig.new()
	damage_matrix = DamageMatrixData.new()
	_build_behaviors()
	_build_wildflowers()
	_build_enemies()
	_build_stages()

func _build_behaviors() -> void:
	behaviors["melee_fighter"] = _make_behavior("melee_fighter", "Melee Fighter", CombatEnums.BehaviorArchetype.MELEE_FIGHTER, CombatEnums.TargetingPolicy.NEAREST_ENEMY, false, false, false)
	behaviors["ranged_archer"] = _make_behavior("ranged_archer", "Ranged Archer", CombatEnums.BehaviorArchetype.RANGED_ARCHER, CombatEnums.TargetingPolicy.NEAREST_ENEMY, true, true, false)
	behaviors["ranged_mage"] = _make_behavior("ranged_mage", "Ranged Mage", CombatEnums.BehaviorArchetype.RANGED_MAGE, CombatEnums.TargetingPolicy.NEAREST_ENEMY, true, true, false)
	behaviors["protective_tank"] = _make_behavior("protective_tank", "Protective Tank", CombatEnums.BehaviorArchetype.PROTECTIVE_TANK, CombatEnums.TargetingPolicy.THREATENED_ALLY_PROTECTOR, false, false, true)
	behaviors["off_field_support"] = _make_behavior("off_field_support", "Off-Field Support", CombatEnums.BehaviorArchetype.OFF_FIELD_SUPPORT, CombatEnums.TargetingPolicy.LOWEST_HP_ALLY, false, false, false)

	behaviors["enemy_fighter"] = _make_behavior("enemy_fighter", "Enemy Fighter", CombatEnums.BehaviorArchetype.ENEMY_FIGHTER, CombatEnums.TargetingPolicy.NEAREST_ENEMY, false, false, false)
	behaviors["enemy_archer"] = _make_behavior("enemy_archer", "Enemy Archer", CombatEnums.BehaviorArchetype.ENEMY_ARCHER, CombatEnums.TargetingPolicy.NEAREST_ENEMY, true, false, false)
	behaviors["enemy_guardian"] = _make_behavior("enemy_guardian", "Enemy Guardian", CombatEnums.BehaviorArchetype.ENEMY_GUARDIAN, CombatEnums.TargetingPolicy.NEAREST_ENEMY, false, false, true)
	behaviors["enemy_assassin"] = _make_behavior("enemy_assassin", "Enemy Assassin", CombatEnums.BehaviorArchetype.ENEMY_ASSASSIN, CombatEnums.TargetingPolicy.BACKLINE_PRIORITY, false, false, false)
	behaviors["enemy_mage"] = _make_behavior("enemy_mage", "Enemy Mage", CombatEnums.BehaviorArchetype.ENEMY_MAGE, CombatEnums.TargetingPolicy.NEAREST_ENEMY, true, false, false)

func _make_behavior(id: String, dname: String, arch: CombatEnums.BehaviorArchetype, pol: CombatEnums.TargetingPolicy, ranged: bool, kite: bool, protector: bool) -> BehaviorProfileData:
	var b := BehaviorProfileData.new()
	b.profile_id = id
	b.display_name = dname
	b.archetype = arch
	b.targeting_policy = pol
	b.is_ranged = ranged
	b.can_kite = kite
	b.is_protector = protector
	return b

func _build_wildflowers() -> void:
	# 1. Nazuna — Fighter (R*, Slash, Combat, Initial Party)
	var nazuna_ex := SkillData.new()
	nazuna_ex.skill_id = "ex_shepherds_arc"
	nazuna_ex.display_name = "Shepherd's Arc"
	nazuna_ex.description = "Directional 120 deg cone slash dealing 250% ATK Slash damage."
	nazuna_ex.cost = 2.0
	nazuna_ex.targeting_type = CombatEnums.TargetingType.DIRECTIONAL_CONE
	nazuna_ex.skill_reach = 2.0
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
	nazuna.rarity = CombatEnums.Rarity.R
	nazuna.is_initial_party = true
	nazuna.primary_color = Color("#25966B")
	nazuna.secondary_color = Color("#F0F1ED")
	nazuna.custom_model_scene_path = "res://assets/models/nazuna.glb"
	nazuna.custom_model_script = Nazuna3DModel
	nazuna.attack_type = CombatEnums.AttackType.SLASH
	nazuna.defense_type = CombatEnums.DefenseType.MEDIUM
	nazuna.max_hp = 1250.0
	nazuna.atk = 135.0
	nazuna.attack_speed = 1.05
	nazuna.move_speed = 2.0
	nazuna.attack_range = 1.0
	nazuna.behavior_profile = behaviors["melee_fighter"]
	nazuna.ex_skill = nazuna_ex
	_register_wildflower(nazuna)

	# 2. Kanna — Archer (SR, Pierce, Combat, Initial Party)
	var kanna_ex := SkillData.new()
	kanna_ex.skill_id = "ex_thorn_shot"
	kanna_ex.display_name = "Thorn Shot"
	kanna_ex.description = "Long-range single target piercing shot dealing 500% ATK Pierce damage."
	kanna_ex.cost = 3.0
	kanna_ex.targeting_type = CombatEnums.TargetingType.SINGLE_ENEMY
	kanna_ex.cast_range = 8.0
	kanna_ex.attack_type = CombatEnums.AttackType.PIERCE
	kanna_ex.damage_multiplier = 5.0
	kanna_ex.projectile_speed = 18.0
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
	kanna.rarity = CombatEnums.Rarity.SR
	kanna.is_initial_party = true
	kanna.primary_color = Color("#ED9250")
	kanna.secondary_color = Color("#F5E2C3")
	kanna.attack_type = CombatEnums.AttackType.PIERCE
	kanna.defense_type = CombatEnums.DefenseType.LIGHT
	kanna.max_hp = 920.0
	kanna.atk = 145.0
	kanna.attack_speed = 0.95
	kanna.move_speed = 1.85
	kanna.attack_range = 5.0
	kanna.projectile_speed = 14.0
	kanna.behavior_profile = behaviors["ranged_archer"]
	kanna.ex_skill = kanna_ex
	_register_wildflower(kanna)

	# 3. Hitomi — Cleric (R, Support, Initial Party)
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
	hitomi.unit_class = CombatEnums.UnitClass.CLERIC
	hitomi.rarity = CombatEnums.Rarity.R
	hitomi.is_initial_party = true
	hitomi.primary_color = Color("#79BCE0")
	hitomi.secondary_color = Color("#F8F8F5")
	hitomi.attack_type = CombatEnums.AttackType.NONE
	hitomi.defense_type = CombatEnums.DefenseType.LIGHT
	hitomi.max_hp = 800.0
	hitomi.atk = 130.0
	hitomi.behavior_profile = behaviors["off_field_support"]
	hitomi.ex_skill = hitomi_ex
	hitomi.basic_skill = hitomi_basic
	_register_wildflower(hitomi)

	# 4. Sumire — Mage (SSR, Magic, Combat)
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
	sumire_ex.cast_range = 5.0
	sumire_ex.effect_radius = 2.5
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
	sumire.rarity = CombatEnums.Rarity.SSR
	sumire.is_initial_party = false
	sumire.primary_color = Color("#7953B5")
	sumire.secondary_color = Color("#34303E")
	sumire.attack_type = CombatEnums.AttackType.MAGIC
	sumire.defense_type = CombatEnums.DefenseType.ARCANE
	sumire.max_hp = 960.0
	sumire.atk = 155.0
	sumire.attack_speed = 0.85
	sumire.move_speed = 1.7
	sumire.attack_range = 4.0
	sumire.projectile_speed = 11.0
	sumire.behavior_profile = behaviors["ranged_mage"]
	sumire.ex_skill = sumire_ex
	_register_wildflower(sumire)

	# 5. Nadeshiko — Tank (SR, Pierce [placeholder], Combat)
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
	nadeshiko.unit_class = CombatEnums.UnitClass.TANK
	nadeshiko.rarity = CombatEnums.Rarity.SR
	nadeshiko.is_initial_party = false
	nadeshiko.primary_color = Color("#D979A5")
	nadeshiko.secondary_color = Color("#F6DFE9")
	nadeshiko.attack_type = CombatEnums.AttackType.PIERCE # Confirmed placeholder
	nadeshiko.defense_type = CombatEnums.DefenseType.HEAVY
	nadeshiko.max_hp = 2150.0
	nadeshiko.atk = 105.0
	nadeshiko.attack_speed = 0.85
	nadeshiko.move_speed = 1.75
	nadeshiko.attack_range = 1.0
	nadeshiko.visual_scale = 1.08
	nadeshiko.behavior_profile = behaviors["protective_tank"]
	nadeshiko.ex_skill = nadeshiko_ex
	_register_wildflower(nadeshiko)

func _register_wildflower(u: UnitData) -> void:
	wildflowers.append(u)
	wildflowers_by_id[u.unit_id] = u

func _build_enemies() -> void:
	enemies_by_id["thug_light"] = _make_enemy(
		"thug_light", "Street Thug", CombatEnums.UnitClass.FIGHTER,
		CombatEnums.AttackType.SLASH, CombatEnums.DefenseType.LIGHT,
		1100.0, 72.0, 0.9, 1.75, 1.0, Color("#B8505E"), behaviors["enemy_fighter"]
	)
	enemies_by_id["thug_archer"] = _make_enemy(
		"thug_archer", "Crossbow Punk", CombatEnums.UnitClass.ARCHER,
		CombatEnums.AttackType.PIERCE, CombatEnums.DefenseType.MEDIUM,
		1050.0, 78.0, 0.85, 1.55, 4.5, Color("#C47348"), behaviors["enemy_archer"]
	)
	enemies_by_id["heavy_guardian"] = _make_enemy(
		"heavy_guardian", "Iron Guardian", CombatEnums.UnitClass.GUARDIAN,
		CombatEnums.AttackType.STRIKE, CombatEnums.DefenseType.HEAVY,
		2600.0, 82.0, 0.72, 1.35, 1.0, Color("#6D7385"), behaviors["enemy_guardian"], 1.15
	)
	enemies_by_id["backline_sniper"] = _make_enemy(
		"backline_sniper", "Backline Sniper", CombatEnums.UnitClass.ARCHER,
		CombatEnums.AttackType.PIERCE, CombatEnums.DefenseType.MEDIUM,
		1150.0, 120.0, 0.78, 1.45, 5.5, Color("#D65A31"), behaviors["enemy_archer"]
	)
	enemies_by_id["shadow_assassin"] = _make_enemy(
		"shadow_assassin", "Shadow Raider", CombatEnums.UnitClass.ASSASSIN,
		CombatEnums.AttackType.SLASH, CombatEnums.DefenseType.LIGHT,
		1350.0, 112.0, 1.15, 2.25, 1.0, Color("#6A4C93"), behaviors["enemy_assassin"]
	)
	enemies_by_id["arcane_caster"] = _make_enemy(
		"arcane_caster", "Arcane Acolyte", CombatEnums.UnitClass.MAGE,
		CombatEnums.AttackType.MAGIC, CombatEnums.DefenseType.ARCANE,
		1300.0, 105.0, 0.80, 1.5, 4.5, Color("#564787"), behaviors["enemy_mage"]
	)

func _make_enemy(
	id: String, dname: String, uclass: CombatEnums.UnitClass,
	atk_t: CombatEnums.AttackType, def_t: CombatEnums.DefenseType,
	hp: float, atk: float, aspd: float, mspd: float, rng: float,
	col: Color, prof: BehaviorProfileData, vscale: float = 1.0
) -> UnitData:
	var e := UnitData.new()
	e.unit_id = id
	e.display_name = dname
	e.faction = CombatEnums.Faction.ENEMY
	e.unit_type = CombatEnums.UnitType.COMBAT
	e.unit_class = uclass
	e.attack_type = atk_t
	e.defense_type = def_t
	e.max_hp = hp
	e.atk = atk
	e.attack_speed = aspd
	e.move_speed = mspd
	e.attack_range = rng
	e.primary_color = col
	e.secondary_color = Color("#2C2836")
	e.visual_scale = vscale
	e.behavior_profile = prof
	return e

func _build_stages() -> void:
	# Stage 01 — First Encounter
	var s1 := StageData.new()
	s1.stage_id = "Stage 01"
	s1.stage_name = "First Encounter"
	s1.description = "Test basic combat, Shepherd's Arc cone AoE, Thorn Shot, Dewdrop Balm, and card rotation."
	s1.enemy_intel_summary = "Intel: Group of street thugs — Light melee fighters in front, Medium ranged units behind."
	s1.default_player_ids = ["nazuna", "kanna", "hitomi"]
	s1.default_player_slots = { "nazuna": Vector2i(2, 1), "kanna": Vector2i(0, 1) }
	s1.enemy_placements = [
		{ "unit_id": "thug_light", "slot": Vector2i(0, 0) },
		{ "unit_id": "thug_light", "slot": Vector2i(0, 1) },
		{ "unit_id": "thug_light", "slot": Vector2i(0, 2) },
		{ "unit_id": "thug_archer", "slot": Vector2i(2, 1) },
	]
	stages.append(s1)

	# Stage 02 — Backline Threat
	var s2 := StageData.new()
	s2.stage_id = "Stage 02"
	s2.stage_name = "Backline Threat"
	s2.description = "Test Kanna's long-range Thorn Shot sniping high-priority backline threats behind a Guardian."
	s2.enemy_intel_summary = "Intel: Heavy Iron Guardian anchoring the frontline with dangerous Backline Snipers behind."
	s2.default_player_ids = ["nazuna", "kanna", "hitomi"]
	s2.default_player_slots = { "nazuna": Vector2i(2, 1), "kanna": Vector2i(0, 0) }
	s2.enemy_placements = [
		{ "unit_id": "heavy_guardian", "slot": Vector2i(0, 1) },
		{ "unit_id": "thug_light", "slot": Vector2i(0, 2) },
		{ "unit_id": "backline_sniper", "slot": Vector2i(2, 0) },
		{ "unit_id": "backline_sniper", "slot": Vector2i(2, 2) },
	]
	stages.append(s2)

	# Stage 03 — Violet Mist
	var s3 := StageData.new()
	s3.stage_id = "Stage 03"
	s3.stage_name = "Violet Mist"
	s3.description = "Add Sumire! Test Magic AoE vs Heavy Defense and 30% Movement Slow crowd control."
	s3.enemy_intel_summary = "Intel: Advancing Heavy Guardians and melee fighters. Magic AoE & Slow recommended."
	s3.default_player_ids = ["nazuna", "kanna", "sumire", "hitomi"]
	s3.default_player_slots = { "nazuna": Vector2i(2, 1), "kanna": Vector2i(0, 0), "sumire": Vector2i(0, 2) }
	s3.enemy_placements = [
		{ "unit_id": "heavy_guardian", "slot": Vector2i(0, 0) },
		{ "unit_id": "heavy_guardian", "slot": Vector2i(0, 2) },
		{ "unit_id": "thug_light", "slot": Vector2i(1, 1) },
		{ "unit_id": "thug_archer", "slot": Vector2i(2, 1) },
	]
	stages.append(s3)

	# Stage 04 — Pink Warden
	var s4 := StageData.new()
	s4.stage_id = "Stage 04"
	s4.stage_name = "Pink Warden"
	s4.description = "Full Wildflowers Party! Test Nadeshiko's Protective Tank intercept behavior and Pink Warden Self-Shield."
	s4.enemy_intel_summary = "Intel: Shadow Raiders diving the backline alongside frontline bruisers and an Arcane caster."
	s4.default_player_ids = ["nadeshiko", "nazuna", "kanna", "sumire", "hitomi"]
	s4.default_player_slots = { "nadeshiko": Vector2i(2, 1), "nazuna": Vector2i(2, 0), "kanna": Vector2i(0, 0), "sumire": Vector2i(0, 2) }
	s4.allow_full_roster_in_story = true
	s4.enemy_placements = [
		{ "unit_id": "heavy_guardian", "slot": Vector2i(0, 1) },
		{ "unit_id": "shadow_assassin", "slot": Vector2i(0, 0) },
		{ "unit_id": "shadow_assassin", "slot": Vector2i(0, 2) },
		{ "unit_id": "arcane_caster", "slot": Vector2i(2, 1) },
	]
	stages.append(s4)
