class_name WeatherOverlay
extends CanvasLayer
## Effets visuels de la météo, par-dessus le monde et sous l'interface :
## gouttes de pluie, voile de brouillard, éclairs d'orage.

const DROPS := 160

var _drops: Array = []
var _canvas: Control
var _fog: ColorRect
var _flash: ColorRect
var _flash_timer := 0.0


func _ready() -> void:
	layer = 5
	_fog = ColorRect.new()
	_fog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog.color = Color(0.78, 0.80, 0.82, 0.0)
	add_child(_fog)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_rain)
	add_child(_canvas)
	var vignette := TextureRect.new()
	vignette.texture = Art.vignette
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	add_child(_flash)
	for i in DROPS:
		_drops.append(Vector3(randf(), randf(), randf_range(0.6, 1.0)))


func _process(delta: float) -> void:
	var size := _canvas.get_viewport_rect().size
	var fog_alpha := 0.0
	if Weather.state == "fog":
		fog_alpha = 0.45
	elif Weather.state == "storm":
		fog_alpha = 0.12
	elif Weather.state == "rain":
		fog_alpha = 0.06
	_fog.color.a = fog_alpha * Weather.strength
	if Weather.is_raining():
		var speed := 1.6 if Weather.state == "storm" else 1.1
		for i in _drops.size():
			var d: Vector3 = _drops[i]
			d.y += delta * speed * d.z
			d.x -= delta * 0.15 * speed
			if d.y > 1.0:
				d = Vector3(randf() * 1.2, 0.0, d.z)
			_drops[i] = d
	_canvas.queue_redraw()
	# Éclairs
	_flash.color.a = maxf(0.0, _flash.color.a - delta * 2.5)
	if Weather.state == "storm":
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_flash_timer = randf_range(6.0, 16.0)
			_flash.color.a = 0.55
			Sfx.play("thunder")
	if size == Vector2.ZERO:
		return


func _draw_rain() -> void:
	if not Weather.is_raining():
		return
	var size := _canvas.get_viewport_rect().size
	var alpha := 0.35 * Weather.strength
	var length := 22.0 if Weather.state == "storm" else 16.0
	for d: Vector3 in _drops:
		var p := Vector2(d.x * size.x, d.y * size.y)
		_canvas.draw_line(p, p + Vector2(-4, length) * d.z, Color(0.75, 0.82, 1.0, alpha), 1.5)
