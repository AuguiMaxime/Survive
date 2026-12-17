class_name ChunkManager
extends Node2D
## Charge les chunks autour du joueur et décharge les lointains.
## Un seul chunk est construit par image pour éviter les saccades.
## La carte est donc virtuellement infinie et seule une petite zone est en mémoire.

signal chunks_changed

const LOAD_RADIUS := 2
const UNLOAD_RADIUS := 3

var gen: WorldGen
var focus: Node2D

var _chunks := {}  # Vector2i -> Chunk
var _queue: Array[Vector2i] = []
var _last_centers: Array = []


func _ready() -> void:
	y_sort_enabled = true


func setup(world_gen: WorldGen, focus_node: Node2D) -> void:
	gen = world_gen
	focus = focus_node


func _process(_delta: float) -> void:
	if focus == null:
		return
	var centers := _centers()
	if centers != _last_centers:
		_last_centers = centers
		_refresh(centers)
	if not _queue.is_empty():
		var c: Vector2i = _queue.pop_front()
		if not _chunks.has(c):
			_load(c)


## Charge immédiatement les chunks autour d'une position (départ, réapparition).
func load_around_now(pos: Vector2) -> void:
	var center := Iso.world_to_chunk(pos)
	for y in range(center.y - 1, center.y + 2):
		for x in range(center.x - 1, center.x + 2):
			var c := Vector2i(x, y)
			if not _chunks.has(c):
				_load(c)


## Chunks autour du joueur et, chez l'hôte en coop, autour des autres joueurs
## (les zombies de l'hôte doivent pouvoir marcher près d'eux).
func _centers() -> Array:
	var result: Array = [Iso.world_to_chunk(focus.global_position)]
	if Net.is_host():
		for p: Node2D in get_tree().get_nodes_in_group("players"):
			var c := Iso.world_to_chunk(p.global_position)
			if not result.has(c):
				result.append(c)
	return result


func _distance_to_centers(c: Vector2i, centers: Array) -> int:
	var best := 1 << 30
	for center: Vector2i in centers:
		best = mini(best, _chebyshev(c, center))
	return best


func _refresh(centers: Array) -> void:
	for c: Vector2i in _chunks.keys():
		if _distance_to_centers(c, centers) > UNLOAD_RADIUS:
			_chunks[c].queue_free()
			_chunks.erase(c)
			chunks_changed.emit()
	_queue.clear()
	for center: Vector2i in centers:
		for y in range(center.y - LOAD_RADIUS, center.y + LOAD_RADIUS + 1):
			for x in range(center.x - LOAD_RADIUS, center.x + LOAD_RADIUS + 1):
				var c := Vector2i(x, y)
				if not _chunks.has(c) and not _queue.has(c):
					_queue.append(c)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _distance_to_centers(a, centers) < _distance_to_centers(b, centers))


func _load(c: Vector2i) -> void:
	var chunk := Chunk.new()
	chunk.name = "Chunk_%d_%d" % [c.x, c.y]
	add_child(chunk)
	chunk.build(gen.generate_chunk(c))
	_chunks[c] = chunk
	chunks_changed.emit()


func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func get_chunk_at_tile(t: Vector2i) -> Chunk:
	return _chunks.get(Iso.tile_to_chunk(t))


## Pose une construction : enregistrée dans WorldState puis affichée.
func place_structure(type: String, tile: Vector2i) -> Structure:
	var entry := WorldState.add_structure(type, tile, Structure.max_hp(type))
	var chunk := get_chunk_at_tile(tile)
	return chunk.add_structure_node(entry) if chunk != null else null


## Une case où l'on peut construire : chargée, libre, hors des murs générés.
func can_build_at(tile: Vector2i) -> bool:
	var chunk := get_chunk_at_tile(tile)
	return chunk != null and chunk.is_walkable_tile(tile)


## Rectangle (en cases) qui couvre les chunks chargés autour du joueur local
## (en coop, des chunks lointains peuvent être chargés pour les autres joueurs).
func loaded_tile_rect() -> Rect2i:
	if _chunks.is_empty():
		return Rect2i()
	var lo := Vector2i(1 << 30, 1 << 30)
	var hi := Vector2i(-(1 << 30), -(1 << 30))
	var center := Iso.world_to_chunk(focus.global_position) if focus != null else Vector2i.ZERO
	for c: Vector2i in _chunks:
		if focus != null and _chebyshev(c, center) > UNLOAD_RADIUS:
			continue
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	return Rect2i(lo * Iso.CHUNK_SIZE, (hi - lo + Vector2i.ONE) * Iso.CHUNK_SIZE)


## Vrai si on peut marcher sur la case (porte ouverte, lit, feu : oui).
func is_passable_tile(t: Vector2i) -> bool:
	var chunk := get_chunk_at_tile(t)
	return chunk != null and chunk.is_passable_tile(t)


func loaded_count() -> int:
	return _chunks.size()


## Vrai si la position est dans un chunk chargé et pas dans un mur/meuble.
func is_walkable(world_pos: Vector2) -> bool:
	var t := Iso.world_to_tilei(world_pos)
	var chunk := get_chunk_at_tile(t)
	return chunk != null and chunk.is_walkable_tile(t)


func is_indoors(world_pos: Vector2) -> bool:
	var t := Iso.world_to_tilei(world_pos)
	var chunk := get_chunk_at_tile(t)
	return chunk != null and chunk.get_ground(t) == WorldGen.Ground.FLOOR
