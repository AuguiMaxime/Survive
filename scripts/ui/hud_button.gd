class_name HudButton
extends TouchScreenButton
## Bouton rond tactile (multi-touch) dessiné sans image.

var radius := 60.0
var label_text := ""
var base_color := Color(1, 1, 1, 0.22)


func setup(button_radius: float, text: String, input_action := "") -> void:
	radius = button_radius
	label_text = text
	var circle := CircleShape2D.new()
	circle.radius = radius
	shape = circle
	shape_centered = true
	action = input_action
	visibility_mode = TouchScreenButton.VISIBILITY_ALWAYS
	pressed.connect(queue_redraw)
	released.connect(queue_redraw)


func contains_point(screen_pos: Vector2) -> bool:
	return visible and screen_pos.distance_to(global_position) <= radius


func _draw() -> void:
	var color := base_color
	if is_pressed():
		color = Color(color, color.a + 0.25)
	draw_circle(Vector2.ZERO, radius, color)
	draw_arc(Vector2.ZERO, radius, 0, TAU, 48, Color(1, 1, 1, 0.5), 3.0)
	var font := ThemeDB.fallback_font
	var font_size := int(radius * 0.38)
	draw_string(font, Vector2(-radius, font_size * 0.35), label_text,
		HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, font_size, Color.WHITE)
