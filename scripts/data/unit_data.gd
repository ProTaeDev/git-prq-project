class_name UnitData
extends Resource
## Data-driven character or enemy definition. No Wildflowers logic is hardcoded in Combat Engine.

@export_group("Identity")
@export var unit_id: String = ""
@export var display_name: String = ""
@export var japanese_name: String = ""
@export var personality_tag: String = ""
@export var faction: CombatEnums.Faction = CombatEnums.Faction.PLAYER
@export var unit_type: CombatEnums.UnitType = CombatEnums.UnitType.COMBAT
@export var unit_class: CombatEnums.UnitClass = CombatEnums.UnitClass.FIGHTER
@export var rarity: CombatEnums.Rarity = CombatEnums.Rarity.R
@export var is_initial_party: bool = false

@export_group("Visual Identity")
@export var primary_color: Color = Color("#25966B")
@export var secondary_color: Color = Color("#F0F1ED")
@export var visual_scale: float = 1.0
@export var custom_model_scene_path: String = "" ## Optional .glb / .tscn path (e.g. res://assets/models/nazuna.glb)
@export var custom_model_script: Script = null   ## Optional procedural 3D model builder fallback

@export_group("Combat Types")
@export var attack_type: CombatEnums.AttackType = CombatEnums.AttackType.SLASH
@export var defense_type: CombatEnums.DefenseType = CombatEnums.DefenseType.LIGHT

@export_group("Base Stats")
@export var max_hp: float = 1000.0
@export var atk: float = 120.0
@export var attack_speed: float = 1.0 ## Attacks per second
@export var move_speed: float = 1.8 ## Battle Units per second
@export var attack_range: float = 1.0 ## In Battle Units
@export var projectile_speed: float = 12.0 ## Battle Units per second (used when ranged)

@export_group("Normal Attack Animation Timing (M03C)")
@export var attack_windup_time: float = 0.28    ## Anticipation wind-up before Impact Event
@export var attack_execution_time: float = 0.10 ## Active strike / release follow window
@export var attack_recovery_time: float = 0.26  ## Post-strike settle back to Auto Combat

@export_group("AI & Skills")
@export var behavior_profile: BehaviorProfileData
@export var ex_skill: SkillData
@export var basic_skill: SkillData
@export var enhanced_skill: SkillData
@export var sub_skill: SkillData
