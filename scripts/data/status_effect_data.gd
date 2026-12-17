class_name StatusEffectData
extends Resource
## Configuration for a status effect (Heal, Shield, Slow, ATK Up, Damage Reduction).

@export var effect_id: String = ""
@export var display_name: String = ""
@export var effect_type: CombatEnums.StatusEffectType = CombatEnums.StatusEffectType.SLOW
@export var magnitude: float = 0.30 ## e.g. 0.30 for 30% slow, 30% Max HP shield, or 30% ATK up
@export var duration: float = 6.0 ## Seconds (0 = instant or permanent passive)
@export var stack_policy: CombatEnums.StackPolicy = CombatEnums.StackPolicy.REFRESH_DURATION
@export var tint_color: Color = Color("#7953B5")
