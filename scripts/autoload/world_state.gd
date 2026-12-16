extends Node
## État persistant du monde : ce qui a changé par rapport à la génération.
## Les chunks se régénèrent à l'identique depuis la graine, puis on applique
## ces différences. C'est la base des futures sauvegardes et du multijoueur
## (l'hôte n'aura qu'à synchroniser ces données).

var world_seed := 1337
## id d'objet -> true (arbres coupés, objets détruits...)
var removed_objects := {}
## id de conteneur -> Inventory (gardé même quand le chunk est déchargé)
var containers := {}
## id de lit -> position monde (points de réapparition)
var beds := {}
## id de cadavre -> position monde (les cadavres ne sont pas dans les chunks)
var corpses := {}


## Nouveau monde vide. Graine négative = graine aléatoire.
func reset(seed_value: int = -1) -> void:
	world_seed = seed_value if seed_value >= 0 else randi() % 1000000
	removed_objects.clear()
	containers.clear()
	beds.clear()
	corpses.clear()


func to_data() -> Dictionary:
	var container_data := {}
	for id: String in containers:
		container_data[id] = (containers[id] as Inventory).to_data()
	var bed_data := {}
	for id: String in beds:
		bed_data[id] = _vec_to_data(beds[id])
	var corpse_data := {}
	for id: String in corpses:
		corpse_data[id] = _vec_to_data(corpses[id])
	return {
		"seed": world_seed,
		"removed": removed_objects.keys(),
		"containers": container_data,
		"beds": bed_data,
		"corpses": corpse_data,
	}


func from_data(data: Dictionary) -> void:
	reset(int(data.get("seed", 1337)))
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
	var corpse_data: Dictionary = data.get("corpses", {})
	for id: String in corpse_data:
		corpses[id] = data_to_vec(corpse_data[id])


func _vec_to_data(v: Vector2) -> Array:
	return [v.x, v.y]


static func data_to_vec(value: Variant) -> Vector2:
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO


func is_removed(id: String) -> bool:
	return removed_objects.has(id)


func mark_removed(id: String) -> void:
	removed_objects[id] = true


func get_container(id: String) -> Inventory:
	return containers.get(id)


func store_container(id: String, inventory: Inventory) -> void:
	containers[id] = inventory


func forget_container(id: String) -> void:
	containers.erase(id)


func register_bed(id: String, pos: Vector2) -> void:
	beds[id] = pos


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
