class_name ChunkManager
extends Node2D
## Charge les chunks autour du joueur et décharge les lointains.
## Un seul chunk est construit par image pour éviter les saccades.
## La carte est donc virtuellement infinie et seule une petite zone est en mémoire.

const LOAD_RADIUS := 2
const UNLOAD_RADIUS := 3

var gen: WorldGen
var focus: Node2D

var _chunks := {}  # Vector2i -> Chunk
var _queue: Array[Vector2i] = []
var _last_center := Vector2i(1 << 30, 0)


func _ready() -> void:
	y_sort_enabled = true


func setup(world_gen: WorldGen, focus_node: Node2D) -> void:
	gen = world_gen
	focus = focus_node


func _process(_delta: float) -> void:
	if focus == null:
		return
	var center := Iso.world_to_chunk(focus.global_position)
	if center != _last_center:
		_last_center = center
		_refresh(center)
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


func _refresh(center: Vector2i) -> void:
	for c: Vector2i in _chunks.keys():
		if _chebyshev(c, center) > UNLOAD_RADIUS:
			_chunks[c].queue_free()
			_chunks.erase(c)
	_queue.clear()
	for y in range(center.y - LOAD_RADIUS, center.y + LOAD_RADIUS + 1):
		for x in range(center.x - LOAD_RADIUS, center.x + LOAD_RADIUS + 1):
			var c := Vector2i(x, y)
			if not _chunks.has(c):
				_queue.append(c)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _chebyshev(a, center) < _chebyshev(b, center))


func _load(c: Vector2i) -> void:
	var chunk := Chunk.new()
	chunk.name = "Chunk_%d_%d" % [c.x, c.y]
	add_child(chunk)
	chunk.build(gen.generate_chunk(c))
	_chunks[c] = chunk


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
