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
	"corpse": {"name": "Votre cadavre", "size": 24, "color": Color(0.35, 0.12, 0.12), "height": 6.0},
	"bag": {"name": "Butin", "size": 8, "color": Color(0.30, 0.32, 0.22), "height": 8.0},
}
## Conteneurs posés pendant la partie : ils disparaissent une fois vidés.
const LOOSE_KINDS := ["corpse", "bag"]

var object_id := ""
var kind := "crate"
var quality := 0.0
var inventory: Inventory
## Pour un cadavre ou un butin : objets à y mettre à sa création.
var preset_items: Array = []


func _ready() -> void:
	add_to_group("interactable")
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
	var scale := 0.9 if kind == "car" else (0.4 if kind == "bag" else 0.55)
	var hw := Iso.TILE_W * 0.5 * scale
	var hh := Iso.TILE_H * 0.5 * scale
	var up := Vector2(0, -height)
	var left := Vector2(-hw, 0)
	var right := Vector2(hw, 0)
	var bottom := Vector2(0, hh)
	draw_colored_polygon(PackedVector2Array([left, bottom, bottom + up, left + up]), color.darkened(0.25))
	draw_colored_polygon(PackedVector2Array([bottom, right, right + up, bottom + up]), color.darkened(0.4))
	draw_colored_polygon(Iso.diamond(up, scale), color)
