class_name SpriteAnimator2D
extends RefCounted
## 2D Character Animation Controller (M2D-01 / M2D-04).
## Decoupled from Combat Logic: visual animation follows CombatUnit.anim_state;
## damage and skill impacts are ALWAYS driven by Combat Logic, never sprite frames.
##
## Supports two seamlessly interchangeable visual backends:
## 1) Frame-based AnimatedSprite2D (PNG frames / SpriteFrames, battle_delta-synced FPS)
## 2) Procedural 2D Anime Chibi Placeholder rig (body_pivot + weapon_pivot)

var animated_sprite: AnimatedSprite2D = null
var body_pivot: Node2D = null
var weapon_pivot: Node2D = null
var unit_class: CombatEnums.UnitClass = CombatEnums.UnitClass.FIGHTER
var facing_sign: float = 1.0 # +1.0 Player (Right), -1.0 Enemy (Left)
var run_fps: float = 12.0
var idle_fps: float = 6.0

var _time: float = 0.0
var _frame_accum: float = 0.0
var _last_state: CombatEnums.UnitAnimState = CombatEnums.UnitAnimState.IDLE
var _current_anim_name: StringName = &"idle"
var _base_weapon_pos: Vector2 = Vector2.ZERO
var _base_weapon_rot: float = 0.0

## Builds a SpriteFrames resource from individual PNG frames in a directory:
##   idle_*.png, run_*.png, normal_attack_*.png / attack_*.png, ex_skill_*.png / ex_*.png, hit_*.png, defeat_*.png
static func build_sprite_frames_from_dir(dir_path: String, p_run_fps: float = 12.0, p_idle_fps: float = 6.0) -> SpriteFrames:
	if dir_path.is_empty():
		return null
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return null

	var files: Array[String] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.to_lower().ends_with(".png"):
			files.append(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	files.sort()

	if files.is_empty():
		return null

	var groups: Dictionary = {
		&"idle": [],
		&"run": [],
		&"normal_attack": [],
		&"ex_skill": [],
		&"hit": [],
		&"defeat": [],
	}

	for f in files:
		var low := f.to_lower()
		var full_path := dir_path.path_join(f)
		if low.begins_with("idle"):
			groups[&"idle"].append(full_path)
		elif low.begins_with("run"):
			groups[&"run"].append(full_path)
		elif low.begins_with("normal_attack") or low.begins_with("attack"):
			groups[&"normal_attack"].append(full_path)
		elif low.begins_with("ex_skill") or low.begins_with("ex_"):
			groups[&"ex_skill"].append(full_path)
		elif low.begins_with("hit"):
			groups[&"hit"].append(full_path)
		elif low.begins_with("defeat"):
			groups[&"defeat"].append(full_path)

	var frames := SpriteFrames.new()
	if frames.has_animation(&"default"):
		frames.remove_animation(&"default")

	var loaded_any := false
	for anim_name in groups.keys():
		var paths: Array = groups[anim_name]
		if paths.is_empty():
			continue
		frames.add_animation(anim_name)
		var is_loop: bool = (anim_name == &"idle" or anim_name == &"run")
		frames.set_animation_loop(anim_name, is_loop)
		var fps: float = p_run_fps if anim_name == &"run" else (p_idle_fps if anim_name == &"idle" else p_run_fps)
		frames.set_animation_speed(anim_name, maxf(1.0, fps))
		for p in paths:
			var tex := ResourceLoader.load(p) as Texture2D
			if tex != null:
				frames.add_frame(anim_name, tex)
				loaded_any = true

	return frames if loaded_any else null

func setup(
	p_body_pivot: Node2D,
	p_weapon_pivot: Node2D,
	p_unit_class: CombatEnums.UnitClass,
	p_facing_sign: float,
	p_animated_sprite: AnimatedSprite2D = null,
	p_run_fps: float = 12.0
) -> void:
	body_pivot = p_body_pivot
	weapon_pivot = p_weapon_pivot
	unit_class = p_unit_class
	facing_sign = p_facing_sign
	animated_sprite = p_animated_sprite
	run_fps = maxf(1.0, p_run_fps)
	if weapon_pivot != null:
		_base_weapon_pos = weapon_pivot.position
		_base_weapon_rot = weapon_pivot.rotation

func set_facing_sign(new_sign: float) -> void:
	var s: float = 1.0 if new_sign >= 0.0 else -1.0
	if is_equal_approx(facing_sign, s):
		return
	facing_sign = s
	_base_weapon_pos.x = absf(_base_weapon_pos.x) * s
	if weapon_pivot != null:
		weapon_pivot.position.x = _base_weapon_pos.x

func set_sprite_frames(frames: SpriteFrames) -> void:
	if animated_sprite == null or frames == null:
		return
	animated_sprite.sprite_frames = frames
	if frames.has_animation(&"run"):
		frames.set_animation_speed(&"run", run_fps)
	if frames.has_animation(&"idle"):
		animated_sprite.animation = &"idle"
		_current_anim_name = &"idle"
	elif frames.has_animation(&"run"):
		animated_sprite.animation = &"run"
		_current_anim_name = &"run"
	animated_sprite.frame = 0
	animated_sprite.visible = true

func has_sprite_frames() -> bool:
	return animated_sprite != null and animated_sprite.visible and animated_sprite.sprite_frames != null

func get_active_animation_name() -> StringName:
	return _current_anim_name

func step(battle_delta: float, state: CombatEnums.UnitAnimState, phase_progress: float) -> void:
	if body_pivot == null or not is_instance_valid(body_pivot):
		return
	if battle_delta <= 0.0:
		return

	_time += battle_delta

	if has_sprite_frames():
		var has_dedicated_clip := _step_animated_sprite(battle_delta, state, phase_progress)
		_step_sprite_backed_rig(state, phase_progress, has_dedicated_clip)
	else:
		_step_procedural_rig(state, phase_progress)

	_last_state = state

## Advances AnimatedSprite2D deterministically with battle_delta (respects Pause, Speed x1/x2, Slow-Mo!).
## Syncs Normal Attack & EX Skill phases directly to exact attack frames (Wind-up -> Impact -> Recovery).
func _step_animated_sprite(battle_delta: float, state: CombatEnums.UnitAnimState, phase_progress: float) -> bool:
	var sf: SpriteFrames = animated_sprite.sprite_frames
	var p := clampf(phase_progress, 0.0, 1.0)

	# Phase-locked Normal Attack sync:
	# - 8-frame Bow Draw/Shoot (e.g. Kanna: 0..4 Draw/Aim -> 5 Release -> 6..7 Recovery)
	# - 5-frame Sword Slash (e.g. Nazuna: 0..1 Ready/Wind-up -> 2 Slash Impact -> 3..4 Recovery)
	if state in [
		CombatEnums.UnitAnimState.ATTACK_WINDUP,
		CombatEnums.UnitAnimState.ATTACK_EXECUTION,
		CombatEnums.UnitAnimState.ATTACK_RECOVERY,
	] and sf.has_animation(&"normal_attack"):
		var n_frames: int = sf.get_frame_count(&"normal_attack")
		if n_frames >= 8:
			_current_anim_name = &"normal_attack"
			animated_sprite.animation = &"normal_attack"
			match state:
				CombatEnums.UnitAnimState.ATTACK_WINDUP:
					animated_sprite.frame = mini(4, int(floor(p * 5.0)))
				CombatEnums.UnitAnimState.ATTACK_EXECUTION:
					animated_sprite.frame = 5
				CombatEnums.UnitAnimState.ATTACK_RECOVERY:
					animated_sprite.frame = 6 if p < 0.50 else 7
			return true
		elif n_frames >= 5:
			_current_anim_name = &"normal_attack"
			animated_sprite.animation = &"normal_attack"
			match state:
				CombatEnums.UnitAnimState.ATTACK_WINDUP:
					animated_sprite.frame = 0 if p < 0.40 else 1
				CombatEnums.UnitAnimState.ATTACK_EXECUTION:
					animated_sprite.frame = 2
				CombatEnums.UnitAnimState.ATTACK_RECOVERY:
					animated_sprite.frame = 3 if p < 0.55 else 4
			return true

	# EX Skill phase-locked pose using normal_attack frames if dedicated ex_skill frames aren't present
	if state in [
		CombatEnums.UnitAnimState.SKILL_CAST,
		CombatEnums.UnitAnimState.SKILL_RECOVERY,
	] and not sf.has_animation(&"ex_skill") and sf.has_animation(&"normal_attack"):
		var n_frames: int = sf.get_frame_count(&"normal_attack")
		if n_frames >= 8:
			_current_anim_name = &"normal_attack"
			animated_sprite.animation = &"normal_attack"
			if state == CombatEnums.UnitAnimState.SKILL_CAST:
				animated_sprite.frame = clampi(1 + int(floor(p * 4.0)), 1, 4) # Draw & hold glowing full-draw aim!
			else:
				animated_sprite.frame = 5 if p < 0.45 else (6 if p < 0.78 else 7)
			return true # Keep pure sprite proportions without procedural squash/stretch!
		elif n_frames >= 5:
			_current_anim_name = &"normal_attack"
			animated_sprite.animation = &"normal_attack"
			if state == CombatEnums.UnitAnimState.SKILL_CAST:
				animated_sprite.frame = 1 # Overhead sword raised while charging!
			else:
				animated_sprite.frame = 2 if p < 0.45 else (3 if p < 0.80 else 4)
			return false

	var target_anim: StringName = &"idle"
	match state:
		CombatEnums.UnitAnimState.IDLE:
			target_anim = &"idle"
		CombatEnums.UnitAnimState.RUN:
			target_anim = &"run"
		CombatEnums.UnitAnimState.ATTACK_WINDUP, CombatEnums.UnitAnimState.ATTACK_EXECUTION, CombatEnums.UnitAnimState.ATTACK_RECOVERY:
			target_anim = &"normal_attack"
		CombatEnums.UnitAnimState.SKILL_CAST, CombatEnums.UnitAnimState.SKILL_RECOVERY:
			target_anim = &"ex_skill"
		CombatEnums.UnitAnimState.HIT:
			target_anim = &"hit"
		CombatEnums.UnitAnimState.DEFEATED:
			target_anim = &"defeat"

	var dedicated: bool = sf.has_animation(target_anim) and sf.get_frame_count(target_anim) > 0
	var resolved_anim: StringName = target_anim
	if not dedicated:
		if state in [CombatEnums.UnitAnimState.ATTACK_EXECUTION, CombatEnums.UnitAnimState.SKILL_RECOVERY] and sf.has_animation(&"run"):
			resolved_anim = &"run"
		elif sf.has_animation(&"idle"):
			resolved_anim = &"idle"
		elif sf.has_animation(&"run"):
			resolved_anim = &"run"

	if _current_anim_name != resolved_anim or (dedicated and state != _last_state):
		_current_anim_name = resolved_anim
		_frame_accum = 0.0
		animated_sprite.animation = resolved_anim
		animated_sprite.frame = 0

	var frame_count: int = sf.get_frame_count(resolved_anim)
	if frame_count > 1:
		var fps: float = maxf(1.0, sf.get_animation_speed(resolved_anim))
		var is_loop: bool = sf.get_animation_loop(resolved_anim)
		_frame_accum += battle_delta * fps
		if is_loop:
			var idx: int = int(floor(_frame_accum)) % frame_count
			animated_sprite.frame = idx
		else:
			var idx: int = mini(frame_count - 1, int(floor(_frame_accum)))
			animated_sprite.frame = idx

	return dedicated

## Applies subtle motion ONLY for states that do not yet have dedicated SpriteFrames clips
## so real Idle/Run frames never get double-bounced!
func _step_sprite_backed_rig(state: CombatEnums.UnitAnimState, phase_progress: float, has_dedicated_clip: bool) -> void:
	if has_dedicated_clip:
		body_pivot.position = Vector2.ZERO
		body_pivot.rotation = 0.0
		body_pivot.scale = Vector2.ONE
		return

	var p := clampf(phase_progress, 0.0, 1.0)
	var body_pos := Vector2.ZERO
	var body_rot := 0.0
	var body_scale := Vector2.ONE

	match state:
		CombatEnums.UnitAnimState.ATTACK_WINDUP:
			var ease_p := 1.0 - pow(1.0 - p, 2.0)
			body_pos = Vector2(-10.0 * ease_p * facing_sign, -3.0 * ease_p)
			body_rot = -0.14 * ease_p * facing_sign
		CombatEnums.UnitAnimState.ATTACK_EXECUTION:
			var snap := sin(p * PI)
			body_pos = Vector2(20.0 * snap * facing_sign, -3.0 * snap)
			body_rot = 0.18 * snap * facing_sign
			body_scale = Vector2(1.06, 0.95)
		CombatEnums.UnitAnimState.ATTACK_RECOVERY:
			var inv := 1.0 - p
			body_pos.x = 9.0 * inv * facing_sign
			body_rot = 0.10 * inv * facing_sign
		CombatEnums.UnitAnimState.SKILL_CAST:
			var pulse := sin(_time * 16.0)
			body_pos.y = -5.0 - 4.0 * p + pulse * 1.8
			body_scale = Vector2(1.0 + 0.05 * p, 1.0 + 0.05 * p)
			body_rot = -0.08 * p * facing_sign
		CombatEnums.UnitAnimState.SKILL_RECOVERY:
			var inv := 1.0 - p
			body_pos = Vector2(14.0 * inv * facing_sign, -4.0 * inv)
			body_rot = 0.12 * inv * facing_sign
		CombatEnums.UnitAnimState.HIT:
			var recoil := sin(p * PI)
			body_pos.x = -10.0 * recoil * facing_sign
			body_rot = -0.12 * recoil * facing_sign
		CombatEnums.UnitAnimState.DEFEATED:
			body_pos.y = 14.0
			body_rot = -1.30 * facing_sign

	body_pivot.position = body_pos
	body_pivot.rotation = body_rot
	body_pivot.scale = body_scale

func _step_procedural_rig(state: CombatEnums.UnitAnimState, phase_progress: float) -> void:
	var p := clampf(phase_progress, 0.0, 1.0)
	var body_pos := Vector2.ZERO
	var body_rot := 0.0
	var body_scale := Vector2.ONE
	var weap_pos := _base_weapon_pos
	var weap_rot := _base_weapon_rot

	var is_ranged: bool = unit_class in [CombatEnums.UnitClass.ARCHER, CombatEnums.UnitClass.MAGE]

	match state:
		CombatEnums.UnitAnimState.IDLE:
			var breath := sin(_time * 3.2)
			body_pos.y = -absf(breath) * 2.2
			body_scale = Vector2(1.0 - breath * 0.015, 1.0 + breath * 0.025)
			weap_rot = _base_weapon_rot + sin(_time * 2.6) * 0.04

		CombatEnums.UnitAnimState.RUN:
			var stride := sin(_time * 12.0)
			body_pos.y = -absf(stride) * 7.5
			body_rot = 0.08 * facing_sign + stride * 0.04
			body_scale = Vector2(1.0 + absf(stride) * 0.03, 1.0 - absf(stride) * 0.03)
			weap_pos = _base_weapon_pos + Vector2(stride * 3.0, -absf(stride) * 2.0)
			weap_rot = _base_weapon_rot - 0.14 * facing_sign + stride * 0.12

		CombatEnums.UnitAnimState.ATTACK_WINDUP:
			var ease_p := 1.0 - pow(1.0 - p, 2.0)
			if is_ranged:
				body_pos.x = -6.0 * ease_p * facing_sign
				body_rot = -0.08 * ease_p * facing_sign
				weap_pos = _base_weapon_pos + Vector2(-5.0 * ease_p * facing_sign, -4.0 * ease_p)
				weap_rot = _base_weapon_rot - 0.18 * ease_p * facing_sign
			else:
				body_pos = Vector2(-10.0 * ease_p * facing_sign, -4.0 * ease_p)
				body_rot = -0.18 * ease_p * facing_sign
				weap_pos = _base_weapon_pos + Vector2(-8.0 * ease_p * facing_sign, -12.0 * ease_p)
				weap_rot = _base_weapon_rot - 1.15 * ease_p * facing_sign

		CombatEnums.UnitAnimState.ATTACK_EXECUTION:
			var snap := sin(p * PI)
			if is_ranged:
				body_pos.x = -8.0 * snap * facing_sign
				body_scale = Vector2(1.06, 0.95)
				weap_pos = _base_weapon_pos + Vector2(6.0 * (1.0 - p) * facing_sign, -2.0)
				weap_rot = _base_weapon_rot + 0.12 * snap * facing_sign
			else:
				body_pos = Vector2(18.0 * snap * facing_sign, -3.0 * snap)
				body_rot = 0.22 * snap * facing_sign
				body_scale = Vector2(1.08, 0.94)
				weap_pos = _base_weapon_pos + Vector2(14.0 * facing_sign, 4.0)
				weap_rot = _base_weapon_rot + 1.05 * facing_sign

		CombatEnums.UnitAnimState.ATTACK_RECOVERY:
			var inv := 1.0 - p
			if is_ranged:
				body_pos.x = -4.0 * inv * facing_sign
			else:
				body_pos.x = 8.0 * inv * facing_sign
				body_rot = 0.12 * inv * facing_sign
				weap_rot = _base_weapon_rot + 0.55 * inv * facing_sign

		CombatEnums.UnitAnimState.SKILL_CAST:
			var pulse := sin(_time * 16.0)
			body_pos.y = -6.0 - 4.0 * p + pulse * 2.0
			body_scale = Vector2(1.0 + 0.06 * p, 1.0 + 0.06 * p)
			body_rot = -0.10 * p * facing_sign
			weap_pos = _base_weapon_pos + Vector2(0.0, -14.0 * p)
			weap_rot = _base_weapon_rot - 0.85 * p * facing_sign

		CombatEnums.UnitAnimState.SKILL_RECOVERY:
			var inv := 1.0 - p
			body_pos = Vector2(12.0 * inv * facing_sign, -4.0 * inv)
			body_rot = 0.14 * inv * facing_sign
			weap_rot = _base_weapon_rot + 0.70 * inv * facing_sign

		CombatEnums.UnitAnimState.HIT:
			var recoil := sin(p * PI)
			body_pos.x = -10.0 * recoil * facing_sign
			body_rot = -0.16 * recoil * facing_sign

		CombatEnums.UnitAnimState.DEFEATED:
			body_pos.y = 14.0
			body_rot = -1.35 * facing_sign

	body_pivot.position = body_pos
	body_pivot.rotation = body_rot
	body_pivot.scale = body_scale
	if weapon_pivot != null and is_instance_valid(weapon_pivot):
		weapon_pivot.position = weap_pos
		weapon_pivot.rotation = weap_rot
