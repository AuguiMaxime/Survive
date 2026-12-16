class_name WorldGen
extends RefCounted
## Génère le contenu d'un chunk de façon déterministe à partir de la graine.
## Mélange de fait-main (plans ASCII dans HANDMADE) et de procédural
## (forêts, routes en grille, maisons aléatoires).

enum Ground { GRASS, FOREST, ROAD, FLOOR, DIRT }

const ROAD_SPACING := 48
const ROAD_WIDTH := 3
const ROAD_OFFSET := 20

## Plans faits main, un par chunk (16 lignes de 16 caractères).
## Légende : # mur, . plancher, B lit, C caisse, F frigo, T arbre,
## g herbe, d terre, r route. Un espace laisse la main au procédural.
const HANDMADE := {
	Vector2i(0, 0): [
		"gggTgggggggTgggg",
		"gTgggggggggggggT",
		"ggg##########ggg",
		"ggg#........#ggg",
		"ggg#.B....C.#ggg",
		"ggg#........#ggg",
		"ggg#........#ggg",
		"ggg#.F......dddd",
		"ggg#........#ggg",
		"ggg####..####ggg",
		"gggggggddggggggg",
		"ggTggggddgggTggg",
		"gggggggddggggggg",
		"gTggggggdddddddd",
		"ggggTgggggggggTg",
		"gggggggggggggggg",
	],
}

## Lieux importants faits main : nom, qualité (loot et danger) et plan.
## Légende en plus : M armoire à pharmacie, L casier militaire, S rayon,
## V épave de voiture.
const PLACES := {
	Vector2i(2, 0): {
		"name": "Supermarché", "quality": 0.4,
		"map": [
			"gggggggggggggggg",
			"g##############g",
			"g#SS.SS.SS.SS.#g",
			"g#............#g",
			"g#SS.SS.SS.SS.#g",
			"g#............#g",
			"g#SS.SS.SS.FF.#g",
			"g#............#g",
			"g#C..........C#g",
			"g#####....#####g",
			"rrrrrrrrrrrrrrrr",
			"rrrrrrrrrrrrrrrr",
			"rrVrrrrrrVrrrrrr",
			"ggggggggggggTggg",
			"gTgggggggggggggg",
			"gggggggTgggggggg",
		],
	},
	Vector2i(3, -3): {
		"name": "Hôpital Saint-Jean", "quality": 0.7,
		"map": [
			"gggggggggggggggg",
			"gTg##########gTg",
			"ggg#BM.#.MB.#ggg",
			"ggg#...#....#ggg",
			"ggg#B..#..B.#ggg",
			"ggg##.###.###ggg",
			"ggg#........#ggg",
			"ggg#MM....MM#ggg",
			"ggg#........#ggg",
			"ggg#C.....C.#ggg",
			"ggg####..####ggg",
			"ggggggg..ggggggg",
			"gggVggg..gggVggg",
			"gggggggddggggggg",
			"gTggggggdgggggTg",
			"gggggggggggggggg",
		],
	},
	Vector2i(-6, 5): {
		"name": "Base militaire", "quality": 0.95,
		"map": [
			"################",
			"#rrrrrrrrrrrrrr#",
			"#rLLLrrrrLLLrrr#",
			"#rrrrrrrrrrrrrr#",
			"#rr####rr####rr#",
			"#rr#LL#rr#CC#rr#",
			"#rr#..#rr#..#rr#",
			"#rr##.#rr##.#rr#",
			"#rrrrrrrrrrrrrr#",
			"#rrrrVrrrrVrrrr#",
			"#rrrrrrrrrrrrrr#",
			"#rrrrrrrrrrrrrr#",
			"#rrrrrrrrrrrrrr#",
			"#rrrrrrrrrrrrrr#",
			"#rrrrrrrrrrrrrr#",
			"#######rr#######",
		],
	},
}

var world_seed: int
var _terrain := FastNoiseLite.new()
var _danger := FastNoiseLite.new()


func _init(seed_value: int) -> void:
	world_seed = seed_value
	_terrain.seed = seed_value
	_terrain.frequency = 0.035
	_danger.seed = seed_value + 99
	_danger.frequency = 0.01


## Qualité/danger d'une zone, de 0 (pauvre, zombies faibles) à 1 (riche, dangereuse).
## Augmente en s'éloignant du point de départ.
func zone_quality(tile: Vector2i) -> float:
	var place: Dictionary = PLACES.get(Iso.tile_to_chunk(tile), {})
	if not place.is_empty():
		return place["quality"]
	var dist_in_chunks := Vector2(tile).length() / float(Iso.CHUNK_SIZE)
	var q := dist_in_chunks / 14.0 + _danger.get_noise_2d(tile.x, tile.y) * 0.35
	return clampf(q, 0.0, 1.0)


func is_road(t: Vector2i) -> bool:
	return posmod(t.x - ROAD_OFFSET, ROAD_SPACING) < ROAD_WIDTH \
		or posmod(t.y - ROAD_OFFSET, ROAD_SPACING) < ROAD_WIDTH


## Retourne {coord, ground: PackedByteArray, objects: [{type, tile, id}], blocked: {Vector2i: id}, quality}
func generate_chunk(coord: Vector2i) -> Dictionary:
	var size := Iso.CHUNK_SIZE
	var origin := coord * size
	var ground := PackedByteArray()
	ground.resize(size * size)
	var objects: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x, coord.y, world_seed))

	var handmade: Array = HANDMADE.get(coord, PLACES.get(coord, {}).get("map", []))
	var house := Rect2i()
	if handmade.is_empty():
		house = _pick_house_rect(origin, rng)

	for ly in size:
		for lx in size:
			var t := origin + Vector2i(lx, ly)
			var i := ly * size + lx
			if not handmade.is_empty():
				var row: String = handmade[ly]
				var ch := row[lx] if lx < row.length() else " "
				if ch != " ":
					_handmade_tile(ch, t, ground, i, objects)
					continue
			if house.has_area() and house.has_point(t):
				_house_tile(house, t, ground, i, objects)
			else:
				_procedural_tile(t, ground, i, objects, rng)

	if house.has_area():
		_furnish_house(house, objects, rng)

	var blocked := {}
	for n in objects.size():
		var o: Dictionary = objects[n]
		o["id"] = "%d_%d_%d" % [coord.x, coord.y, n]
		if o["type"] in ["wall", "crate", "fridge", "car", "tree", "bed", "medical", "locker", "shelf"]:
			blocked[o["tile"]] = o["id"]

	return {
		"coord": coord,
		"ground": ground,
		"objects": objects,
		"blocked": blocked,
		"quality": zone_quality(origin + Vector2i(size / 2, size / 2)),
	}


func _handmade_tile(ch: String, t: Vector2i, ground: PackedByteArray, i: int, objects: Array) -> void:
	match ch:
		"#":
			ground[i] = Ground.FLOOR
			objects.append({"type": "wall", "tile": t})
		".":
			ground[i] = Ground.FLOOR
		"B":
			ground[i] = Ground.FLOOR
			objects.append({"type": "bed", "tile": t})
		"C":
			ground[i] = Ground.FLOOR
			objects.append({"type": "crate", "tile": t})
		"F":
			ground[i] = Ground.FLOOR
			objects.append({"type": "fridge", "tile": t})
		"M":
			ground[i] = Ground.FLOOR
			objects.append({"type": "medical", "tile": t})
		"L":
			ground[i] = Ground.FLOOR
			objects.append({"type": "locker", "tile": t})
		"S":
			ground[i] = Ground.FLOOR
			objects.append({"type": "shelf", "tile": t})
		"V":
			ground[i] = Ground.ROAD
			objects.append({"type": "car", "tile": t})
		"T":
			ground[i] = Ground.GRASS
			objects.append({"type": "tree", "tile": t})
		"d":
			ground[i] = Ground.DIRT
		"r":
			ground[i] = Ground.ROAD
		_:
			ground[i] = Ground.GRASS


func _procedural_tile(t: Vector2i, ground: PackedByteArray, i: int, objects: Array, rng: RandomNumberGenerator) -> void:
	if is_road(t):
		ground[i] = Ground.ROAD
		if rng.randf() < 0.008:
			objects.append({"type": "car", "tile": t})
		return
	var n := _terrain.get_noise_2d(t.x, t.y)
	if n > 0.15:
		ground[i] = Ground.FOREST
		if rng.randf() < 0.20:
			objects.append({"type": "tree", "tile": t})
	elif n < -0.45:
		ground[i] = Ground.DIRT
	else:
		ground[i] = Ground.GRASS
		var r := rng.randf()
		if r < 0.025:
			objects.append({"type": "tree", "tile": t})
		elif r < 0.028:
			objects.append({"type": "crate", "tile": t})


## Une maison aléatoire dans ~40 % des chunks, jamais sur une route.
func _pick_house_rect(origin: Vector2i, rng: RandomNumberGenerator) -> Rect2i:
	if rng.randf() > 0.4:
		return Rect2i()
	var w := rng.randi_range(6, 9)
	var h := rng.randi_range(5, 8)
	var pos := origin + Vector2i(rng.randi_range(1, Iso.CHUNK_SIZE - w - 1), rng.randi_range(1, Iso.CHUNK_SIZE - h - 1))
	var rect := Rect2i(pos, Vector2i(w, h))
	for y in range(rect.position.y - 1, rect.end.y + 1):
		for x in range(rect.position.x - 1, rect.end.x + 1):
			if is_road(Vector2i(x, y)):
				return Rect2i()
	return rect


func _house_tile(house: Rect2i, t: Vector2i, ground: PackedByteArray, i: int, objects: Array) -> void:
	ground[i] = Ground.FLOOR
	var on_border := t.x == house.position.x or t.y == house.position.y \
		or t.x == house.end.x - 1 or t.y == house.end.y - 1
	# Porte au milieu du mur sud.
	var door := t.y == house.end.y - 1 and t.x == house.position.x + house.size.x / 2
	if on_border and not door:
		objects.append({"type": "wall", "tile": t})


func _furnish_house(house: Rect2i, objects: Array, rng: RandomNumberGenerator) -> void:
	var interior := Rect2i(house.position + Vector2i.ONE, house.size - Vector2i(2, 2))
	var used := {}
	# Garder la case devant la porte libre.
	used[Vector2i(house.position.x + house.size.x / 2, house.end.y - 2)] = true
	var furniture: Array = ["crate", "fridge"]
	for k in rng.randi_range(0, 2):
		furniture.append("crate")
	if rng.randf() < 0.4:
		furniture.append("bed")
	for type: String in furniture:
		for attempt in 10:
			var t := Vector2i(
				rng.randi_range(interior.position.x, interior.end.x - 1),
				rng.randi_range(interior.position.y, interior.end.y - 1))
			if not used.has(t):
				used[t] = true
				objects.append({"type": type, "tile": t})
				break
