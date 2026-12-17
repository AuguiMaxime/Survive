extends Node
## État persistant du monde : ce qui a changé par rapport à la génération.
## Les chunks se régénèrent à l'identique depuis la graine, puis on applique
## ces différences. C'est la base des sauvegardes et du futur multijoueur
## (l'hôte n'aura qu'à synchroniser ces données).

## Le terrain a changé (arbre coupé, construction posée ou détruite).
signal changed
## Détail des changements, pour le coop (Net les envoie aux autres joueurs).
signal object_removed(id: String)
signal structure_added(entry: Dictionary)
signal structure_removed(id: String, tile: Vector2i)
signal container_stored(id: String, inventory: Inventory)
signal vehicle_added(id: String)

var world_seed := 1337
## id d'objet -> true (arbres coupés, objets détruits...)
var removed_objects := {}
## id de conteneur -> Inventory (gardé même quand le chunk est déchargé)
var containers := {}
## id de lit -> position monde (points de réapparition)
var beds := {}
## Conteneurs posés hors génération (cadavre du joueur, butin de zombie) :
## id -> {"kind": String, "pos": Vector2}
var loose_containers := {}
## Constructions du joueur, rangées par chunk pour ne charger que les proches :
## clé de chunk "x,y" -> {id -> {"type", "tile": Vector2i, "hp", "data": {}}}
var structures := {}
## Véhicules (ils se déplacent, donc hors des chunks) :
## id -> {"model": String, "pos": Vector2, "fuel": float}
var vehicles := {}

var _next_id := 0


## Nouveau monde vide. Graine négative = graine aléatoire.
func reset(seed_value: int = -1) -> void:
	world_seed = seed_value if seed_value >= 0 else randi() % 1000000
	removed_objects.clear()
	containers.clear()
	beds.clear()
	loose_containers.clear()
	structures.clear()
	vehicles.clear()
	_next_id = 0


func new_id(prefix: String) -> String:
	_next_id += 1
	# L'id du joueur évite les doublons entre machines en coop.
	return "%s_%d_%d_%d" % [prefix, Net.my_id(), int(Time.get_unix_time_from_system()), _next_id]


func is_removed(id: String) -> bool:
	return removed_objects.has(id)


func mark_removed(id: String) -> void:
	if removed_objects.has(id):
		return
	removed_objects[id] = true
	changed.emit()
	object_removed.emit(id)


func get_container(id: String) -> Inventory:
	return containers.get(id)


func store_container(id: String, inventory: Inventory) -> void:
	containers[id] = inventory
	container_stored.emit(id, inventory)


func forget_container(id: String) -> void:
	containers.erase(id)
	loose_containers.erase(id)


func register_bed(id: String, pos: Vector2) -> void:
	beds[id] = pos


func unregister_bed(id: String) -> void:
	beds.erase(id)


## Position du lit le plus proche, ou null s'il n'y en a aucun.
func nearest_bed(from: Vector2) -> Variant:
	var best: Variant = null
	var best_dist := INF
	for pos: Vector2 in beds.values():
		var d := from.distance_squared_to(pos)
		if d < best_dist:
			best_dist = d
			best = pos
	return best


# --- Véhicules -------------------------------------------------------------------

## Un véhicule généré avec la carte est enregistré à sa première apparition,
## avec un fond d'essence ; ensuite c'est sa position sauvegardée qui compte.
func ensure_vehicle(id: String, model: String, pos: Vector2) -> void:
	if vehicles.has(id):
		return
	var fuel := float(absi(hash(id + str(world_seed))) % 30 + 10)
	vehicles[id] = {"model": model, "pos": pos, "fuel": fuel}
	vehicle_added.emit(id)


# --- Constructions -------------------------------------------------------------

static func chunk_key(chunk: Vector2i) -> String:
	return "%d,%d" % [chunk.x, chunk.y]


func add_structure(type: String, tile: Vector2i, hp: float) -> Dictionary:
	return insert_structure(new_id("s"), type, tile, hp, {})


func insert_structure(id: String, type: String, tile: Vector2i, hp: float, data: Dictionary) -> Dictionary:
	var key := chunk_key(Iso.tile_to_chunk(tile))
	if not structures.has(key):
		structures[key] = {}
	var entry := {"id": id, "type": type, "tile": tile, "hp": hp, "data": data}
	structures[key][id] = entry
	changed.emit()
	structure_added.emit(entry)
	return entry


func remove_structure(id: String, tile: Vector2i) -> void:
	var key := chunk_key(Iso.tile_to_chunk(tile))
	if structures.has(key):
		structures[key].erase(id)
		if structures[key].is_empty():
			structures.erase(key)
	beds.erase(id)
	changed.emit()
	structure_removed.emit(id, tile)


func structures_in_chunk(chunk: Vector2i) -> Array:
	return structures.get(chunk_key(chunk), {}).values()


func structure_at(tile: Vector2i) -> Dictionary:
	for entry: Dictionary in structures_in_chunk(Iso.tile_to_chunk(tile)):
		if entry["tile"] == tile:
			return entry
	return {}


# --- Sauvegarde ----------------------------------------------------------------

func to_data() -> Dictionary:
	var container_data := {}
	for id: String in containers:
		container_data[id] = (containers[id] as Inventory).to_data()
	var bed_data := {}
	for id: String in beds:
		bed_data[id] = _vec_to_data(beds[id])
	var loose_data := {}
	for id: String in loose_containers:
		var entry: Dictionary = loose_containers[id]
		loose_data[id] = {"kind": entry["kind"], "pos": _vec_to_data(entry["pos"])}
	var vehicle_data := {}
	for id: String in vehicles:
		var v: Dictionary = vehicles[id]
		vehicle_data[id] = {"model": v["model"], "pos": _vec_to_data(v["pos"]), "fuel": v["fuel"]}
	var structure_data: Array = []
	for key: String in structures:
		for entry: Dictionary in structures[key].values():
			var tile: Vector2i = entry["tile"]
			structure_data.append({
				"id": entry["id"], "type": entry["type"], "tile": [tile.x, tile.y],
				"hp": entry["hp"], "data": entry["data"],
			})
	return {
		"seed": world_seed,
		"next_id": _next_id,
		"removed": removed_objects.keys(),
		"containers": container_data,
		"beds": bed_data,
		"loose_containers": loose_data,
		"structures": structure_data,
		"vehicles": vehicle_data,
	}


func from_data(data: Dictionary) -> void:
	reset(int(data.get("seed", 1337)))
	_next_id = int(data.get("next_id", 0))
	for id: Variant in data.get("removed", []):
		removed_objects[str(id)] = true
	var container_data: Dictionary = data.get("containers", {})
	for id: String in container_data:
		var slots: Array = container_data[id]
		var inv := Inventory.new(slots.size())
		inv.from_data(slots)
		containers[id] = inv
	var bed_data: Dictionary = data.get("beds", {})
	for id: String in bed_data:
		beds[id] = data_to_vec(bed_data[id])
	# Version 1 : seuls les cadavres existaient.
	var old_corpses: Dictionary = data.get("corpses", {})
	for id: String in old_corpses:
		loose_containers[id] = {"kind": "corpse", "pos": data_to_vec(old_corpses[id])}
	var loose_data: Dictionary = data.get("loose_containers", {})
	for id: String in loose_data:
		var entry: Dictionary = loose_data[id]
		loose_containers[id] = {"kind": str(entry.get("kind", "corpse")), "pos": data_to_vec(entry.get("pos"))}
	var vehicle_data: Dictionary = data.get("vehicles", {})
	for id: String in vehicle_data:
		var v: Dictionary = vehicle_data[id]
		vehicles[id] = {"model": str(v.get("model", "car")), "pos": data_to_vec(v.get("pos")), "fuel": float(v.get("fuel", 0.0))}
	for entry: Dictionary in data.get("structures", []):
		var t: Array = entry.get("tile", [0, 0])
		var tile := Vector2i(int(t[0]), int(t[1]))
		var key := chunk_key(Iso.tile_to_chunk(tile))
		if not structures.has(key):
			structures[key] = {}
		structures[key][str(entry["id"])] = {
			"id": str(entry["id"]), "type": str(entry["type"]), "tile": tile,
			"hp": float(entry.get("hp", 1.0)), "data": entry.get("data", {}),
		}


func _vec_to_data(v: Vector2) -> Array:
	return [v.x, v.y]


static func data_to_vec(value: Variant) -> Vector2:
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO
