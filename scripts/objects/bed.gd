class_name Bed
extends Node2D
## Lit : dormir pour récupérer de la fatigue, et point de réapparition.
## Pas de collision, pour pouvoir réapparaître dessus sans rester coincé.

var object_id := ""


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("beds")
	WorldState.register_bed(object_id, global_position)


func interact(player: Player) -> void:
	player.try_sleep()


func _draw() -> void:
	var frame := Color(0.45, 0.30, 0.20)
	var sheet := Color(0.70, 0.75, 0.85)
	draw_colored_polygon(Iso.diamond(Vector2(0, -6), 0.8), frame)
	draw_colored_polygon(Iso.diamond(Vector2(0, -10), 0.7), sheet)
	draw_colored_polygon(Iso.diamond(Vector2(-12, -14), 0.25), Color(0.95, 0.95, 0.95))
