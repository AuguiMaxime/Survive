extends Node
## Expérience et niveaux (façon ARK). Les points gagnés serviront à débloquer
## les plans de craft et de construction.

signal changed
signal leveled_up(level: int)

var level := 1
var xp := 0
var unlock_points := 0
## Plans débloqués avec des points (id -> true).
var unlocked := {}


func xp_to_next() -> int:
	return 50 + level * 50


func add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		unlock_points += 1
		leveled_up.emit(level)
		Sfx.play("levelup")
		Events.toast.emit("Niveau %d ! +1 point de déblocage" % level)
	changed.emit()


## Un plan est connu s'il est gratuit et que le niveau est atteint, ou s'il a été acheté.
func is_unlocked(recipe_id: String) -> bool:
	if unlocked.has(recipe_id):
		return true
	var recipe := Recipes.get_recipe(recipe_id)
	return not recipe.is_empty() and int(recipe["points"]) == 0 and level >= int(recipe["level"])


func can_unlock(recipe_id: String) -> bool:
	var recipe := Recipes.get_recipe(recipe_id)
	return not recipe.is_empty() and not is_unlocked(recipe_id) \
		and level >= int(recipe["level"]) and unlock_points >= int(recipe["points"])


func unlock(recipe_id: String) -> bool:
	if not can_unlock(recipe_id):
		return false
	unlock_points -= int(Recipes.get_recipe(recipe_id)["points"])
	unlocked[recipe_id] = true
	changed.emit()
	return true


func reset() -> void:
	level = 1
	xp = 0
	unlock_points = 0
	unlocked.clear()
	changed.emit()


func to_data() -> Dictionary:
	return {"level": level, "xp": xp, "unlock_points": unlock_points, "unlocked": unlocked.keys()}


func from_data(data: Dictionary) -> void:
	level = int(data.get("level", 1))
	xp = int(data.get("xp", 0))
	unlock_points = int(data.get("unlock_points", 0))
	unlocked.clear()
	for id: Variant in data.get("unlocked", []):
		unlocked[str(id)] = true
	changed.emit()
