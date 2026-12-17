class_name StageData
extends Resource
## Defines a playable battle test scenario (Stage 01 - Stage 05, etc.).

@export var stage_id: String = ""
@export var stage_name: String = ""
@export_multiline var description: String = ""
@export_multiline var enemy_intel_summary: String = "" ## Shown in Story Mode when Enemy Formation is hidden
@export var battle_duration: float = 120.0
@export var default_player_ids: Array[String] = [] ## Suggested / Story initial party IDs
@export var default_player_slots: Dictionary = {} ## unit_id -> Vector2i(col, row) where col: 0=Back,1=Mid,2=Front; row: 0..2
## Array of Dictionaries: { "unit_id": String, "slot": Vector2i(col, row) }
## For enemy formation: col 0 = Front (closest to player), col 1 = Mid, col 2 = Back; row 0..2
@export var enemy_placements: Array[Dictionary] = []
@export var allow_full_roster_in_story: bool = false
