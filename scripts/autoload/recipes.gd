extends Node
## Plans de fabrication et de construction (arbre de déblocage façon ARK).
## Chaque plan demande un niveau minimum et coûte des points de déblocage
## (1 point gagné par niveau). Les plans à 0 point sont connus d'office.
##
## kind "item" : fabriqué dans le sac. kind "structure" : posé dans le monde.
## station "workbench" : il faut être à côté d'un établi.

const WORKBENCH_RANGE := 160.0
## Comme dans Palworld : à cette distance d'un coffre, son contenu compte
## pour fabriquer et construire, sans le porter sur soi.
const BASE_RANGE := 700.0

const RECIPES := {
	# --- Objets ---
	"spear": {
		"name": "Lance", "kind": "item", "result": "spear", "count": 1,
		"cost": {"wood": 4}, "level": 1, "points": 0,
		"desc": "Arme de mêlée à longue portée.",
	},
	"bandage": {
		"name": "Bandage", "kind": "item", "result": "bandage", "count": 1,
		"cost": {"cloth": 2}, "level": 1, "points": 0,
		"desc": "Soigne 25 points de santé.",
	},
	"cooked_meat": {
		"name": "Viande grillée", "kind": "item", "result": "cooked_meat", "count": 1,
		"cost": {"raw_meat": 1}, "level": 1, "points": 0, "station": "campfire",
		"desc": "Cuire la viande au feu de camp : nourrit bien, sans risque.",
	},
	"axe": {
		"name": "Hache", "kind": "item", "result": "axe", "count": 1,
		"cost": {"wood": 3, "scrap": 3}, "level": 2, "points": 1, "station": "workbench",
		"desc": "Bonne arme, et 2 bois par coup sur un arbre.",
	},
	"ammo_9mm": {
		"name": "Balles 9mm x10", "kind": "item", "result": "ammo_9mm", "count": 10,
		"cost": {"scrap": 4}, "level": 4, "points": 1, "station": "workbench",
		"desc": "Munitions de pistolet et de tourelle.",
	},
	"shells": {
		"name": "Cartouches x5", "kind": "item", "result": "shells", "count": 5,
		"cost": {"scrap": 4, "cloth": 1}, "level": 6, "points": 1, "station": "workbench",
		"desc": "Munitions de fusil à pompe.",
	},
	# --- Constructions ---
	"campfire": {
		"name": "Feu de camp", "kind": "structure", "result": "campfire",
		"cost": {"wood": 5}, "level": 1, "points": 0,
		"desc": "Éclaire la nuit. On récupère de l'énergie en se reposant à côté.",
	},
	"chest": {
		"name": "Coffre", "kind": "structure", "result": "chest",
		"cost": {"wood": 6}, "level": 1, "points": 0,
		"desc": "Stockage de 20 cases. Son contenu sert au craft dans toute la base.",
	},
	"rain_collector": {
		"name": "Récupérateur d'eau", "kind": "structure", "result": "rain_collector",
		"cost": {"wood": 4, "cloth": 2}, "level": 2, "points": 0,
		"desc": "Se remplit quand il pleut (1 eau par heure de pluie, 5 max).",
	},
	"wood_wall": {
		"name": "Mur en bois", "kind": "structure", "result": "wood_wall",
		"cost": {"wood": 4}, "level": 1, "points": 0,
		"desc": "Bloque les zombies (ils finissent par le casser).",
	},
	"workbench": {
		"name": "Établi", "kind": "structure", "result": "workbench",
		"cost": {"wood": 10, "scrap": 2}, "level": 2, "points": 1,
		"desc": "Débloque la fabrication avancée à proximité.",
	},
	"wood_door": {
		"name": "Porte en bois", "kind": "structure", "result": "wood_door",
		"cost": {"wood": 6}, "level": 2, "points": 1,
		"desc": "Touchez-la pour l'ouvrir ou la fermer.",
	},
	"barricade": {
		"name": "Barricade à pointes", "kind": "structure", "result": "barricade",
		"cost": {"wood": 4, "scrap": 2}, "level": 3, "points": 1,
		"desc": "Bloque et blesse les zombies qui l'attaquent.",
	},
	"bed": {
		"name": "Lit", "kind": "structure", "result": "bed",
		"cost": {"wood": 8, "cloth": 4}, "level": 3, "points": 1,
		"desc": "Dormir, et réapparaître ici après la mort.",
	},
	"metal_wall": {
		"name": "Mur renforcé", "kind": "structure", "result": "metal_wall",
		"cost": {"wood": 2, "scrap": 6}, "level": 5, "points": 1, "station": "workbench",
		"desc": "Trois fois plus solide que le bois.",
	},
	"turret": {
		"name": "Tourelle", "kind": "structure", "result": "turret",
		"cost": {"scrap": 15, "wood": 4}, "level": 6, "points": 2, "station": "workbench",
		"desc": "Tire seule sur les zombies. Touchez-la pour la charger en balles 9mm.",
	},
}


func get_recipe(id: String) -> Dictionary:
	return RECIPES.get(id, {})


## Ordre d'affichage : par niveau requis puis par nom.
func sorted_ids(kind: String) -> Array:
	var ids: Array = []
	for id: String in RECIPES:
		if RECIPES[id]["kind"] == kind:
			ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var la: int = RECIPES[a]["level"]
		var lb: int = RECIPES[b]["level"]
		return la < lb if la != lb else a < b)
	return ids


## Le sac du joueur puis les coffres de la base (à portée).
func base_inventories(player: Player) -> Array:
	var result: Array = [player.inventory]
	for chest: Node2D in player.get_tree().get_nodes_in_group("chests"):
		if chest.global_position.distance_to(player.global_position) <= BASE_RANGE:
			result.append(chest.get("inventory"))
	return result


func available(player: Player, item: String) -> int:
	var total := 0
	for inv: Inventory in base_inventories(player):
		total += inv.count_of(item)
	return total


func has_resources(player: Player, id: String) -> bool:
	var cost: Dictionary = get_recipe(id).get("cost", {})
	for item: String in cost:
		if available(player, item) < int(cost[item]):
			return false
	return true


func near_station(player: Node2D, id: String) -> bool:
	var station: String = get_recipe(id).get("station", "")
	if station == "":
		return true
	for node: Node2D in player.get_tree().get_nodes_in_group(station):
		if node.global_position.distance_to(player.global_position) <= WORKBENCH_RANGE:
			return true
	return false


## Raison pour laquelle on ne peut pas utiliser le plan, ou "" si c'est possible.
func blocker(player: Player, id: String) -> String:
	var recipe := get_recipe(id)
	if not Progression.is_unlocked(id):
		if Progression.level < int(recipe["level"]):
			return "Niveau %d requis" % int(recipe["level"])
		return "À débloquer (%d pt)" % int(recipe["points"])
	if not has_resources(player, id):
		return "Ressources manquantes"
	if not near_station(player, id):
		return "Il faut un établi à côté" if get_recipe(id)["station"] == "workbench" else "Il faut un feu de camp à côté"
	return ""


## Retire le coût : d'abord du sac, puis des coffres de la base.
func pay(player: Player, id: String) -> void:
	var cost: Dictionary = get_recipe(id).get("cost", {})
	for item: String in cost:
		var left := int(cost[item])
		for inv: Inventory in base_inventories(player):
			var taken := mini(left, inv.count_of(item))
			if taken > 0:
				inv.remove_item(item, taken)
				left -= taken
			if left <= 0:
				break


## "4/10 Bois, 1/2 Ferraille" (disponible dans le sac et les coffres / requis).
func cost_text(id: String, player: Player = null) -> String:
	var parts: Array = []
	var cost: Dictionary = get_recipe(id).get("cost", {})
	for item: String in cost:
		var name: String = ItemDB.get_item(item)["name"]
		if player != null:
			parts.append("%d/%d %s" % [mini(available(player, item), 999), int(cost[item]), name])
		else:
			parts.append("%d %s" % [int(cost[item]), name])
	return ", ".join(parts)
