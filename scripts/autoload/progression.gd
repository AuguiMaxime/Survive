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
