class_name WallBlock
extends StaticBody2D
## Mur d'une case de large, dessiné comme un bloc isométrique.

const HEIGHT := 44.0
const COLOR := Color(0.55, 0.52, 0.48)

## "stone" (campagne) ou "brick" (ville).
var wall_material := "stone"


func _ready() -> void:
	add_to_group("walls")
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionPolygon2D.new()
	shape.polygon = Iso.diamond(Vector2.ZERO, 0.95)
	add_child(shape)


func _draw() -> void:
	Art.draw_block(self, COLOR if wall_material == "stone" else Color(0.6, 0.35, 0.28), 0.95, HEIGHT, wall_material)


