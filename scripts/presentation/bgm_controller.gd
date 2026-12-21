class_name BGMController
extends Node
## Lightweight Event-Driven Audio Controller for PRQ 2D Combat:
## - Battle RUNNING  -> assets/audio/bgm/ready_set_quest.ogg (looping)
## - Battle VICTORY  -> assets/audio/bgm/quest_complete.ogg (looping)
## - EX Skill Voice  -> plays caster's UnitData.ex_voice_path ONCE per EX cast
##                      (fires on Cut-in start when EX Scene is ON, or on Cast start when EX Scene is OFF).

const BATTLE_BGM_PATH := "res://assets/audio/bgm/ready_set_quest.ogg"
const VICTORY_BGM_PATH := "res://assets/audio/bgm/quest_complete.ogg"

var _player: AudioStreamPlayer
var _voice_player: AudioStreamPlayer
var _battle_stream: AudioStream
var _victory_stream: AudioStream
var _voice_cache: Dictionary = {} # path -> AudioStream
var _scene_voice_played: Dictionary = {} # caster instance_id -> true
var _current_track: String = ""
var _last_voice_path: String = ""

func setup() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "BGMPlayer"
	_player.volume_db = -8.0
	add_child(_player)

	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "EXVoicePlayer"
	_voice_player.volume_db = 2.0
	add_child(_voice_player)

	if ResourceLoader.exists(BATTLE_BGM_PATH):
		_battle_stream = ResourceLoader.load(BATTLE_BGM_PATH) as AudioStream
		if _battle_stream is AudioStreamOggVorbis:
			(_battle_stream as AudioStreamOggVorbis).loop = true
	if ResourceLoader.exists(VICTORY_BGM_PATH):
		_victory_stream = ResourceLoader.load(VICTORY_BGM_PATH) as AudioStream
		if _victory_stream is AudioStreamOggVorbis:
			(_victory_stream as AudioStreamOggVorbis).loop = true

	if not CombatEvents.battle_started.is_connected(_on_battle_started):
		CombatEvents.battle_started.connect(_on_battle_started)
	if not CombatEvents.battle_ended.is_connected(_on_battle_ended):
		CombatEvents.battle_ended.connect(_on_battle_ended)
	if not CombatEvents.battle_state_changed.is_connected(_on_battle_state_changed):
		CombatEvents.battle_state_changed.connect(_on_battle_state_changed)
	if not CombatEvents.skill_scene_started.is_connected(_on_skill_scene_started):
		CombatEvents.skill_scene_started.connect(_on_skill_scene_started)
	if not CombatEvents.skill_cast_started.is_connected(_on_skill_cast_started):
		CombatEvents.skill_cast_started.connect(_on_skill_cast_started)

func play_battle_bgm() -> void:
	if _battle_stream == null or _player == null:
		return
	_player.volume_db = -8.0
	if _current_track == "battle" and _player.playing:
		return
	_current_track = "battle"
	_player.stream = _battle_stream
	_player.play()

func play_victory_bgm() -> void:
	if _victory_stream == null or _player == null:
		return
	_player.volume_db = -7.0
	_current_track = "victory"
	_player.stream = _victory_stream
	_player.play()

func stop_bgm() -> void:
	_current_track = ""
	_scene_voice_played.clear()
	if _player != null and _player.playing:
		_player.stop()
	if _voice_player != null and _voice_player.playing:
		_voice_player.stop()

func play_ex_voice(caster: Node) -> bool:
	if _voice_player == null or caster == null or not is_instance_valid(caster):
		return false
	var udata: UnitData = caster.unit_data if ("unit_data" in caster) else null
	if udata == null or udata.ex_voice_path.is_empty():
		return false
	var path: String = udata.ex_voice_path
	var stream: AudioStream = _voice_cache.get(path, null)
	if stream == null and ResourceLoader.exists(path):
		stream = ResourceLoader.load(path) as AudioStream
		if stream != null:
			_voice_cache[path] = stream
	if stream == null:
		return false
	_last_voice_path = path
	_voice_player.stream = stream
	_voice_player.play()
	return true

func get_current_track() -> String:
	return _current_track

func get_last_voice_path() -> String:
	return _last_voice_path

## Jumps the currently playing BGM track to N seconds before its end (for testing loop transitions).
func seek_near_end(seconds_before_end: float = 5.0) -> float:
	if _player == null or _player.stream == null:
		return -1.0
	var length: float = _player.stream.get_length()
	if length <= 0.1:
		return -1.0
	var target_pos: float = maxf(0.0, length - seconds_before_end)
	if not _player.playing:
		_player.play(target_pos)
	else:
		_player.seek(target_pos)
	return target_pos

func _on_battle_started(_stage: StageData) -> void:
	_scene_voice_played.clear()
	play_battle_bgm()

func _on_battle_ended(victory: bool, _reason: String) -> void:
	if victory:
		play_victory_bgm()
	else:
		stop_bgm()

func _on_battle_state_changed(new_state: CombatEnums.BattleState) -> void:
	match new_state:
		CombatEnums.BattleState.PRE_BATTLE:
			stop_bgm()
		CombatEnums.BattleState.PAUSED:
			pass # Keep BGM playing at normal volume while paused
		CombatEnums.BattleState.RUNNING:
			if _current_track != "battle":
				play_battle_bgm()

func _on_skill_scene_started(caster: Node, _skill: SkillData, _duration: float) -> void:
	if caster == null or not is_instance_valid(caster):
		return
	if play_ex_voice(caster):
		_scene_voice_played[caster.get_instance_id()] = true

func _on_skill_cast_started(caster: Node, _skill: SkillData, _prep_time: float) -> void:
	if caster == null or not is_instance_valid(caster):
		return
	var cid: int = caster.get_instance_id()
	if _scene_voice_played.has(cid):
		_scene_voice_played.erase(cid)
		return
	play_ex_voice(caster)
