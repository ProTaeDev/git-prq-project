class_name BehaviorProfileData
extends Resource
## Defines AI combat behavior and targeting policy for a unit.

@export var profile_id: String = ""
@export var display_name: String = ""
@export var archetype: CombatEnums.BehaviorArchetype = CombatEnums.BehaviorArchetype.MELEE_FIGHTER
@export var targeting_policy: CombatEnums.TargetingPolicy = CombatEnums.TargetingPolicy.NEAREST_ENEMY

@export_group("Positioning & Range")
@export var is_ranged: bool = false
@export var preferred_range_ratio: float = 0.85 ## Fraction of attack_range ranged units try to maintain
@export var kite_trigger_ratio: float = 0.40 ## Distance fraction where a damaged ranged unit considers stepping back
@export var can_kite: bool = false
@export var retreat_hp_threshold: float = 0.45 ## Only retreat after taking significant damage (HP <= 45%) and after finishing attack action

@export_group("Protective Tank Logic")
@export var is_protector: bool = false
@export var protect_scan_radius: float = 6.0 ## In Battle Units
@export var protect_threat_distance: float = 2.6 ## Enemy within this distance of an ally counts as threatening
@export var ignore_focus_when_protecting: bool = true
@export var retarget_interval: float = 0.6
