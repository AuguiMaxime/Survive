extends Node
## Sauvegarde et chargement de la partie (un emplacement, fichier JSON).
## Sauvegarde automatique : toutes les minutes, au réveil, quand l'appli passe
## en arrière-plan (bouton accueil sur Android) et à la fermeture.

signal saved

const SAVE_VERSION := 3
const AUTOSAVE_INTERVAL := 60.0
const MENU_SCENE := "res://scenes/main_menu.tscn"
const GAME_SCENE := "res://scenes/game.tscn"

var save_path := "user://saves/partie.json"
## Partie en cours (enregistrée par la scène de jeu).
var game: Node = null
## Données du joueur chargées, appliquées par la scène de jeu à son démarrage.
var pending_player: Dictionary = {}

var _autosave_timer := AUTOSAVE_INTERVAL


func has_save() -> bool:
	return FileAccess.file_exists(save_path)


## Résumé affiché dans le menu : {day, level, saved_at} ou {} sans sauvegarde.
func save_summary() -> Dictionary:
	var data := _read()
	if data.is_empty():
		return {}
	return {
		"day": int(data.get("time", {}).get("day", 1)),
		"level": int(data.get("progression", {}).get("level", 1)),
		"saved_at": str(data.get("saved_at", "")),
	}


## Prépare une nouvelle partie (nouveau monde, nouvelle graine).
func new_game(seed_value: int = -1) -> void:
	WorldState.reset(seed_value)
	GameTime.reset()
	Progression.reset()
	Weather.reset()
	pending_player = {}
	_autosave_timer = AUTOSAVE_INTERVAL


## Charge la sauvegarde dans les singletons. Faux si absente ou illisible.
func load_game() -> bool:
	var data := _read()
	if data.is_empty():
		return false
	WorldState.from_data(data.get("world", {}))
	GameTime.from_data(data.get("time", {}))
	Progression.from_data(data.get("progression", {}))
	Weather.from_data(data.get("weather", {}))
	pending_player = data.get("player", {})
	_autosave_timer = AUTOSAVE_INTERVAL
	return true


func save_game() -> bool:
	if game == null or not is_instance_valid(game):
		return false
	var player: Player = game.get("player")
	if player == null or player.is_dead:
		return false  # pas de sauvegarde pendant la mort
	var data := {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"world": WorldState.to_data(),
		"time": GameTime.to_data(),
		"progression": Progression.to_data(),
		"weather": Weather.to_data(),
		"player": player.to_data(),
	}
	DirAccess.make_dir_recursive_absolute(save_path.get_base_dir())
	# Écriture dans un fichier temporaire puis remplacement : une coupure
	# pendant l'écriture ne corrompt pas l'ancienne sauvegarde.
	var tmp_path := save_path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("Sauvegarde impossible : %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var err := DirAccess.rename_absolute(tmp_path, save_path)
	if err != OK:
		push_error("Sauvegarde impossible : %s" % error_string(err))
		return false
	_autosave_timer = AUTOSAVE_INTERVAL
	saved.emit()
	return true


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(save_path)


func _read() -> Dictionary:
	if not has_save():
		return {}
	var text := FileAccess.get_file_as_string(save_path)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary or int(parsed.get("version", 0)) > SAVE_VERSION:
		push_warning("Sauvegarde illisible ou trop récente : %s" % save_path)
		return {}
	return parsed


func _process(delta: float) -> void:
	if game == null or not is_instance_valid(game) or get_tree().paused:
		return
	_autosave_timer -= delta
	if _autosave_timer <= 0.0:
		_autosave_timer = AUTOSAVE_INTERVAL
		save_game()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			save_game()


func go_to_menu() -> void:
	save_game()
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)


func start_game() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)
