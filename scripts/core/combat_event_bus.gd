class_name CombatEventBus
extends Node
## Decoupled Event Bus separating 2D Combat Simulation from Presentation (UI, VFX, Audio).

signal battle_started(stage: StageData)
signal battle_ended(victory: bool, reason: String)
signal battle_state_changed(new_state: CombatEnums.BattleState)

signal attack_started(attacker: Node, target: Node)
signal attack_impact(attacker: Node, target: Node)
signal projectile_launched(source: Node, target: Node, start_pos: Vector2, target_pos: Vector2, color: Color, speed: float, is_skill: bool)
signal skill_scene_started(caster: Node, skill: SkillData, duration: float)
signal skill_scene_updated(progress: float)
signal skill_scene_ended(caster: Node, skill: SkillData)
signal skill_cast_started(caster: Node, skill: SkillData, preparation_time: float)
signal skill_cast_cancelled(caster: Node, skill: SkillData)
signal skill_cast(caster: Node, skill: SkillData, target_pos: Vector2, target_unit: Node)
signal hit_landed(source: Node, target: Node, position: Vector2, attack_type: CombatEnums.AttackType, is_skill: bool)

signal damage_applied(source: Node, target: Node, final_damage: float, shield_absorbed: float, type_multiplier: float, attack_type: CombatEnums.AttackType, is_skill: bool)
signal heal_applied(source: Node, target: Node, heal_amount: float)

signal shield_applied(source: Node, target: Node, amount: float, duration: float, skill_id: String)
signal shield_hit(target: Node, absorbed: float, remaining_shield: float)
signal shield_broken(target: Node, expired: bool)

signal buff_applied(source: Node, target: Node, effect: StatusEffectData)
signal debuff_applied(source: Node, target: Node, effect: StatusEffectData)
signal status_removed(target: Node, effect_type: CombatEnums.StatusEffectType)

signal unit_defeated(unit: Node, killer: Node)
signal focus_target_changed(target: Node)

# T02-12 PvE Stage & Wave Events
signal pve_stage_started(stage_name: String, total_waves: int, single_wave_mode: bool)
signal wave_started(wave_number: int, total_waves: int, wave_name: String, enemy_count: int)
signal wave_transition_started(next_wave_number: int, total_waves: int, next_wave_name: String, delay_sec: float)

# T03-01 Boss Skill & Telegraph Events
signal boss_skill_telegraph_started(boss: Node, telegraph: Dictionary)
signal boss_skill_telegraph_updated(boss: Node, telegraph: Dictionary)
signal boss_skill_executed(boss: Node, skill: BossSkillData, hit_units: Array, total_damage: float)
signal boss_skill_cancelled(boss: Node, skill: BossSkillData, interrupted: bool)

# T03-07 Boss Defeat Slow Motion Events
signal boss_defeat_slowmo_started(boss: Node, duration_sec: float, time_scale: float)
signal boss_defeat_slowmo_ended()

# T03-05 Interactive Supply Drop Events (MK10)
signal supply_drop_spawned(supply: Node, caster: Node, world_pos: Vector2)
signal supply_drop_picked_up(supply: Node, picker: Node, heal_amount: float)
signal supply_drop_expired(supply: Node)
