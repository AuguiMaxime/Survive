extends Node
## Base de données des objets et des tables de loot.
## Ajouter un objet = ajouter une entrée ici, rien d'autre à toucher.

const ITEMS := {
	"water": {
		"name": "Eau", "kind": "consumable", "stack": 5,
		"color": Color(0.30, 0.55, 0.95), "use": {"thirst": 40.0},
	},
	"canned_food": {
		"name": "Conserve", "kind": "consumable", "stack": 5,
		"color": Color(0.75, 0.45, 0.20), "use": {"hunger": 35.0},
	},
	"chips": {
		"name": "Chips", "kind": "consumable", "stack": 10,
		"color": Color(0.90, 0.75, 0.25), "use": {"hunger": 12.0, "thirst": -4.0},
	},
	"soda": {
		"name": "Soda", "kind": "consumable", "stack": 5,
		"color": Color(0.80, 0.20, 0.25), "use": {"thirst": 25.0, "fatigue": -8.0},
	},
	"bandage": {
		"name": "Bandage", "kind": "consumable", "stack": 5,
		"color": Color(0.92, 0.92, 0.88), "use": {"health": 25.0},
	},
	"wood": {
		"name": "Bois", "kind": "material", "stack": 20,
		"color": Color(0.55, 0.38, 0.22),
	},
	"scrap": {
		"name": "Ferraille", "kind": "material", "stack": 20,
		"color": Color(0.55, 0.58, 0.62),
	},
	"knife": {
		"name": "Couteau", "kind": "weapon", "stack": 1, "color": Color(0.75, 0.78, 0.82),
		"damage": 16.0, "range": 64.0, "cooldown": 0.40, "durability": 60,
	},
	"bat": {
		"name": "Batte", "kind": "weapon", "stack": 1, "color": Color(0.70, 0.55, 0.35),
		"damage": 26.0, "range": 78.0, "cooldown": 0.70, "durability": 40,
	},
}

## Arme utilisée quand rien n'est équipé.
const FISTS := {"name": "Poings", "damage": 7.0, "range": 58.0, "cooldown": 0.50}

## Tables pondérées [id, poids]. Plus la zone est dangereuse, meilleur est le loot.
const LOOT_TABLES := {
	"poor": [["chips", 30], ["water", 20], ["soda", 12], ["canned_food", 8], ["bandage", 6], ["scrap", 10], ["knife", 2]],
	"medium": [["chips", 15], ["water", 20], ["soda", 10], ["canned_food", 18], ["bandage", 12], ["scrap", 12], ["knife", 6], ["bat", 4]],
	"rich": [["water", 18], ["canned_food", 22], ["bandage", 18], ["scrap", 10], ["knife", 8], ["bat", 10]],
	"fridge": [["water", 30], ["soda", 25], ["canned_food", 20], ["chips", 10]],
}


func get_item(id: String) -> Dictionary:
	return ITEMS.get(id, {})


func roll_loot(quality: float, rng: RandomNumberGenerator, container_kind: String) -> Array:
	var table_name := "poor"
	if container_kind == "fridge":
		table_name = "fridge"
	elif quality >= 0.7:
		table_name = "rich"
	elif quality >= 0.35:
		table_name = "medium"
	var table: Array = LOOT_TABLES[table_name]
	var count := rng.randi_range(0, 2) + int(quality * 3.0)
	var result: Array = []
	for i in count:
		result.append({"id": _pick_weighted(table, rng), "count": 1})
	return result


func _pick_weighted(table: Array, rng: RandomNumberGenerator) -> String:
	var total := 0
	for entry: Array in table:
		total += int(entry[1])
	var roll := rng.randi_range(0, total - 1)
	for entry: Array in table:
		roll -= int(entry[1])
		if roll < 0:
			return entry[0]
	return table[0][0]
