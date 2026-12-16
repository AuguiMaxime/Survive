class_name WallBlock
extends StaticBody2D
## Mur d'une case de large, dessiné comme un bloc isométrique.

const HEIGHT := 44.0
const COLOR := Color(0.55, 0.52, 0.48)


func _ready() -> void:
	add_to_group("walls")
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionPolygon2D.new()
	shape.polygon = Iso.diamond(Vector2.ZERO, 0.95)
	add_child(shape)


func _draw() -> void:
	var hw := Iso.TILE_W * 0.5
	var hh := Iso.TILE_H * 0.5
	var up := Vector2(0, -HEIGHT)
	var left := Vector2(-hw, 0)
	var right := Vector2(hw, 0)
	var bottom := Vector2(0, hh)
	draw_colored_polygon(PackedVector2Array([left, bottom, bottom + up, left + up]), COLOR.darkened(0.25))
	draw_colored_polygon(PackedVector2Array([bottom, right, right + up, bottom + up]), COLOR.darkened(0.4))
	draw_colored_polygon(Iso.diamond(up), COLOR)
