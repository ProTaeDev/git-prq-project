class_name BattleTimer
extends RefCounted
## Unified Battle Time controller.
## Ensures Battle Timer, Skill Durations, Status Effects, AI, and Cost Regen stay synchronized.

signal time_updated(remaining: float, duration: float)
signal timer_expired()

var duration: float = 90.0
var remaining: float = 90.0
var elapsed: float = 0.0
var speed_multiplier: float = 1.0
var aiming_scale: float = 1.0
var is_paused: bool = false
var is_running: bool = false

func reset(new_duration: float) -> void:
	duration = maxf(1.0, new_duration)
	remaining = duration
	elapsed = 0.0
	is_paused = false
	is_running = false
	aiming_scale = 1.0
	time_updated.emit(remaining, duration)

func start() -> void:
	is_running = true
	is_paused = false

func stop() -> void:
	is_running = false

func set_paused(paused: bool) -> void:
	is_paused = paused

func set_speed(mult: float) -> void:
	speed_multiplier = clampf(mult, 0.5, 4.0)

func set_aiming_scale(scale: float) -> void:
	aiming_scale = clampf(scale, 0.05, 1.0)

## Computes effective battle delta for this frame and advances countdown.
func step(raw_delta: float) -> float:
	if not is_running or is_paused:
		return 0.0
	var b_delta: float = raw_delta * speed_multiplier * aiming_scale
	elapsed += b_delta
	remaining = maxf(0.0, remaining - b_delta)
	time_updated.emit(remaining, duration)
	if remaining <= 0.0:
		timer_expired.emit()
	return b_delta

func is_expired() -> bool:
	return remaining <= 0.0

func format_mm_ss() -> String:
	var total_sec: int = int(ceilf(remaining))
	var mins: int = total_sec / 60
	var secs: int = total_sec % 60
	return "%02d:%02d" % [mins, secs]
