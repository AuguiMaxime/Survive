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
	"raw_meat": {
		"name": "Viande crue", "kind": "consumable", "stack": 10,
		"color": Color(0.80, 0.30, 0.32), "use": {"hunger": 15.0},
		## Une chance sur deux d'être malade : à cuire au feu de camp.
		"risk": {"chance": 0.5, "health": -12.0, "thirst": -10.0},
	},
	"cooked_meat": {
		"name": "Viande grillée", "kind": "consumable", "stack": 10,
		"color": Color(0.55, 0.32, 0.18), "use": {"hunger": 40.0, "health": 5.0},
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
	"cloth": {
		"name": "Tissu", "kind": "material", "stack": 20,
		"color": Color(0.80, 0.75, 0.65),
	},
	"fuel": {
		"name": "Jerrican d'essence", "kind": "material", "stack": 3,
		"color": Color(0.80, 0.15, 0.12),
	},
	"ammo_9mm": {
		"name": "Balles 9mm", "kind": "ammo", "stack": 30,
		"color": Color(0.85, 0.70, 0.30),
	},
	"shells": {
		"name": "Cartouches", "kind": "ammo", "stack": 20,
		"color": Color(0.75, 0.25, 0.20),
	},
	"spear": {
		"name": "Lance", "kind": "weapon", "stack": 1, "color": Color(0.60, 0.45, 0.28),
		"damage": 14.0, "range": 88.0, "cooldown": 0.55, "durability": 30,
	},
	"axe": {
		"name": "Hache", "kind": "weapon", "stack": 1, "color": Color(0.55, 0.60, 0.65),
		"damage": 22.0, "range": 70.0, "cooldown": 0.65, "durability": 70, "chop": 2,
	},
	"pistol": {
		"name": "Pistolet", "kind": "weapon", "stack": 1, "color": Color(0.30, 0.30, 0.33),
		"damage": 24.0, "range": 380.0, "cooldown": 0.45, "durability": 150,
		"ammo": "ammo_9mm", "noise": 650.0,
	},
	"shotgun": {
		"name": "Fusil à pompe", "kind": "weapon", "stack": 1, "color": Color(0.40, 0.28, 0.20),
		"damage": 55.0, "range": 230.0, "cooldown": 1.0, "durability": 90,
		"ammo": "shells", "noise": 900.0, "spread": 3,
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
	"poor": [["chips", 30], ["water", 20], ["soda", 12], ["canned_food", 8], ["bandage", 6], ["scrap", 12], ["cloth", 12], ["knife", 2]],
	"medium": [["chips", 15], ["water", 20], ["soda", 10], ["canned_food", 18], ["bandage", 12], ["scrap", 14], ["cloth", 10], ["knife", 6], ["bat", 4], ["ammo_9mm", 5], ["pistol", 1], ["fuel", 3]],
	"rich": [["water", 18], ["canned_food", 22], ["bandage", 18], ["scrap", 12], ["cloth", 8], ["knife", 6], ["bat", 8], ["ammo_9mm", 12], ["shells", 8], ["pistol", 4], ["shotgun", 2]],
	"fridge": [["water", 30], ["soda", 25], ["canned_food", 20], ["chips", 10]],
	"medical": [["bandage", 40], ["cloth", 20], ["water", 15], ["soda", 5]],
	"locker": [["ammo_9mm", 25], ["shells", 15], ["pistol", 10], ["shotgun", 6], ["knife", 8], ["bat", 5], ["bandage", 10], ["scrap", 10]],
	"pump": [["fuel", 60], ["soda", 15], ["chips", 15], ["scrap", 10]],
	"hay": [["wood", 35], ["cloth", 30], ["water", 15], ["raw_meat", 10], ["scrap", 10]],
	"supply": [["ammo_9mm", 18], ["shells", 12], ["bandage", 18], ["canned_food", 18], ["water", 14], ["fuel", 8], ["pistol", 5], ["shotgun", 4], ["axe", 3]],
	"shelf": [["chips", 25], ["canned_food", 25], ["water", 20], ["soda", 15], ["cloth", 5]],
	## Butin sur les zombies et les pillards.
	"zombie": [["cloth", 30], ["scrap", 20], ["chips", 10], ["bandage", 8], ["ammo_9mm", 6]],
	"bandit": [["fuel", 8], ["ammo_9mm", 30], ["shells", 10], ["bandage", 15], ["canned_food", 15], ["water", 15], ["pistol", 6], ["shotgun", 2]],
	"boss": [["ammo_9mm", 20], ["shells", 15], ["bandage", 15], ["shotgun", 8], ["pistol", 8], ["canned_food", 10]],
}

## Quantité tirée d'un coup pour les objets qui vont par paquets.
const PACK_SIZE := {"ammo_9mm": 8, "shells": 4, "scrap": 2, "cloth": 2}


func get_item(id: String) -> Dictionary:
	return ITEMS.get(id, {})


func roll_loot(quality: float, rng: RandomNumberGenerator, container_kind: String) -> Array:
	var table_name := "poor"
	if LOOT_TABLES.has(container_kind):
		table_name = container_kind
	elif quality >= 0.7:
		table_name = "rich"
	elif quality >= 0.35:
		table_name = "medium"
	var table: Array = LOOT_TABLES[table_name]
	var count := rng.randi_range(0, 2) + int(quality * 3.0)
	var result: Array = []
	for i in count:
		var id := _pick_weighted(table, rng)
		result.append({"id": id, "count": PACK_SIZE.get(id, 1)})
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
