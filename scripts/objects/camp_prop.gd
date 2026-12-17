class_name CampProp
extends StaticBody2D
## Décor des camps de survivants : tente (bloque le passage) ou feu de camp
## (lumière, cuisine, on peut dormir à côté).

var kind := "tent"
var _light: PointLight2D
var _seed := 0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_seed = absi(hash(position))
	if kind == "tent":
		var shape := CollisionPolygon2D.new()
		shape.polygon = Iso.diamond(Vector2.ZERO, 0.8)
		add_child(shape)
	else:
		add_to_group("campfire")
		add_to_group("interactable")
		_light = PointLight2D.new()
		_light.texture = Player.make_light_texture()
		_light.texture_scale = 3.5
		_light.color = Color(1.0, 0.7, 0.4)
		_light.position = Vector2(0, -10)
		add_child(_light)


func display_name() -> String:
	return "Tente" if kind == "tent" else "Feu de camp"


func interact(player: Player) -> void:
	if kind == "fire":
		player.try_sleep()


func _process(_delta: float) -> void:
	if kind == "fire":
		var night := 1.0 - GameTime.daylight()
		_light.energy = (0.5 + 0.6 * night) * (0.9 + 0.1 * sin(Time.get_ticks_msec() * 0.02))
		queue_redraw()


func _draw() -> void:
	if kind == "tent":
		var colors := [Color(0.35, 0.45, 0.3), Color(0.55, 0.45, 0.3), Color(0.3, 0.4, 0.55)]
		var c: Color = colors[_seed % colors.size()]
		CharacterArt.draw_shadow(self, 26.0)
		var top := Vector2(0, -36)
		var left := Vector2(-28, 0)
		var right := Vector2(28, 0)
		var front := Vector2(0, 14)
		var back := Vector2(0, -14)
		draw_colored_polygon(PackedVector2Array([back, left, top]), c.darkened(0.35))
		draw_colored_polygon(PackedVector2Array([left, front, top]), c.darkened(0.1))
		draw_colored_polygon(PackedVector2Array([front, right, top]), c.lightened(0.1))
		draw_colored_polygon(PackedVector2Array([Vector2(-6, 10), Vector2(6, 10), Vector2(0, -12)]), Color(0.1, 0.08, 0.06))
		draw_polyline(PackedVector2Array([left, top, right]), Color(0, 0, 0, 0.4), 1.0)
		draw_line(front, top, Color(0, 0, 0, 0.4), 1.0)
	else:
		for k in 6:
			var a := TAU * k / 6.0
			draw_circle(Vector2(cos(a) * 12.0, sin(a) * 6.0), 4.0, Color(0.45, 0.43, 0.4))
		draw_line(Vector2(-9, -2), Vector2(9, 2), Color(0.35, 0.22, 0.12), 4.0)
		draw_line(Vector2(-9, 2), Vector2(9, -2), Color(0.35, 0.22, 0.12), 4.0)
		var t := Time.get_ticks_msec() * 0.01
		draw_colored_polygon(PackedVector2Array([Vector2(-7, -2), Vector2(7, -2), Vector2(sin(t) * 2.0, -20 - sin(t * 1.7) * 3.0)]), Color(1.0, 0.55, 0.15, 0.9))
		draw_colored_polygon(PackedVector2Array([Vector2(-4, -2), Vector2(4, -2), Vector2(sin(t * 1.3), -12)]), Color(1.0, 0.9, 0.4, 0.95))
