extends Node
## Horloge du monde : jour/nuit. 1 heure de jeu = 40 secondes réelles.

signal hour_changed(hour: int)
signal day_changed(day: int)

const MINUTES_PER_SECOND := 1.5
const NIGHT_START := 20
const NIGHT_END := 6

var day := 1
var minutes := 8.0 * 60.0
## Accéléré pendant le sommeil.
var time_scale := 1.0

var _last_hour := 8


func _process(delta: float) -> void:
	minutes += delta * MINUTES_PER_SECOND * time_scale
	while minutes >= 1440.0:
		minutes -= 1440.0
		day += 1
		day_changed.emit(day)
	var hour := get_hour()
	if hour != _last_hour:
		_last_hour = hour
		hour_changed.emit(hour)


## Heures de jeu écoulées pendant `delta` secondes réelles.
func game_hours(delta: float) -> float:
	return delta * MINUTES_PER_SECOND * time_scale / 60.0


func get_hour() -> int:
	return int(minutes / 60.0)


func is_night() -> bool:
	var hour := get_hour()
	return hour >= NIGHT_START or hour < NIGHT_END


## 1 en plein jour, 0 en pleine nuit, transitions douces à l'aube et au crépuscule.
func daylight() -> float:
	var h := minutes / 60.0
	if h < 5.0 or h >= 21.0:
		return 0.0
	if h < 7.0:
		return (h - 5.0) / 2.0
	if h < 19.0:
		return 1.0
	return 1.0 - (h - 19.0) / 2.0


func reset() -> void:
	day = 1
	minutes = 8.0 * 60.0
	time_scale = 1.0
	_last_hour = 8


func to_data() -> Dictionary:
	return {"day": day, "minutes": minutes}


func from_data(data: Dictionary) -> void:
	reset()
	day = int(data.get("day", 1))
	minutes = float(data.get("minutes", 480.0))
	_last_hour = get_hour()


## Coop : l'hôte donne l'heure (sans rater les changements d'heure).
func sync_from(data: Dictionary) -> void:
	day = int(data.get("day", day))
	minutes = float(data.get("minutes", minutes))


func clock_text() -> String:
	return "Jour %d  %02d:%02d" % [day, get_hour(), int(minutes) % 60]
