class_name Pathfinder
extends Node
## Recherche de chemin A* sur la grille de cases autour du joueur.
## La grille couvre les chunks chargés et se reconstruit (avec un court délai)
## quand le monde change : chunk chargé, arbre coupé, construction posée,
## porte ouverte... Les zombies l'utilisent quand un mur les sépare de leur cible.

## Accès simple depuis les zombies.
static var instance: Pathfinder

## Nombre maximal de recherches par image, pour garder un jeu fluide.
const BUDGET_PER_FRAME := 6
const REBUILD_DELAY := 0.3

var chunks: ChunkManager
var _astar := AStarGrid2D.new()
var _dirty := true
var _rebuild_timer := 0.0
var _budget := BUDGET_PER_FRAME


func setup(chunk_manager: ChunkManager) -> void:
	chunks = chunk_manager
	instance = self
	chunks.chunks_changed.connect(mark_dirty)
	WorldState.changed.connect(mark_dirty)
	Events.terrain_changed.connect(mark_dirty)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE


func _exit_tree() -> void:
	if instance == self:
		instance = null


func mark_dirty() -> void:
	if not _dirty:
		_dirty = true
		_rebuild_timer = REBUILD_DELAY


func _process(delta: float) -> void:
	_budget = BUDGET_PER_FRAME
	if _dirty:
		_rebuild_timer -= delta
		if _rebuild_timer <= 0.0:
			rebuild()


func rebuild() -> void:
	_dirty = false
	var region := chunks.loaded_tile_rect()
	if not region.has_area():
		return
	_astar.region = region
	_astar.update()
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var t := Vector2i(x, y)
			if not chunks.is_passable_tile(t):
				_astar.set_point_solid(t, true)


func can_search() -> bool:
	return _budget > 0


## Chemin en coordonnées monde (centres de cases), vide si aucun chemin.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	_budget -= 1
	var result := PackedVector2Array()
	if _dirty and _astar.region.has_area() == false:
		return result
	var a := Iso.world_to_tilei(from)
	var b := Iso.world_to_tilei(to)
	if not _astar.is_in_boundsv(a) or not _astar.is_in_boundsv(b):
		return result
	# Une cible dans une case pleine (ex. joueur collé à un meuble) : case libre voisine.
	if _astar.is_point_solid(b):
		b = _nearest_free(b)
		if b == Vector2i(1 << 30, 0):
			return result
	var start_solid := _astar.is_point_solid(a)
	if start_solid:
		_astar.set_point_solid(a, false)
	var cells := _astar.get_id_path(a, b)
	if start_solid:
		_astar.set_point_solid(a, true)
	for i in range(1, cells.size()):
		result.append(Iso.tile_center(cells[i]))
	return result


func _nearest_free(t: Vector2i) -> Vector2i:
	for r in range(1, 3):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := t + Vector2i(dx, dy)
				if _astar.is_in_boundsv(c) and not _astar.is_point_solid(c):
					return c
	return Vector2i(1 << 30, 0)


func is_ready() -> bool:
	return _astar.region.has_area()
