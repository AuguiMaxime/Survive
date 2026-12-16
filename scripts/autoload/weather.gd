extends Node
## Météo du monde : beau temps, pluie, brouillard, orage.
## Change toutes les quelques heures de jeu. La pluie et le brouillard
## gênent la vue des zombies ; être mouillé fatigue plus vite.

signal changed(state: String)

const STATES := {
	"clear": {"name": "Beau temps", "weight": 50, "detect": 1.0, "fatigue": 1.0, "tint": Color(1, 1, 1)},
	"rain": {"name": "Pluie", "weight": 25, "detect": 0.8, "fatigue": 1.3, "tint": Color(0.82, 0.85, 0.92)},
	"fog": {"name": "Brouillard", "weight": 15, "detect": 0.6, "fatigue": 1.0, "tint": Color(0.88, 0.9, 0.9)},
	"storm": {"name": "Orage", "weight": 10, "detect": 0.7, "fatigue": 1.5, "tint": Color(0.62, 0.66, 0.78)},
}

var state := "clear"
var hours_left := 6
## 0 -> 1 : montée progressive de l'effet visuel lors d'un changement.
var strength := 0.0


func _ready() -> void:
	GameTime.hour_changed.connect(_on_hour)


func reset() -> void:
	state = "clear"
	hours_left = 6
	strength = 0.0


func _on_hour(_hour: int) -> void:
	hours_left -= 1
	if hours_left <= 0:
		set_state(_pick_next())


func set_state(new_state: String, duration: int = -1) -> void:
	if new_state != state:
		strength = 0.0
	state = new_state
	hours_left = duration if duration > 0 else randi_range(2, 8)
	changed.emit(state)
	if state != "clear":
		Events.toast.emit("Météo : %s" % display_name())


func _pick_next() -> String:
	var total := 0
	for id: String in STATES:
		total += int(STATES[id]["weight"])
	var roll := randi_range(0, total - 1)
	for id: String in STATES:
		roll -= int(STATES[id]["weight"])
		if roll < 0:
			return id
	return "clear"


func _process(delta: float) -> void:
	strength = minf(1.0, strength + delta * 0.25)


func display_name() -> String:
	return STATES[state]["name"]


func is_raining() -> bool:
	return state == "rain" or state == "storm"


func detection_multiplier() -> float:
	return lerpf(1.0, float(STATES[state]["detect"]), strength)


func fatigue_multiplier() -> float:
	return float(STATES[state]["fatigue"])


func tint() -> Color:
	return Color.WHITE.lerp(STATES[state]["tint"], strength)


func to_data() -> Dictionary:
	return {"state": state, "hours_left": hours_left}


func from_data(data: Dictionary) -> void:
	state = str(data.get("state", "clear"))
	if not STATES.has(state):
		state = "clear"
	hours_left = int(data.get("hours_left", 6))
	strength = 1.0
