class_name StageData
extends Resource
## Defines a 2D playable battle scenario (Ordered Party & Enemy Deployment — no 3x3 grid).

@export var stage_id: String = ""
@export var stage_name: String = ""
@export_multiline var description: String = ""
@export_multiline var enemy_intel_summary: String = ""
@export var battle_duration: float = 120.0
@export var default_combat_ids: Array[String] = []  ## Ordered Slot 1 -> Slot 4
@export var default_support_ids: Array[String] = [] ## Off-field Support Slots
@export var enemy_unit_ids: Array[String] = []      ## Ordered enemy deployment list
@export var allow_full_roster_in_story: bool = false
