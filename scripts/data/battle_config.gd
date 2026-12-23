class_name BattleConfig
extends Resource
## Global configurable combat parameters for PRQ 2D Tactical Semi-Auto RPG.

@export_group("2D Battlefield & Party")
@export var battle_unit_pixels: float = 95.0 ## 1 Battle Unit in 2D world pixels (horizontal X)
@export var ground_y_scale: float = 0.46 ## 2.5D floor perspective ratio (Y / X) for ground cones, AoE, and rings
@export var max_combat_units: int = 4
@export var max_support_units: int = 2
@export var unit_collision_radius: float = 38.0 ## In 2D pixels (sized for +50% hero chibi scale)
@export var slot_advance_stagger_sec: float = 0.14 ## Slot 1 leads march, Slot 2..4 follow cleanly
@export var range_stop_hysteresis: float = 0.08 ## Prevents movement jitter at attack range edge

@export_group("2D Battlefield Bounds (World Pixels)")
@export var arena_min_x: float = -540.0
@export var arena_max_x: float = 540.0
@export var arena_min_y: float = 260.0
@export var arena_max_y: float = 540.0

@export_group("Battle Timer & Speed")
@export var default_battle_duration: float = 120.0
@export var aiming_time_scale: float = 0.15 ## Tactical slow-motion while aiming an EX Skill

@export_group("Short EX Skill Scene (M03D)")
@export var enable_ex_skill_scene: bool = true
@export var ex_skill_scene_duration: float = 0.80

@export_group("Boss Defeat Slow Motion (T03-07)")
@export var boss_slowmo_enabled: bool = true
@export var boss_slowmo_time_scale: float = 0.25
@export var boss_slowmo_duration: float = 1.20 ## Real-time seconds (independent of x1/x2 speed & slow-mo scale)
@export var boss_slowmo_ramp_out_ratio: float = 0.30 ## Final 30% smoothly interpolates back to 1.0x

@export_group("Shared Cost & Skill Cards")
@export var max_cost: float = 10.0
@export var initial_cost: float = 5.0
@export var cost_regen_per_second: float = 1.0 / 3.0 ## Legacy fallback
@export var cost_regen_per_combat_unit: float = 0.14 ## Per ALIVE on-field Combat Unit (4 units = 0.56/s; off-field Support excluded)
@export var card_hand_size: int = 3

@export_group("Targeting")
@export var enable_focus_target: bool = true

@export_group("Tactical Retreat AI (Damage-Weighted Pressure)")
@export var retreat_enabled: bool = true
@export var retreat_min_attack_range: float = 2.5 ## Option A: Only Ranged / Middle-Back (range >= 2.5); Guardians & Melee Frontline stand firm
@export var retreat_window_sec: float = 3.0       ## Rolling damage evaluation window
@export var retreat_burst_hp_loss_ratio: float = 0.20 ## Condition A: >= 20% real HP lost in window
@export var retreat_heavy_hit_ratio: float = 0.05     ## Condition B: single hit >= 5% real HP loss
@export var retreat_heavy_hit_count: int = 3          ## Condition B: >= 3 heavy hits in window
@export var retreat_multi_hit_hp_loss_ratio: float = 0.15 ## Condition B: combined real HP loss >= 15%
@export var retreat_chip_ignore_ratio: float = 0.04   ## Hits < 4% Max HP ignored as chip damage
@export var retreat_distance_units: float = 2.2       ## Target retreat distance (~209 px, clamped inside attack_range)
@export var retreat_max_duration_sec: float = 1.0     ## Max time spent retreating per trigger
@export var retreat_cooldown_sec: float = 5.0         ## Cooldown preventing retreat loop

@export_group("Brand Colors")
@export var color_violet: Color = Color("#7953B5")
@export var color_emerald: Color = Color("#25966B")
@export var color_soft_white: Color = Color("#F8F8F5")
@export var color_charcoal: Color = Color("#34303E")
