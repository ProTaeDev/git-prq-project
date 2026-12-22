class_name BossSkillData
extends Resource
## Data-driven Boss Skill Configuration (T03-01 — Blue Archive-inspired Telegraph & Conditional Rotation).
## Persistent with Enemy Configuration JSON and editable inside EnemyEditorModal.

@export var skill_id: String = ""
@export var skill_name: String = "Boss Skill"
@export var enabled: bool = true
@export var trigger_type: CombatEnums.BossTriggerType = CombatEnums.BossTriggerType.ROTATION
@export var trigger_value: float = 0.0 ## HP Threshold ratio (e.g. 0.50 = 50% HP) OR Timer seconds (e.g. 25.0)
@export var priority: int = 10 ## Higher priority interrupts/wins when multiple conditional skills trigger simultaneously
@export var rotation_order: int = 0
@export var cast_time: float = 1.6 ## Telegraph warning duration before Execution
@export var recovery_time: float = 0.8 ## Post-execution recovery before next action
@export var damage_multiplier: float = 1.8
@export var attack_type: CombatEnums.AttackType = CombatEnums.AttackType.STRIKE
@export var target_selection: CombatEnums.BossTargetPolicy = CombatEnums.BossTargetPolicy.SELF_AROUND
@export var attack_area_type: CombatEnums.BossAreaType = CombatEnums.BossAreaType.CIRCLE
@export var attack_area_size: float = 2.4 ## Radius (Circle/Multi Circle) or Length (Line) in Battle Units
@export var attack_area_width: float = 1.15 ## Width (Line) in Battle Units
@export var multi_circle_count: int = 3 ## Number of simultaneous circles (Multi Circle)
@export var repeat_condition: bool = false ## False = one-shot (HP Threshold / one-time Timer), True = repeating Timer
@export var interruptible: bool = true
@export var normal_attacks_before: int = 1 ## Normal attacks executed before this Rotation skill fires

func clone() -> BossSkillData:
	var c := BossSkillData.new()
	c.skill_id = skill_id
	c.skill_name = skill_name
	c.enabled = enabled
	c.trigger_type = trigger_type
	c.trigger_value = trigger_value
	c.priority = priority
	c.rotation_order = rotation_order
	c.cast_time = cast_time
	c.recovery_time = recovery_time
	c.damage_multiplier = damage_multiplier
	c.attack_type = attack_type
	c.target_selection = target_selection
	c.attack_area_type = attack_area_type
	c.attack_area_size = attack_area_size
	c.attack_area_width = attack_area_width
	c.multi_circle_count = multi_circle_count
	c.repeat_condition = repeat_condition
	c.interruptible = interruptible
	c.normal_attacks_before = normal_attacks_before
	return c

func to_dict() -> Dictionary:
	return {
		"skill_id": skill_id,
		"skill_name": skill_name,
		"enabled": enabled,
		"trigger_type": int(trigger_type),
		"trigger_value": trigger_value,
		"priority": priority,
		"rotation_order": rotation_order,
		"cast_time": cast_time,
		"recovery_time": recovery_time,
		"damage_multiplier": damage_multiplier,
		"attack_type": int(attack_type),
		"target_selection": int(target_selection),
		"attack_area_type": int(attack_area_type),
		"attack_area_size": attack_area_size,
		"attack_area_width": attack_area_width,
		"multi_circle_count": multi_circle_count,
		"repeat_condition": repeat_condition,
		"interruptible": interruptible,
		"normal_attacks_before": normal_attacks_before,
	}

static func from_dict(d: Dictionary) -> BossSkillData:
	var s := BossSkillData.new()
	s.skill_id = str(d.get("skill_id", "boss_skill"))
	s.skill_name = str(d.get("skill_name", "Boss Skill"))
	s.enabled = bool(d.get("enabled", true))
	s.trigger_type = int(d.get("trigger_type", int(CombatEnums.BossTriggerType.ROTATION))) as CombatEnums.BossTriggerType
	s.trigger_value = float(d.get("trigger_value", 0.0))
	s.priority = int(d.get("priority", 10))
	s.rotation_order = int(d.get("rotation_order", 0))
	s.cast_time = maxf(0.2, float(d.get("cast_time", 1.6)))
	s.recovery_time = maxf(0.1, float(d.get("recovery_time", 0.8)))
	s.damage_multiplier = maxf(0.0, float(d.get("damage_multiplier", 1.8)))
	s.attack_type = int(d.get("attack_type", int(CombatEnums.AttackType.STRIKE))) as CombatEnums.AttackType
	s.target_selection = int(d.get("target_selection", int(CombatEnums.BossTargetPolicy.SELF_AROUND))) as CombatEnums.BossTargetPolicy
	s.attack_area_type = int(d.get("attack_area_type", int(CombatEnums.BossAreaType.CIRCLE))) as CombatEnums.BossAreaType
	s.attack_area_size = maxf(0.4, float(d.get("attack_area_size", 2.4)))
	s.attack_area_width = maxf(0.4, float(d.get("attack_area_width", 1.15)))
	s.multi_circle_count = clampi(int(d.get("multi_circle_count", 3)), 1, 8)
	s.repeat_condition = bool(d.get("repeat_condition", false))
	s.interruptible = bool(d.get("interruptible", true))
	s.normal_attacks_before = maxi(0, int(d.get("normal_attacks_before", 1)))
	return s
