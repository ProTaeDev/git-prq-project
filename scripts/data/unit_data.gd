class_name UnitData
extends Resource
## Data-driven character or enemy definition for PRQ 2D Combat.
## Class defines identity. Position defines placement. Range defines movement.

@export_group("Identity")
@export var unit_id: String = ""
@export var base_character_id: String = "" ## Canonical Base Character ID for asset sharing (equals unit_id on Originals)
@export var is_custom_config: bool = false ## False = Original (Read-Only), True = Custom Editable Config
@export var display_name: String = ""
@export var japanese_name: String = ""
@export var personality_tag: String = ""
@export var faction: CombatEnums.Faction = CombatEnums.Faction.PLAYER
@export var unit_type: CombatEnums.UnitType = CombatEnums.UnitType.COMBAT
@export var unit_class: CombatEnums.UnitClass = CombatEnums.UnitClass.FIGHTER
@export var combat_position: CombatEnums.CombatPosition = CombatEnums.CombatPosition.FRONT
@export var rarity: CombatEnums.Rarity = CombatEnums.Rarity.R
@export var is_initial_party: bool = false

@export_group("2D Visual & Sprite Animation")
@export var primary_color: Color = Color("#25966B")
@export var secondary_color: Color = Color("#F0F1ED")
@export var visual_scale: float = 1.0
@export var sprite_frames_dir: String = "" ## Optional folder containing frame PNGs or SpriteFrames (M2D-04)
@export var ex_cutin_texture_path: String = "" ## Optional anime bust/cut-in PNG for Short EX Skill Scene
@export var ex_voice_path: String = "" ## Optional EX Skill voice line (.wav / .ogg)
@export var run_anim_fps: float = 12.0     ## Configurable FPS (default 12 FPS per M2D-04 spec)

@export_group("Combat Types")
@export var attack_type: CombatEnums.AttackType = CombatEnums.AttackType.SLASH
@export var defense_type: CombatEnums.DefenseType = CombatEnums.DefenseType.LIGHT

@export_group("Base Stats")
@export var max_hp: float = 1000.0
@export var atk: float = 120.0
@export var attack_speed: float = 1.0 ## Attacks per second
@export var move_speed: float = 1.8 ## Battle Units per second
@export var attack_range: float = 1.0 ## In Battle Units (drives Universal Combat AI stopping distance)
@export var is_ranged_projectile: bool = false ## True fires projectile on Normal Attack Impact Event
@export var projectile_speed: float = 10.0 ## Battle Units per second

@export_group("Normal Attack Timing (Decoupled from Animation)")
@export var attack_windup_time: float = 0.28
@export var attack_execution_time: float = 0.10
@export var attack_recovery_time: float = 0.26

@export_group("Normal Attack Pattern (T02-09 Experimental — No Max Targets)")
@export var weapon_type: CombatEnums.WeaponType = CombatEnums.WeaponType.NONE
@export var attack_pattern: CombatEnums.AttackPattern = CombatEnums.AttackPattern.SINGLE
@export var normal_primary_dmg_mult: float = 1.0
@export var normal_secondary_dmg_mult: float = 0.0
@export var normal_arc_angle_deg: float = 110.0
@export var normal_arc_range: float = 2.0
@export var normal_line_length: float = 3.2
@export var normal_line_width: float = 0.9
@export var normal_splash_radius: float = 1.6
@export var collision_radius_px: float = -1.0 ## <= 0 uses BattleConfig.unit_collision_radius

@export_group("Skills")
@export var ex_skill: SkillData
@export var basic_skill: SkillData
@export var enhanced_skill: SkillData
@export var sub_skill: SkillData

func get_asset_character_id() -> String:
	return base_character_id if not base_character_id.is_empty() else unit_id

func get_collision_radius(config: BattleConfig) -> float:
	if collision_radius_px > 0.0:
		return collision_radius_px
	return config.unit_collision_radius if config != null else 38.0

## Deep-clones UnitData including independent SkillData and StatusEffectData instances
## so editing a Custom Config never mutates Original Character Data or another Custom Config.
func clone_unit_data() -> UnitData:
	var copy := UnitData.new()
	copy.unit_id = unit_id
	copy.base_character_id = get_asset_character_id()
	copy.is_custom_config = is_custom_config
	copy.display_name = display_name
	copy.japanese_name = japanese_name
	copy.personality_tag = personality_tag
	copy.faction = faction
	copy.unit_type = unit_type
	copy.unit_class = unit_class
	copy.combat_position = combat_position
	copy.rarity = rarity
	copy.is_initial_party = is_initial_party
	copy.primary_color = primary_color
	copy.secondary_color = secondary_color
	copy.visual_scale = visual_scale
	copy.sprite_frames_dir = sprite_frames_dir
	copy.ex_cutin_texture_path = ex_cutin_texture_path
	copy.ex_voice_path = ex_voice_path
	copy.run_anim_fps = run_anim_fps
	copy.attack_type = attack_type
	copy.defense_type = defense_type
	copy.max_hp = max_hp
	copy.atk = atk
	copy.attack_speed = attack_speed
	copy.move_speed = move_speed
	copy.attack_range = attack_range
	copy.is_ranged_projectile = is_ranged_projectile
	copy.projectile_speed = projectile_speed
	copy.attack_windup_time = attack_windup_time
	copy.attack_execution_time = attack_execution_time
	copy.attack_recovery_time = attack_recovery_time
	copy.weapon_type = weapon_type
	copy.attack_pattern = attack_pattern
	copy.normal_primary_dmg_mult = normal_primary_dmg_mult
	copy.normal_secondary_dmg_mult = normal_secondary_dmg_mult
	copy.normal_arc_angle_deg = normal_arc_angle_deg
	copy.normal_arc_range = normal_arc_range
	copy.normal_line_length = normal_line_length
	copy.normal_line_width = normal_line_width
	copy.normal_splash_radius = normal_splash_radius
	copy.collision_radius_px = collision_radius_px
	copy.ex_skill = _clone_skill(ex_skill)
	copy.basic_skill = _clone_skill(basic_skill)
	copy.enhanced_skill = _clone_skill(enhanced_skill)
	copy.sub_skill = _clone_skill(sub_skill)
	return copy

static func _clone_skill(sk: SkillData) -> SkillData:
	if sk == null:
		return null
	var c := sk.duplicate(false) as SkillData
	var effs: Array[StatusEffectData] = []
	for e in sk.status_effects:
		if e != null:
			effs.append(e.duplicate(false) as StatusEffectData)
	c.status_effects = effs
	return c
