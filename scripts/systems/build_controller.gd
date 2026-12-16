class_name BuildController
extends Node2D
## Mode construction : un fantôme montre où la construction sera posée
## (devant le joueur, ou sur la case touchée). Poser / Annuler via l'interface.

signal mode_changed(active: bool)

const MAX_TILE_DISTANCE := 5.0

var player: Player
var chunks: ChunkManager
var recipe_id := ""
var target := Vector2i.ZERO
var _manual := false


func setup(p: Player, chunk_manager: ChunkManager) -> void:
	player = p
	chunks = chunk_manager
	z_index = 50
	hide()


func is_active() -> bool:
	return recipe_id != ""


func start(id: String) -> void:
	recipe_id = id
	_manual = false
	_auto_target()
	show()
	mode_changed.emit(true)


func cancel() -> void:
	recipe_id = ""
	hide()
	mode_changed.emit(false)


## Place le fantôme sur la case touchée.
func set_target_world(world_pos: Vector2) -> void:
	target = Iso.world_to_tilei(world_pos)
	_manual = true
	queue_redraw()


func _process(_delta: float) -> void:
	if not is_active():
		return
	if player.is_dead:
		cancel()
		return
	if player.move_input.length() > 0.1:
		_manual = false
	if not _manual:
		_auto_target()
	queue_redraw()


func _auto_target() -> void:
	target = Iso.world_to_tilei(player.global_position + player.facing * 52.0)


func is_valid() -> bool:
	var player_tile := Iso.world_to_tilei(player.global_position)
	if target == player_tile:
		return false
	if Vector2(target - player_tile).length() > MAX_TILE_DISTANCE:
		return false
	return chunks.can_build_at(target)


## Pose la construction si possible. Vrai si posée.
func confirm() -> bool:
	if not is_active():
		return false
	if not is_valid():
		Events.toast.emit("Impossible de construire ici")
		return false
	var reason := Recipes.blocker(player, recipe_id)
	if reason != "":
		Events.toast.emit(reason)
		return false
	var recipe := Recipes.get_recipe(recipe_id)
	Recipes.pay(player, recipe_id)
	chunks.place_structure(recipe["result"], target)
	Sfx.play("build", Iso.tile_center(target))
	Progression.add_xp(5)
	Events.toast.emit("%s construit(e)" % recipe["name"])
	if not Recipes.has_resources(player, recipe_id):
		cancel()
	return true


func _draw() -> void:
	if not is_active():
		return
	var color := Color(0.3, 1.0, 0.4, 0.45) if is_valid() else Color(1.0, 0.3, 0.3, 0.45)
	var center := Iso.tile_center(target)
	draw_colored_polygon(Iso.diamond(center), color)
	var outline := Iso.diamond(center)
	outline.append(outline[0])
	draw_polyline(outline, Color(1, 1, 1, 0.8), 2.0)
	var font := ThemeDB.fallback_font
	draw_string(font, center + Vector2(-80, -30), Recipes.get_recipe(recipe_id)["name"],
		HORIZONTAL_ALIGNMENT_CENTER, 160, 16, Color.WHITE)
