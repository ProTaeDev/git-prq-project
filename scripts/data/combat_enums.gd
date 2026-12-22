class_name CombatEnums
extends RefCounted
## Core enumerations for Party Re:Quest (PRQ) — 2D Tactical Semi-Auto RPG.

enum Faction {
	PLAYER,
	ENEMY,
}

enum UnitType {
	COMBAT,
	SUPPORT,
}

enum CombatPosition {
	FRONT,
	MIDDLE,
	BACK,
}

enum UnitClass {
	FIGHTER,
	ARCHER,
	PRIEST,
	MAGE,
	GUARDIAN,
	ASSASSIN,
	HEALER,
	BOSS,
}

enum Rarity {
	R,
	SR,
	SSR,
}

enum AttackType {
	NONE,
	SLASH,
	PIERCE,
	STRIKE,
	MAGIC,
}

enum DefenseType {
	LIGHT,
	MEDIUM,
	HEAVY,
	ARCANE,
}

enum EnemyTier {
	SMALL,
	MEDIUM,
	BOSS,
}

enum SpawnFormation {
	CLUSTERED,
	LINEAR,
	SPREAD,
	CENTER,
	RANDOM,
	MANUAL,
}

enum SkillCategory {
	EX,
	BASIC,
	ENHANCED,
	SUB,
}

enum TargetingType {
	DIRECTIONAL_CONE,
	SINGLE_ENEMY,
	SINGLE_ALLY,
	CIRCULAR_GROUND,
	SELF,
}

enum AIState {
	IDLE,
	ADVANCE,
	ACQUIRE_TARGET,
	MOVE,
	ATTACK,
	CAST_SKILL,
	DEFEATED,
}

enum UnitAnimState {
	IDLE,
	RUN,
	ATTACK_WINDUP,
	ATTACK_EXECUTION,
	ATTACK_RECOVERY,
	SKILL_CAST,
	SKILL_RECOVERY,
	HIT,
	DEFEATED,
}

enum StatusEffectType {
	HEAL,
	SHIELD,
	SLOW,
	ATK_UP,
	DAMAGE_REDUCTION,
}

enum StackPolicy {
	REFRESH_DURATION,
	REPLACE_SAME_SOURCE,
	STACK_INDEPENDENT,
}

enum SkillTrigger {
	NONE,
	ON_BATTLE_START,
	ON_ATTACK,
	ON_HIT,
	ON_DAMAGE_TAKEN,
	ON_ALLY_THREATENED,
	ON_HP_THRESHOLD,
	ON_INTERVAL,
	ON_SKILL_CAST,
	ON_STATUS_APPLIED,
}

enum BattleState {
	PRE_BATTLE,
	RUNNING,
	PAUSED,
	VICTORY,
	DEFEAT,
}

enum GameMode {
	STORY,
	SANDBOX,
}

static func combat_position_name(p: CombatPosition) -> String:
	match p:
		CombatPosition.FRONT: return "FRONT"
		CombatPosition.MIDDLE: return "MID"
		CombatPosition.BACK: return "BACK"
		_: return "MID"

static func attack_type_name(t: AttackType) -> String:
	match t:
		AttackType.SLASH: return "Slash"
		AttackType.PIERCE: return "Pierce"
		AttackType.STRIKE: return "Strike"
		AttackType.MAGIC: return "Magic"
		_: return "Neutral"

static func defense_type_name(t: DefenseType) -> String:
	match t:
		DefenseType.LIGHT: return "Light"
		DefenseType.MEDIUM: return "Medium"
		DefenseType.HEAVY: return "Heavy"
		DefenseType.ARCANE: return "Arcane"
		_: return "—"

static func attack_type_color(t: AttackType) -> Color:
	match t:
		AttackType.SLASH: return Color("#E05A5A")   # Red
		AttackType.PIERCE: return Color("#E8B931")  # Yellow
		AttackType.STRIKE: return Color("#4B8FD6")  # Blue
		AttackType.MAGIC: return Color("#8E5CD6")   # Violet
		_: return Color("#80828D")                  # Neutral (Support / TBD)

static func attack_type_icon(t: AttackType) -> String:
	match t:
		AttackType.SLASH: return "SL"
		AttackType.PIERCE: return "PI"
		AttackType.STRIKE: return "ST"
		AttackType.MAGIC: return "MG"
		_: return "NT"

static func defense_type_color(t: DefenseType) -> Color:
	match t:
		DefenseType.LIGHT: return Color("#E05A5A")   # Red armor
		DefenseType.MEDIUM: return Color("#E8B931")  # Yellow armor
		DefenseType.HEAVY: return Color("#4B8FD6")   # Blue armor
		DefenseType.ARCANE: return Color("#9B6FE3")  # Purple armor
		_: return Color("#8E8A99")

static func rarity_name(r: Rarity) -> String:
	match r:
		Rarity.R: return "R"
		Rarity.SR: return "SR"
		Rarity.SSR: return "SSR"
		_: return "R"

static func unit_class_name(c: UnitClass) -> String:
	match c:
		UnitClass.FIGHTER: return "Fighter"
		UnitClass.ARCHER: return "Archer"
		UnitClass.PRIEST: return "Priest"
		UnitClass.MAGE: return "Mage"
		UnitClass.GUARDIAN: return "Guardian"
		UnitClass.ASSASSIN: return "Assassin"
		UnitClass.HEALER: return "Healer"
		UnitClass.BOSS: return "Boss"
		_: return "Unit"

static func enemy_tier_name(t: EnemyTier) -> String:
	match t:
		EnemyTier.SMALL: return "Small"
		EnemyTier.MEDIUM: return "Medium"
		EnemyTier.BOSS: return "Boss"
		_: return "Medium"

static func enemy_tier_symbol(t: EnemyTier) -> String:
	match t:
		EnemyTier.SMALL: return "●"
		EnemyTier.MEDIUM: return "◉"
		EnemyTier.BOSS: return "♛"
		_: return "◉"

static func enemy_tier_color(t: EnemyTier) -> Color:
	match t:
		EnemyTier.SMALL: return Color("#58D1A3")
		EnemyTier.MEDIUM: return Color("#E8B931")
		EnemyTier.BOSS: return Color("#E85D75")
		_: return Color("#E8B931")

static func spawn_formation_name(f: SpawnFormation) -> String:
	match f:
		SpawnFormation.CLUSTERED: return "Clustered"
		SpawnFormation.LINEAR: return "Linear"
		SpawnFormation.SPREAD: return "Spread"
		SpawnFormation.CENTER: return "Center"
		SpawnFormation.RANDOM: return "Random"
		SpawnFormation.MANUAL: return "Manual"
		_: return "Clustered"
