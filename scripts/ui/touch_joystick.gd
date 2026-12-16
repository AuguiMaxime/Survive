class_name TouchJoystick
extends Control
## Joystick virtuel flottant : il apparaît là où le pouce gauche se pose.
## Multi-touch : il suit un doigt précis, les autres restent libres
## (bouton d'attaque, taps sur le décor).

const RADIUS := 80.0
const DEADZONE := 0.15

## Direction de -1 à 1 sur chaque axe.
var output := Vector2.ZERO
## Fonction (Vector2) -> bool : vrai si le point est sur un autre élément d'interface.
var blocker: Callable

var _finger := -1
var _base := Vector2.ZERO
var _knob := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _finger == -1 and _in_zone(touch.position):
			_finger = touch.index
			_base = touch.position
			_knob = _base
			output = Vector2.ZERO
			queue_redraw()
		elif not touch.pressed and touch.index == _finger:
			_finger = -1
			output = Vector2.ZERO
			queue_redraw()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index != _finger:
			return
		var offset := (drag.position - _base).limit_length(RADIUS)
		_knob = _base + offset
		var value := offset / RADIUS
		output = value if value.length() > DEADZONE else Vector2.ZERO
		# Un glissé n'est pas un tap sur le décor.
		get_viewport().set_input_as_handled()
		queue_redraw()


func _in_zone(pos: Vector2) -> bool:
	var size := get_viewport_rect().size
	if pos.x > size.x * 0.45 or pos.y < size.y * 0.25:
		return false
	return not (blocker.is_valid() and blocker.call(pos))


func is_active() -> bool:
	return _finger != -1


func _draw() -> void:
	var size := get_viewport_rect().size
	var center := _base if is_active() else Vector2(150, size.y - 150)
	var knob := _knob if is_active() else center
	var alpha := 0.35 if is_active() else 0.15
	draw_circle(center, RADIUS, Color(1, 1, 1, alpha * 0.5))
	draw_arc(center, RADIUS, 0, TAU, 48, Color(1, 1, 1, alpha), 3.0)
	draw_circle(knob, 34.0, Color(1, 1, 1, alpha + 0.15))
