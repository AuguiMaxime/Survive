extends Node
## Sauvegarde et chargement de la partie (3 emplacements, fichiers JSON).
## Sauvegarde automatique : toutes les minutes, au réveil, quand l'appli passe
## en arrière-plan (bouton accueil sur Android) et à la fermeture.

signal saved

const SAVE_VERSION := 3
const AUTOSAVE_INTERVAL := 60.0
const MENU_SCENE := "res://scenes/main_menu.tscn"
const GAME_SCENE := "res://scenes/game.tscn"

const SLOT_COUNT := 3
const OLD_SAVE_PATH := "user://saves/partie.json"

## Emplacement choisi dans le menu (1 à SLOT_COUNT).
var current_slot := 1
var save_path := slot_path(1)
## Partie en cours (enregistrée par la scène de jeu).
var game: Node = null
## Données du joueur chargées, appliquées par la scène de jeu à son démarrage.
var pending_player: Dictionary = {}
## Compagnons chargés, recréés par la scène de jeu.
var pending_companions: Array = []

var _autosave_timer := AUTOSAVE_INTERVAL


func _ready() -> void:
	_migrate_old_save()


static func slot_path(slot: int) -> String:
	return "user://saves/partie_%d.json" % slot


func select_slot(slot: int) -> void:
	current_slot = clampi(slot, 1, SLOT_COUNT)
	save_path = slot_path(current_slot)


## L'ancienne sauvegarde unique (v0.4 et avant) devient l'emplacement 1.
func _migrate_old_save() -> void:
	if FileAccess.file_exists(OLD_SAVE_PATH) and not FileAccess.file_exists(slot_path(1)):
		DirAccess.rename_absolute(OLD_SAVE_PATH, slot_path(1))


func has_save(path: String = "") -> bool:
	return FileAccess.file_exists(path if path != "" else save_path)


## Résumé affiché dans le menu : {day, level, saved_at} ou {} sans sauvegarde.
func save_summary(path: String = "") -> Dictionary:
	var data := _read(path if path != "" else save_path)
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
	pending_companions = []
	_autosave_timer = AUTOSAVE_INTERVAL


## Charge la sauvegarde dans les singletons. Faux si absente ou illisible.
func load_game() -> bool:
	var data := _read(save_path)
	if data.is_empty():
		return false
	WorldState.from_data(data.get("world", {}))
	GameTime.from_data(data.get("time", {}))
	Progression.from_data(data.get("progression", {}))
	Weather.from_data(data.get("weather", {}))
	pending_player = data.get("player", {})
	pending_companions = data.get("companions", [])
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
		"companions": game.call("companions_to_data") if game.has_method("companions_to_data") else [],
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


## Coop (client) : le monde vient de l'hôte, mais le personnage (sac, niveau,
## santé) est gardé chez le client, dans un fichier propre à ce monde.
func prepare_coop_client(world_seed: int) -> void:
	save_path = "user://saves/coop_%d.json" % world_seed
	Progression.reset()
	pending_player = {}
	var data := _read(save_path)
	if not data.is_empty():
		Progression.from_data(data.get("progression", {}))
		pending_player = data.get("player", {})
	_autosave_timer = AUTOSAVE_INTERVAL


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(save_path)


func _read(path: String) -> Dictionary:
	if not has_save(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary or int(parsed.get("version", 0)) > SAVE_VERSION:
		push_warning("Sauvegarde illisible ou trop récente : %s" % path)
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
	Net.leave()
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)


func start_game() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)
