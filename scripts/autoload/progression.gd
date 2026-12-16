extends Node
## Expérience et niveaux (façon ARK). Les points gagnés serviront à débloquer
## les plans de craft et de construction.

signal changed
signal leveled_up(level: int)

var level := 1
var xp := 0
var unlock_points := 0


func xp_to_next() -> int:
	return 50 + level * 50


func add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		unlock_points += 1
		leveled_up.emit(level)
		Events.toast.emit("Niveau %d ! +1 point de déblocage" % level)
	changed.emit()


func reset() -> void:
	level = 1
	xp = 0
	unlock_points = 0
	changed.emit()


func to_data() -> Dictionary:
	return {"level": level, "xp": xp, "unlock_points": unlock_points}


func from_data(data: Dictionary) -> void:
	level = int(data.get("level", 1))
	xp = int(data.get("xp", 0))
	unlock_points = int(data.get("unlock_points", 0))
	changed.emit()
