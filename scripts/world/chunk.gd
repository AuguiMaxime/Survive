class_name Chunk
extends Node2D
## Un morceau de carte de 16x16 cases : son sol et ses objets.
## Les objets retirés (arbres coupés...) sont filtrés via WorldState.

var coord: Vector2i
var ground: PackedByteArray
var blocked: Dictionary
var quality := 0.0
var is_town := false


func build(data: Dictionary) -> void:
	y_sort_enabled = true
	coord = data["coord"]
	ground = data["ground"]
	blocked = data["blocked"]
	quality = data["quality"]
	is_town = data.get("town", false)

	var ground_node := ChunkGround.new()
	ground_node.setup(coord, ground)
	add_child(ground_node)

	for o: Dictionary in data["objects"]:
		if WorldState.is_removed(o["id"]):
			continue
		var node := _make_object(o)
		if node != null:
			node.position = Iso.tile_center(o["tile"])
			add_child(node)

	for entry: Dictionary in WorldState.structures_in_chunk(coord):
		add_structure_node(entry)


func add_structure_node(entry: Dictionary) -> Structure:
	var node := Structure.new()
	node.setup(entry)
	add_child(node)
	return node


func _make_object(o: Dictionary) -> Node2D:
	match o["type"]:
		"wall":
			var wall := WallBlock.new()
			wall.wall_material = "brick" if is_town else "stone"
			return wall
		"tree":
			var tree := TreeObject.new()
			tree.object_id = o["id"]
			return tree
		"bed":
			var bed := Bed.new()
			bed.object_id = o["id"]
			return bed
		"vehicle":
			# Les véhicules bougent : ils vivent hors des chunks (WorldState.vehicles).
			WorldState.ensure_vehicle(o["id"], o.get("model", "car"), Iso.tile_center(o["tile"]))
			return null
		"crate", "fridge", "car", "medical", "locker", "shelf", "pump", "hay":
			var box := LootContainer.new()
			box.object_id = o["id"]
			box.kind = o["type"]
			box.quality = quality
			return box
	return null


func get_ground(t: Vector2i) -> int:
	var local := t - coord * Iso.CHUNK_SIZE
	return ground[local.y * Iso.CHUNK_SIZE + local.x]


func is_passable_tile(t: Vector2i) -> bool:
	if blocked.has(t) and not WorldState.is_removed(blocked[t]):
		return false
	var entry := WorldState.structure_at(t)
	return entry.is_empty() or not Structure.entry_blocks(entry)


func is_walkable_tile(t: Vector2i) -> bool:
	if blocked.has(t) and not WorldState.is_removed(blocked[t]):
		return false
	return WorldState.structure_at(t).is_empty()
