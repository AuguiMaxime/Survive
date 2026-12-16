class_name SurvivalStats
extends Node
## Jauges de survie, toutes sur 0-100 :
## santé, satiété (faim), hydratation (soif) et fatigue (100 = épuisé).
## Le temps qui passe est celui du jeu : dormir accélère tout.

signal changed
signal died

const HUNGER_PER_HOUR := 5.0
const THIRST_PER_HOUR := 7.0
const FATIGUE_PER_HOUR := 4.5
const SLEEP_RECOVERY_PER_HOUR := 14.0
const STARVING_DAMAGE_PER_HOUR := 12.0
const REGEN_PER_HOUR := 3.0

var health := 100.0
var hunger := 100.0
var thirst := 100.0
var fatigue := 0.0
var sleeping := false
var dead := false


func _process(delta: float) -> void:
	if dead:
		return
	var hours := GameTime.game_hours(delta)
	var metabolism := 0.5 if sleeping else 1.0
	hunger = maxf(0.0, hunger - HUNGER_PER_HOUR * hours * metabolism)
	thirst = maxf(0.0, thirst - THIRST_PER_HOUR * hours * metabolism)
	if sleeping:
		fatigue = maxf(0.0, fatigue - SLEEP_RECOVERY_PER_HOUR * hours)
	else:
		fatigue = minf(100.0, fatigue + FATIGUE_PER_HOUR * hours * Weather.fatigue_multiplier())

	if hunger <= 0.0 or thirst <= 0.0:
		damage(STARVING_DAMAGE_PER_HOUR * hours)
	elif hunger > 50.0 and thirst > 50.0 and fatigue < 85.0:
		health = minf(100.0, health + REGEN_PER_HOUR * hours)
	changed.emit()


func damage(amount: float) -> void:
	if dead:
		return
	health = maxf(0.0, health - amount)
	changed.emit()
	if health <= 0.0:
		dead = true
		sleeping = false
		died.emit()


## Applique les effets d'un objet : {"hunger": 30, "thirst": -5, ...}
func apply(effects: Dictionary) -> void:
	for key: String in effects:
		var value: float = effects[key]
		match key:
			"health":
				health = clampf(health + value, 0.0, 100.0)
			"hunger":
				hunger = clampf(hunger + value, 0.0, 100.0)
			"thirst":
				thirst = clampf(thirst + value, 0.0, 100.0)
			"fatigue":
				fatigue = clampf(fatigue + value, 0.0, 100.0)
	changed.emit()


func speed_multiplier() -> float:
	var mult := 1.0
	if fatigue > 85.0:
		mult *= 0.7
	if health < 25.0:
		mult *= 0.85
	return mult


func reset_for_respawn() -> void:
	health = 100.0
	hunger = 70.0
	thirst = 70.0
	fatigue = 10.0
	sleeping = false
	dead = false
	changed.emit()


func to_data() -> Dictionary:
	return {"health": health, "hunger": hunger, "thirst": thirst, "fatigue": fatigue}


func from_data(data: Dictionary) -> void:
	health = clampf(float(data.get("health", 100.0)), 1.0, 100.0)
	hunger = clampf(float(data.get("hunger", 100.0)), 0.0, 100.0)
	thirst = clampf(float(data.get("thirst", 100.0)), 0.0, 100.0)
	fatigue = clampf(float(data.get("fatigue", 0.0)), 0.0, 100.0)
	sleeping = false
	dead = false
	changed.emit()
