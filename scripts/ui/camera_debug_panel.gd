class_name CameraDebugPanel
extends PanelContainer
## Real-time Designer Debug Panel for tuning Dynamic Dragon Traveler Battle Camera
## without editing source code.

var battlefield: Battlefield3D
var camera_config: CameraConfig

var _sliders: Dictionary = {} # key -> { "slider": HSlider, "value_lbl": Label }
var _auto_track_toggle: CheckButton
var _auto_zoom_toggle: CheckButton
var _live_dist_label: Label
var _updating_ui: bool = false

func setup(p_battlefield: Battlefield3D) -> void:
	battlefield = p_battlefield
	camera_config = battlefield.camera_config
	_build_ui()
	sync_from_config()
	visible = false

func toggle_panel() -> void:
	visible = not visible
	if visible:
		sync_from_config()

func _process(_delta: float) -> void:
	if visible and _live_dist_label != null and battlefield != null:
		_live_dist_label.text = "Live Distance: %.1f m" % battlefield.get_current_distance()

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -320
	offset_right = -14
	offset_top = 62
	offset_bottom = 590
	mouse_filter = Control.MOUSE_FILTER_STOP

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.09, 0.16, 0.93)
	style.set_border_width_all(1)
	style.border_color = Color("#7953B5")
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 6)
	add_child(outer_vbox)

	# Header
	var hdr := HBoxContainer.new()
	outer_vbox.add_child(hdr)

	var title := Label.new()
	title.text = "CAMERA DEBUG (DT Dynamic)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color("#F8F8F5"))
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.custom_minimum_size = Vector2(26, 24)
	close_btn.pressed.connect(func(): visible = false)
	hdr.add_child(close_btn)

	_live_dist_label = Label.new()
	_live_dist_label.text = "Live Distance: 16.5 m"
	_live_dist_label.add_theme_font_size_override("font_size", 11)
	_live_dist_label.add_theme_color_override("font_color", Color("#79BCE0"))
	outer_vbox.add_child(_live_dist_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)

	# Toggles
	var tog_row := HBoxContainer.new()
	tog_row.add_theme_constant_override("separation", 8)
	list.add_child(tog_row)

	_auto_track_toggle = CheckButton.new()
	_auto_track_toggle.text = "Auto Track"
	_auto_track_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auto_track_toggle.toggled.connect(func(v: bool):
		if not _updating_ui:
			camera_config.auto_tracking = v
	)
	tog_row.add_child(_auto_track_toggle)

	_auto_zoom_toggle = CheckButton.new()
	_auto_zoom_toggle.text = "Auto Zoom"
	_auto_zoom_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auto_zoom_toggle.toggled.connect(func(v: bool):
		if not _updating_ui:
			camera_config.auto_zoom = v
	)
	tog_row.add_child(_auto_zoom_toggle)

	# Sliders
	_add_slider(list, "yaw", "Camera Yaw (deg)", -60.0, 60.0, 1.0, func(v: float): camera_config.yaw_deg = v)
	_add_slider(list, "pitch", "Camera Pitch (deg)", 15.0, 75.0, 1.0, func(v: float): camera_config.pitch_deg = v)
	_add_slider(list, "distance", "Camera Distance (Manual)", 8.0, 56.0, 0.5, func(v: float): camera_config.manual_distance = v)
	_add_slider(list, "fov", "Camera FOV (deg)", 22.0, 65.0, 1.0, func(v: float): camera_config.fov_deg = v)
	_add_slider(list, "min_zoom", "Minimum Zoom", 8.0, 30.0, 0.5, func(v: float):
		camera_config.min_zoom = minf(v, camera_config.max_zoom - 0.5)
	)
	_add_slider(list, "max_zoom", "Maximum Zoom", 20.0, 62.0, 0.5, func(v: float):
		camera_config.max_zoom = maxf(v, camera_config.min_zoom + 0.5)
	)
	_add_slider(list, "track_speed", "Tracking Speed", 0.5, 10.0, 0.2, func(v: float): camera_config.tracking_speed = v)
	_add_slider(list, "zoom_speed", "Zoom Speed", 0.5, 10.0, 0.2, func(v: float): camera_config.zoom_speed = v)
	_add_slider(list, "padding", "Screen Padding", 1.0, 2.0, 0.04, func(v: float): camera_config.screen_padding = v)
	_add_slider(list, "dead_zone", "Dead Zone (m)", 0.0, 3.0, 0.1, func(v: float): camera_config.dead_zone = v)
	_add_slider(list, "off_x", "Target Offset X", -4.0, 4.0, 0.1, func(v: float): camera_config.target_offset.x = v)
	_add_slider(list, "off_y", "Target Offset Y", -1.0, 3.0, 0.1, func(v: float): camera_config.target_offset.y = v)
	_add_slider(list, "off_z", "Target Offset Z", -4.0, 4.0, 0.1, func(v: float): camera_config.target_offset.z = v)

	# Reset Camera button
	var reset_btn := Button.new()
	reset_btn.text = "Reset Camera Defaults"
	reset_btn.custom_minimum_size = Vector2(0, 32)
	var rst := StyleBoxFlat.new()
	rst.bg_color = Color("#7953B5")
	rst.set_corner_radius_all(6)
	reset_btn.add_theme_stylebox_override("normal", rst)
	reset_btn.pressed.connect(func():
		battlefield.reset_camera_to_defaults()
		sync_from_config()
	)
	outer_vbox.add_child(reset_btn)

func _add_slider(parent: VBoxContainer, key: String, label_text: String, min_v: float, max_v: float, step_v: float, setter: Callable) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	parent.add_child(row)

	var top := HBoxContainer.new()
	row.add_child(top)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color("#D8D4E6"))
	top.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.text = "0.0"
	val_lbl.add_theme_font_size_override("font_size", 11)
	val_lbl.add_theme_color_override("font_color", Color("#F8F8F5"))
	top.add_child(val_lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(v: float):
		val_lbl.text = "%.2f" % v
		if not _updating_ui:
			setter.call(v)
	)
	row.add_child(slider)
	_sliders[key] = { "slider": slider, "value_lbl": val_lbl }

func sync_from_config() -> void:
	if camera_config == null:
		return
	_updating_ui = true
	_auto_track_toggle.button_pressed = camera_config.auto_tracking
	_auto_zoom_toggle.button_pressed = camera_config.auto_zoom
	_set_slider("yaw", camera_config.yaw_deg)
	_set_slider("pitch", camera_config.pitch_deg)
	_set_slider("distance", camera_config.manual_distance)
	_set_slider("fov", camera_config.fov_deg)
	_set_slider("min_zoom", camera_config.min_zoom)
	_set_slider("max_zoom", camera_config.max_zoom)
	_set_slider("track_speed", camera_config.tracking_speed)
	_set_slider("zoom_speed", camera_config.zoom_speed)
	_set_slider("padding", camera_config.screen_padding)
	_set_slider("dead_zone", camera_config.dead_zone)
	_set_slider("off_x", camera_config.target_offset.x)
	_set_slider("off_y", camera_config.target_offset.y)
	_set_slider("off_z", camera_config.target_offset.z)
	_updating_ui = false

func _set_slider(key: String, value: float) -> void:
	if not _sliders.has(key):
		return
	var entry: Dictionary = _sliders[key]
	var s: HSlider = entry["slider"]
	var l: Label = entry["value_lbl"]
	s.value = value
	l.text = "%.2f" % value
