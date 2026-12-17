class_name PortraitAvatar
extends Control
## Procedural Stylized Anime-Face Placeholder Portrait (M03 UI Revision).
## Draws a crisp face-focused portrait using each character's Primary & Secondary colors.

var primary_color: Color = Color("#25966B")
var secondary_color: Color = Color("#F0F1ED")
var is_enemy: bool = false

func setup(p_primary: Color, p_secondary: Color, p_is_enemy: bool = false) -> void:
	primary_color = p_primary
	secondary_color = p_secondary
	is_enemy = p_is_enemy
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 8.0 or h < 8.0:
		return

	var cx := w * 0.5
	var s := minf(w, h)

	# Shoulders / outfit bust
	var outfit_col := primary_color if not is_enemy else primary_color.darkened(0.15)
	var shoulder_r := s * 0.36
	var shoulder_center := Vector2(cx, h * 0.96)
	draw_circle(shoulder_center, shoulder_r, outfit_col)

	# Hair back silhouette
	var hair_col := secondary_color if (primary_color == Color("#25966B") and not is_enemy) else primary_color
	var head_center := Vector2(cx, h * 0.48)
	var head_r := s * 0.28
	draw_circle(head_center + Vector2(0.0, -s * 0.03), head_r * 1.16, hair_col)
	draw_rect(Rect2(cx - head_r * 1.12, head_center.y - head_r * 0.1, head_r * 2.24, head_r * 0.95), hair_col)

	# Face skin circle
	var skin_col := Color("#F7E2D4") if not is_enemy else Color("#E8D6CF")
	draw_circle(head_center + Vector2(0.0, s * 0.03), head_r * 0.92, skin_col)

	# Convex top hair crown + side bangs (guaranteed valid triangulation)
	draw_circle(head_center + Vector2(-head_r * 0.55, -head_r * 0.62), head_r * 0.52, hair_col)
	draw_circle(head_center + Vector2(head_r * 0.55, -head_r * 0.62), head_r * 0.52, hair_col)
	var center_bang := PackedVector2Array([
		head_center + Vector2(-head_r * 0.35, -head_r * 0.95),
		head_center + Vector2(head_r * 0.35, -head_r * 0.95),
		head_center + Vector2(0.0, -head_r * 0.18),
	])
	draw_colored_polygon(center_bang, hair_col)

	# Minimalist anime eyes & smile
	var eye_col := Color("#2B2633")
	var eye_y := head_center.y + head_r * 0.08
	var eye_dx := head_r * 0.36
	draw_line(Vector2(cx - eye_dx - 3.5, eye_y), Vector2(cx - eye_dx + 3.5, eye_y), eye_col, 2.2, true)
	draw_line(Vector2(cx + eye_dx - 3.5, eye_y), Vector2(cx + eye_dx + 3.5, eye_y), eye_col, 2.2, true)

	# Gentle mouth
	var mouth_y := head_center.y + head_r * 0.46
	draw_arc(Vector2(cx, mouth_y - 2.0), 4.0, 0.2, PI - 0.2, 8, eye_col, 1.8, true)
