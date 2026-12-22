class_name SkillData
extends Resource
## Data-driven definition for EX, Basic, Enhanced, and Sub Skills.

@export_group("Identity")
@export var skill_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var category: CombatEnums.SkillCategory = CombatEnums.SkillCategory.EX
@export var max_level: int = 5
@export var current_level: int = 1
@export var accent_color: Color = Color("#7953B5")

@export_group("Cost & Targeting")
@export var cost: float = 2.0
@export var targeting_type: CombatEnums.TargetingType = CombatEnums.TargetingType.SINGLE_ENEMY
@export var cast_range: float = 5.0 ## In Battle Units (<= 0 for Self or Global)
@export var is_global_range: bool = false
@export var skill_reach: float = 2.0 ## Cone length in Battle Units
@export var effect_radius: float = 2.5 ## Circular AoE radius in Battle Units
@export var effect_angle_deg: float = 120.0 ## Cone angle in degrees

@export_group("Combat Payload")
@export var attack_type: CombatEnums.AttackType = CombatEnums.AttackType.NONE ## NONE inherits caster's attack_type
@export var damage_multiplier: float = 0.0 ## e.g. 2.5 = 250% ATK
@export var heal_multiplier: float = 0.0 ## e.g. 2.2 = 220% ATK (or healing power)
@export var shield_max_hp_ratio: float = 0.0 ## e.g. 0.30 = 30% caster Max HP
@export var shield_duration: float = 10.0
@export var status_effects: Array[StatusEffectData] = []
@export var projectile_speed: float = 0.0 ## > 0 spawns a skill projectile before impact

@export_group("Prototype Mechanics (T03-05 MK09 Provoke & MK10 Supply Drop)")
@export var provoke_radius: float = 0.0 ## > 0 provokes ALL enemies in radius around caster (NO max target cap!)
@export var provoke_duration: float = 6.0
@export var provoke_affects_boss: bool = true
@export var spawns_supply_drop: bool = false
@export var supply_heal_amount: float = 420.0
@export var supply_duration: float = 14.0
@export var supply_pickup_radius: float = 54.0
@export var supply_require_missing_hp: bool = false

@export_group("Skill Execution Timing (Decoupled from Animation)")
@export var preparation_time: float = 0.50 ## Casting / windup time in Battle Seconds before execution
@export var impact_delay: float = 0.0      ## Optional delay after execution before non-projectile effect lands
@export var recovery_time: float = 0.30    ## Post-cast recovery time before returning to Auto Combat

@export_group("Secondary Skill Trigger Framework")
@export var trigger: CombatEnums.SkillTrigger = CombatEnums.SkillTrigger.NONE
@export var internal_cooldown: float = 5.0
@export var hp_threshold_ratio: float = 0.5
@export var passive_stat_bonus_atk_ratio: float = 0.0
@export var passive_stat_bonus_hp_ratio: float = 0.0
@export var passive_stat_bonus_range: float = 0.0
