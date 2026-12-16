class_name Inventory
extends RefCounted
## Inventaire en cases. Chaque case vaut null ou {id, count, durability}.
## Utilisé par le joueur et par tous les conteneurs.

signal changed

var slots: Array = []


func _init(size: int = 20) -> void:
	slots.resize(size)


func size() -> int:
	return slots.size()


func get_slot(index: int) -> Variant:
	if index < 0 or index >= slots.size():
		return null
	return slots[index]


## Ajoute des objets (empile si possible). Retourne la quantité qui n'a pas pu entrer.
func add_item(id: String, count: int = 1, durability: int = -1) -> int:
	var def := ItemDB.get_item(id)
	if def.is_empty():
		push_warning("Objet inconnu : %s" % id)
		return count
	var max_stack: int = def.get("stack", 1)
	if durability < 0 and def.has("durability"):
		durability = def["durability"]
	if max_stack > 1:
		for slot: Variant in slots:
			if count <= 0:
				break
			if slot != null and slot["id"] == id and int(slot["count"]) < max_stack:
				var added := mini(count, max_stack - int(slot["count"]))
				slot["count"] = int(slot["count"]) + added
				count -= added
	for i in slots.size():
		if count <= 0:
			break
		if slots[i] == null:
			var added := mini(count, max_stack)
			slots[i] = {"id": id, "count": added, "durability": durability}
			count -= added
	changed.emit()
	return count


## Retire `count` objets d'une case.
func remove_from(index: int, count: int = 1) -> void:
	var slot: Variant = get_slot(index)
	if slot == null:
		return
	slot["count"] = int(slot["count"]) - count
	if int(slot["count"]) <= 0:
		slots[index] = null
	changed.emit()


func count_of(id: String) -> int:
	var total := 0
	for slot: Variant in slots:
		if slot != null and slot["id"] == id:
			total += int(slot["count"])
	return total


## Retire `count` objets d'un type, où qu'ils soient. Faux s'il n'y en a pas assez.
func remove_item(id: String, count: int) -> bool:
	if count_of(id) < count:
		return false
	for i in range(slots.size() - 1, -1, -1):
		if count <= 0:
			break
		var slot: Variant = slots[i]
		if slot != null and slot["id"] == id:
			var taken := mini(count, int(slot["count"]))
			slot["count"] = int(slot["count"]) - taken
			count -= taken
			if int(slot["count"]) <= 0:
				slots[i] = null
	changed.emit()
	return true


## Déplace le contenu d'une case vers un autre inventaire. Faux si rien n'a bougé.
func move_slot_to(index: int, other: Inventory) -> bool:
	var slot: Variant = get_slot(index)
	if slot == null:
		return false
	var count: int = slot["count"]
	var left := other.add_item(slot["id"], count, slot["durability"])
	if left == count:
		return false
	if left == 0:
		slots[index] = null
	else:
		slot["count"] = left
	changed.emit()
	return true


## Vide l'inventaire et retourne son contenu.
func take_all() -> Array:
	var items: Array = []
	for i in slots.size():
		if slots[i] != null:
			items.append(slots[i])
			slots[i] = null
	changed.emit()
	return items


## Données JSON (sauvegarde) : tableau de cases, null pour une case vide.
func to_data() -> Array:
	return slots.duplicate(true)


func from_data(data: Array) -> void:
	slots.clear()
	slots.resize(data.size())
	for i in data.size():
		var slot: Variant = data[i]
		if slot is Dictionary and not ItemDB.get_item(str(slot.get("id", ""))).is_empty():
			slots[i] = {
				"id": str(slot["id"]),
				"count": int(slot.get("count", 1)),
				"durability": int(slot.get("durability", -1)),
			}
	changed.emit()


func is_empty() -> bool:
	for slot: Variant in slots:
		if slot != null:
			return false
	return true
