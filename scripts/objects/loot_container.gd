class_name LootContainer
extends StaticBody2D
## Conteneur fouillable (caisse, frigo, épave, cadavre).
## Le contenu est tiré au sort à la première visite puis gardé dans WorldState,
## et il dépend de la qualité de la zone.

const KINDS := {
	"crate": {"name": "Caisse", "size": 8, "color": Color(0.55, 0.40, 0.22), "height": 18.0},
	"fridge": {"name": "Frigo", "size": 8, "color": Color(0.85, 0.87, 0.90), "height": 40.0},
	"car": {"name": "Épave de voiture", "size": 10, "color": Color(0.45, 0.20, 0.18), "height": 22.0},
	"medical": {"name": "Armoire à pharmacie", "size": 8, "color": Color(0.90, 0.92, 0.90), "height": 34.0},
	"locker": {"name": "Casier militaire", "size": 10, "color": Color(0.35, 0.40, 0.25), "height": 40.0},
	"shelf": {"name": "Rayon", "size": 8, "color": Color(0.62, 0.52, 0.40), "height": 24.0},
	"pump": {"name": "Pompe à essence", "size": 4, "color": Color(0.80, 0.18, 0.15), "height": 30.0},
	"hay": {"name": "Botte de foin", "size": 6, "color": Color(0.85, 0.72, 0.35), "height": 16.0},
	"supply": {"name": "Largage de ravitaillement", "size": 12, "color": Color(0.35, 0.42, 0.28), "height": 20.0},
	"corpse": {"name": "Votre cadavre", "size": 24, "color": Color(0.35, 0.12, 0.12), "height": 6.0},
	"bag": {"name": "Butin", "size": 8, "color": Color(0.30, 0.32, 0.22), "height": 8.0},
}
## Conteneurs posés pendant la partie : ils disparaissent une fois vidés.
const LOOSE_KINDS := ["corpse", "bag", "supply"]

var object_id := ""
var kind := "crate"
var quality := 0.0
var inventory: Inventory
## Pour un cadavre ou un butin : objets à y mettre à sa création.
var preset_items: Array = []


func _ready() -> void:
	add_to_group("interactable")
	if kind == "supply":
		add_to_group("supply_drops")
	collision_layer = 1
	collision_mask = 0
	if kind not in LOOSE_KINDS:
		var shape := CollisionPolygon2D.new()
		shape.polygon = Iso.diamond(Vector2.ZERO, 0.6 if kind != "car" else 0.9)
		add_child(shape)

	inventory = WorldState.get_container(object_id)
	if inventory == null:
		inventory = Inventory.new(KINDS[kind]["size"])
		if kind in LOOSE_KINDS:
			for item: Dictionary in preset_items:
				inventory.add_item(item["id"], int(item["count"]), int(item.get("durability", -1)))
		else:
			_roll_loot()
		WorldState.store_container(object_id, inventory)
	if kind in LOOSE_KINDS:
		inventory.changed.connect(_on_loose_changed)
		_on_loose_changed.call_deferred()


func _roll_loot() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(object_id + str(WorldState.world_seed))
	for entry: Dictionary in ItemDB.roll_loot(quality, rng, kind):
		inventory.add_item(entry["id"], entry["count"])
	if kind == "pump":
		inventory.add_item("fuel", 1)  # il reste toujours un fond de cuve


func display_name() -> String:
	return KINDS[kind]["name"]


func interact(player: Player) -> void:
	Events.container_opened.emit(self, player)


## Un cadavre ou un butin vidé disparaît.
func _on_loose_changed() -> void:
	if inventory.is_empty() and not is_queued_for_deletion():
		WorldState.forget_container(object_id)
		queue_free()


func _draw() -> void:
	var info: Dictionary = KINDS[kind]
	var color: Color = info["color"]
	var height: float = info["height"]
	match kind:
		"bag", "corpse":
			CharacterArt.draw_shadow(self, 10.0)
			draw_circle(Vector2(0, -6), 9.0, CharacterArt.OUTLINE)
			draw_circle(Vector2(0, -6), 8.0, color)
			draw_circle(Vector2(-2, -8), 3.0, color.lightened(0.2))
			draw_line(Vector2(-3, -14), Vector2(3, -14), CharacterArt.OUTLINE, 2.0)
		"car":
			CharacterArt.draw_shadow(self, 30.0)
			Art.draw_block(self, color, 0.95, 14.0, "metal", color * 1.6)
			Art.draw_block(self, color.lightened(0.1), 0.55, 26.0, "metal", color * 1.7)
			draw_colored_polygon(PackedVector2Array([Vector2(-14, -22), Vector2(0, -15), Vector2(0, -8), Vector2(-14, -15)]), Color(0.55, 0.7, 0.8, 0.85))
			for w in [Vector2(-22, 2), Vector2(14, 6)]:
				draw_circle(w, 5.0, Color(0.08, 0.08, 0.08))
		"fridge", "medical":
			Art.draw_block(self, color, 0.55, height, "metal", Color(1.6, 1.6, 1.6))
			draw_line(Vector2(5, -height + 8), Vector2(5, -height + 18), Color(0.4, 0.4, 0.45), 2.0)
			if kind == "medical":
				draw_rect(Rect2(-12, -height + 10, 6, 2), Color(0.85, 0.1, 0.1))
				draw_rect(Rect2(-10, -height + 8, 2, 6), Color(0.85, 0.1, 0.1))
		"locker":
			Art.draw_block(self, color, 0.55, height, "metal", Color(1.3, 1.4, 1.1))
		"pump":
			CharacterArt.draw_shadow(self, 12.0)
			Art.draw_block(self, color, 0.4, height, "metal", Color(1.25, 0.95, 0.95))
			draw_rect(Rect2(-6, -height + 6, 10, 7), Color(0.85, 0.9, 0.8))
			draw_line(Vector2(9, -height + 10), Vector2(14, -6), Color(0.1, 0.1, 0.1), 2.0)
		"hay":
			Art.draw_block(self, color, 0.6, height, "wood", Color(1.15, 1.05, 0.7))
			for k in 3:
				draw_line(Vector2(-14 + k * 9, -height + 2), Vector2(-14 + k * 9, -2), color.darkened(0.3), 1.0)
		"supply":
			CharacterArt.draw_shadow(self, 18.0)
			Art.draw_block(self, color, 0.6, height, "metal", Color(1.2, 1.4, 1.1))
			draw_rect(Rect2(-6, -height - 2, 12, 4), Color(0.9, 0.9, 0.85))
			# Parachute affalé à côté.
			draw_circle(Vector2(18, -4), 9.0, Color(0.95, 0.95, 0.9, 0.9))
			draw_circle(Vector2(24, -2), 7.0, Color(0.9, 0.55, 0.2, 0.9))
		"shelf":
			Art.draw_block(self, color, 0.6, height, "wood")
			for k in 6:
				var col: Color = [Color(0.9, 0.3, 0.2), Color(0.3, 0.6, 0.9), Color(0.9, 0.8, 0.3)][k % 3]
				draw_rect(Rect2(-16 + k * 5, -height + 2 + (k % 2) * 3, 4, 5), col)
		_:
			Art.draw_block(self, color, 0.55, height, "wood")
