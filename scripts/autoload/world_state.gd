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
