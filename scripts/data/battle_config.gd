class_name BattleConfig
extends Resource
## Global configurable combat parameters (all Balance Candidates live here).

@export_group("Battlefield & Formation")
@export var battle_unit_size: float = 3.6 ## 1 Battle Unit in 3D meters (formation slot center spacing)
@export var formation_gap_units: float = 6.0 ## Wide central gap between Player Front and Enemy Front (~21.6m)
@export var max_combat_units: int = 4
@export var max_support_units: int = 2
@export var unit_collision_radius: float = 0.72

@export_group("Battle Timer & Speed")
@export var default_battle_duration: float = 120.0
@export var aiming_time_scale: float = 0.15 ## Tactical slow-motion while aiming an EX Skill

@export_group("Short EX Skill Scene (M03D)")
@export var enable_ex_skill_scene: bool = true
@export var ex_skill_scene_duration: float = 0.80 ## Duration in seconds (scales with Battle Speed)

@export_group("Shared Cost & Skill Cards")
@export var max_cost: float = 10.0
@export var initial_cost: float = 5.0
@export var cost_regen_per_second: float = 1.0 / 3.0 ## Default: 1 cost per 3 seconds
@export var card_hand_size: int = 3

@export_group("Targeting & AI")
@export var enable_focus_target: bool = true
@export var protect_retarget_cooldown: float = 1.5 ## Prevents tank oscillation
@export var protect_intercept_distance: float = 1.15 ## Battle Units in front of threatened ally

@export_group("Brand Colors")
@export var color_violet: Color = Color("#7953B5")
@export var color_emerald: Color = Color("#25966B")
@export var color_soft_white: Color = Color("#F8F8F5")
@export var color_charcoal: Color = Color("#34303E")
