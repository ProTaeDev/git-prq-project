class_name CameraConfig
extends Resource
## Configuration for PRQ Dynamic Battle Camera (Dragon Traveler Oblique Style).
## All values can be tuned live via the Camera Debug Panel without editing source code.

@export_group("Dragon Traveler Oblique Framing")
@export var yaw_deg: float = -34.0        ## Horizontal diagonal angle (30-45 deg; negative puts Player closer on left-foreground)
@export var pitch_deg: float = 38.0       ## Downward angle (35-45 deg)
@export var fov_deg: float = 38.0         ## Perspective FOV (35-45 deg)
@export var manual_distance: float = 28.0 ## Used when Auto Zoom is disabled
@export var formation_distance: float = 36.0 ## Wide framing distance showing both distant 3x3 spawns
@export var target_offset: Vector3 = Vector3(1.2, 0.9, 1.0) ## Safe-area bias away from Bottom-Right Skill Cards

@export_group("Dynamic Tracking & Zoom")
@export var auto_tracking: bool = true
@export var auto_zoom: bool = true
@export var min_zoom: float = 15.0
@export var max_zoom: float = 48.0
@export var tracking_speed: float = 3.2
@export var zoom_speed: float = 2.4
@export var screen_padding: float = 1.28  ## Extra margin so units never clip edge or Battle UI
@export var dead_zone: float = 1.1        ## Meters before camera center updates (hysteresis)
@export var zoom_dead_zone: float = 1.0   ## Meters before zoom target updates (prevents pumping)

@export_group("Camera Bounds")
@export var bounds_x: Vector2 = Vector2(-19.0, 19.0)
@export var bounds_z: Vector2 = Vector2(-7.5, 7.5)

func reset_to_defaults() -> void:
	yaw_deg = -34.0
	pitch_deg = 38.0
	fov_deg = 38.0
	manual_distance = 28.0
	formation_distance = 36.0
	target_offset = Vector3(1.2, 0.9, 1.0)
	auto_tracking = true
	auto_zoom = true
	min_zoom = 15.0
	max_zoom = 48.0
	tracking_speed = 3.2
	zoom_speed = 2.4
	screen_padding = 1.28
	dead_zone = 1.1
	zoom_dead_zone = 1.0
	bounds_x = Vector2(-19.0, 19.0)
	bounds_z = Vector2(-7.5, 7.5)
