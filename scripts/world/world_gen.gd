class_name WorldGen
extends RefCounted
## Génère le contenu d'un chunk de façon déterministe à partir de la graine.
## Mélange de fait-main (plans ASCII dans HANDMADE) et de procédural
## (forêts, routes en grille, maisons aléatoires).

enum Ground { GRASS, FOREST, ROAD, FLOOR, DIRT, SIDEWALK }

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
## V épave de voiture, P pompe à essence, U voiture qui roule (sur route),
## u pick-up qui roule (sur terre), H botte de foin.
const PLACES := {
	Vector2i(-2, 1): {
		"name": "Station-service", "quality": 0.3,
		"map": [
			"gggggggggggggggg",
			"gTggggggggggggTg",
			"gg#########ggggg",
			"gg#SS.S.SC#ggggg",
			"gg#.......#ggggg",
			"gg#F.S..S.#ggggg",
			"gg####..###ggggg",
			"pppppp..pppppppp",
			"rrrrrrrrrrrrrrrr",
			"rrPrrrPrrrPrrrrr",
			"rrrrrrrrrrrrrrrr",
			"rrrrUrrrrrrrrVrr",
			"rrrrrrrrrrrrrrrr",
			"pppppppppppppppp",
			"ggggTggggggggTgg",
			"gggggggggggggggg",
		],
	},
	Vector2i(1, 3): {
		"name": "Ferme des Peupliers", "quality": 0.2,
		"map": [
			"TgTgTgTgTgTgTgTg",
			"gggggggggggggggg",
			"g#######gddddddg",
			"g#B...F#gddddddg",
			"g#.....#gddddddg",
			"g#C....#gddddddg",
			"g###..##gddddddg",
			"gggddddddddddddg",
			"gggdgggggggggggg",
			"g##########ggggg",
			"g#HH...HH.#ggggg",
			"g#H......C#gdudg",
			"g#H...C...#gdddg",
			"g####..####ggggg",
			"gggggddgggggggTg",
			"TgggggddggggTggg",
		],
	},
	Vector2i(-4, -6): {
		"name": "Prison de Valmont", "quality": 0.85,
		"map": [
			"#.#.#.#.#.#.#..#",
			"#..............#",
			"#.#B#B#B#B#B#..#",
			"#.#.#.#.#.#.#..#",
			"#.#.#.#.#.#.#..#",
			"#..............#",
			"#.###.######.L.#",
			"#.#L#.#MM..#.L.#",
			"#.#.#.#....#...#",
			"#.....##..##...#",
			"#..............#",
			"#dddddddddddddd#",
			"#ddddddCddddddd#",
			"#dddddddddddddd#",
			"#ddddVdddddCddd#",
			"#######dd#######",
		],
	},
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
			"#.#.#.#.#.#.#..#",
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

## Camps de survivants (palissade en bois). Légende en plus : W tente, O feu,
## N habitant, R marchand, X pillard.
const CAMP_MAPS := {
	"friendly": [
		"gggTggggggggTggg",
		"gg############gg",
		"gg#WddddddddW#gg",
		"gg#ddNddddNdd#gg",
		"gg#dddddddddd#gg",
		"gg#WddOddddRd#gg",
		"gg#ddNddddCdd#gg",
		"gg#dddddddddd#gg",
		"gg#WddddddddW#gg",
		"gg#####dd#####gg",
		"gggggggddggggggg",
		"gggggggddggggggg",
		"ggTggggddggggTgg",
		"gggggggddggggggg",
		"gTggggggggggggTg",
		"gggggggggggggggg",
	],
	"bandit": [
		"gggggggggTgggggg",
		"gg##.#####.###gg",
		"gg#WddddddddW#gg",
		"gg#ddXddddXdd#gg",
		"gg.dddCddCddd.gg",
		"gg#WddOddddXd#gg",
		"gg#ddCddddCdd#gg",
		"gg#ddddXdddCd#gg",
		"gg#WddddddddW#gg",
		"gg#####dd#####gg",
		"gggggggddggggggg",
		"gggggggddggggggg",
		"ggTggggddggggTgg",
		"gggggggddggggggg",
		"gTggggggggggggTg",
		"gggggggggggggggg",
	],
}
const CAMP_NAMES := ["Camp de l'Espoir", "Refuge du Lac", "Camp des Saules", "Fort Bellevue", "Abri du Moulin", "Camp de la Clairière"]
const BANDIT_CAMP_NAMES := ["Repaire des Corbeaux", "Camp des Écorcheurs", "Nid des Vautours", "Planque des Loups"]
const FIRST_CAMP := Vector2i(-3, -2)

## Villes procédurales : une ville possible par carré de TOWN_CELL x TOWN_CELL chunks.
const TOWN_CELL := 8
const TOWN_NAMES := [
	"Saint-Aubin", "Montclair", "Valbonne", "Les Ormes", "Beaulieu", "Rochefort",
	"Clairval", "Fontaine-sur-Loire", "Marsac", "Villeneuve", "Pierrelatte", "Bois-Joli",
	"Sainte-Croix", "Hautecombe", "Le Verger", "Brumont",
]
## Lots de ville : type -> poids.
const LOT_WEIGHTS := {
	"house": 30, "shop": 18, "apartment": 14, "pharmacy": 8, "police": 5,
	"garage": 8, "park": 10, "parking": 7,
}

var world_seed: int
var _towns := {}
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
	var chunk := Iso.tile_to_chunk(tile)
	var place: Dictionary = PLACES.get(chunk, {})
	if not place.is_empty():
		return place["quality"]
	var dist_in_chunks := Vector2(tile).length() / float(Iso.CHUNK_SIZE)
	var q := dist_in_chunks / 14.0 + _danger.get_noise_2d(tile.x, tile.y) * 0.35
	if not town_at_chunk(chunk).is_empty():
		q += 0.15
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
	var camp := camp_at_chunk(coord)
	if handmade.is_empty() and not camp.is_empty():
		handmade = CAMP_MAPS[camp["kind"]]
	elif handmade.is_empty() and not town_at_chunk(coord).is_empty():
		handmade = _town_map(rng)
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
		if o["type"] in ["wall", "crate", "fridge", "car", "tree", "bed", "medical", "locker", "shelf", "pump", "hay", "tent"]:
			blocked[o["tile"]] = o["id"]

	return {
		"coord": coord,
		"ground": ground,
		"objects": objects,
		"blocked": blocked,
		"quality": zone_quality(origin + Vector2i(size / 2, size / 2)),
		"town": not town_at_chunk(coord).is_empty() and not PLACES.has(coord) and camp.is_empty(),
		"camp": camp.get("kind", ""),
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
		"P":
			ground[i] = Ground.ROAD
			objects.append({"type": "pump", "tile": t})
		"U":
			ground[i] = Ground.ROAD
			objects.append({"type": "vehicle", "tile": t, "model": "car"})
		"u":
			ground[i] = Ground.DIRT
			objects.append({"type": "vehicle", "tile": t, "model": "pickup"})
		"H":
			ground[i] = Ground.FLOOR
			objects.append({"type": "hay", "tile": t})
		"W":
			ground[i] = Ground.DIRT
			objects.append({"type": "tent", "tile": t})
		"O":
			ground[i] = Ground.DIRT
			objects.append({"type": "fire", "tile": t})
		"N", "R", "X":
			ground[i] = Ground.DIRT
			objects.append({"type": "npc", "tile": t, "role": {"N": "camp", "R": "trader", "X": "hostile"}[ch]})
		"T":
			ground[i] = Ground.GRASS
			objects.append({"type": "tree", "tile": t})
		"d":
			ground[i] = Ground.DIRT
		"r":
			ground[i] = Ground.ROAD
		"p":
			ground[i] = Ground.SIDEWALK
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


# --- Villes -------------------------------------------------------------------

## La ville qui couvre ce chunk : {name, center, radius}, ou {} hors ville.
## Camp de survivants (ou de pillards) sur ce chunk : {kind, name} ou {}.
## Un camp ami est toujours près du départ ; ailleurs, environ 1 chunk sur 30
## de campagne, loin du départ.
func camp_at_chunk(chunk: Vector2i) -> Dictionary:
	if chunk == FIRST_CAMP:
		return {"kind": "friendly", "name": CAMP_NAMES[0]}
	if HANDMADE.has(chunk) or PLACES.has(chunk) or maxi(absi(chunk.x), absi(chunk.y)) < 4:
		return {}
	var h := absi(hash(Vector3i(chunk.x, chunk.y, world_seed + 555)))
	if h % 30 != 0 or not town_at_chunk(chunk).is_empty():
		return {}
	if (h / 30) % 3 == 0:
		return {"kind": "bandit", "name": BANDIT_CAMP_NAMES[(h / 90) % BANDIT_CAMP_NAMES.size()]}
	return {"kind": "friendly", "name": CAMP_NAMES[1 + (h / 90) % (CAMP_NAMES.size() - 1)]}


func town_at_chunk(chunk: Vector2i) -> Dictionary:
	var cell := Vector2i(floori(float(chunk.x) / TOWN_CELL), floori(float(chunk.y) / TOWN_CELL))
	# Une ville peut déborder sur les carrés voisins.
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var town := _town_for_cell(cell + Vector2i(dx, dy))
			if town.is_empty() or HANDMADE.has(chunk):
				continue
			var d: Vector2i = chunk - town["center"]
			if maxi(absi(d.x), absi(d.y)) <= int(town["radius"]):
				return town
	return {}


func _town_for_cell(cell: Vector2i) -> Dictionary:
	if _towns.has(cell):
		return _towns[cell]
	var town := {}
	if cell == Vector2i.ZERO:
		# La ville du départ, autour du supermarché et de l'hôpital.
		town = {"name": "Saint-Aubin", "center": Vector2i(3, -1), "radius": 2}
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector3i(cell.x, cell.y, world_seed + 4242))
		if rng.randf() < 0.55:
			town = {
				"name": TOWN_NAMES[rng.randi_range(1, TOWN_NAMES.size() - 1)],
				"center": cell * TOWN_CELL + Vector2i(rng.randi_range(2, 5), rng.randi_range(2, 5)),
				"radius": rng.randi_range(1, 3),
			}
	_towns[cell] = town
	return town


## Plan ASCII d'un pâté de maisons : rues au nord et à l'ouest, trottoirs,
## et quatre lots de 6x6 (maison, magasin, immeuble, pharmacie, commissariat,
## garage, parc ou parking).
func _town_map(rng: RandomNumberGenerator) -> Array:
	var size := Iso.CHUNK_SIZE
	var grid: Array = []
	for y in size:
		var row: Array = []
		for x in size:
			if x < 2 or y < 2:
				row.append("r")
			else:
				row.append("p")
		grid.append(row)
	for lot_y in [3, 10]:
		for lot_x in [3, 10]:
			_fill_lot(grid, Vector2i(lot_x, lot_y), _pick_lot(rng), rng)
	var rows: Array = []
	for row: Array in grid:
		rows.append("".join(row))
	return rows


func _pick_lot(rng: RandomNumberGenerator) -> String:
	var total := 0
	for k: String in LOT_WEIGHTS:
		total += int(LOT_WEIGHTS[k])
	var roll := rng.randi_range(0, total - 1)
	for k: String in LOT_WEIGHTS:
		roll -= int(LOT_WEIGHTS[k])
		if roll < 0:
			return k
	return "house"


func _fill_lot(grid: Array, at: Vector2i, kind: String, rng: RandomNumberGenerator) -> void:
	var lot := 6
	match kind:
		"park":
			for y in lot:
				for x in lot:
					grid[at.y + y][at.x + x] = "T" if rng.randf() < 0.2 else "g"
			return
		"parking":
			for y in lot:
				for x in lot:
					grid[at.y + y][at.x + x] = "V" if rng.randf() < 0.15 else "r"
			return
	# Bâtiment : murs, plancher, porte au milieu du mur nord (côté trottoir).
	for y in lot:
		for x in lot:
			var border := x == 0 or y == 0 or x == lot - 1 or y == lot - 1
			grid[at.y + y][at.x + x] = "#" if border else "."
	var door_x := at.x + rng.randi_range(2, 3)
	grid[at.y][door_x] = "."
	var furniture: Array = []
	match kind:
		"house":
			furniture = ["B", "F", "C"]
		"shop":
			furniture = ["S", "S", "S", "S", "C"]
		"apartment":
			furniture = ["B", "B", "F", "C", "C"]
		"pharmacy":
			furniture = ["M", "M", "M", "C"]
		"police":
			furniture = ["L", "L", "C"]
		"garage":
			furniture = ["C", "C", "C"]
	var free: Array = []
	for y in range(1, lot - 1):
		for x in range(1, lot - 1):
			var t := at + Vector2i(x, y)
			if not (t.x == door_x and t.y == at.y + 1):
				free.append(t)
	for item: String in furniture:
		if free.is_empty():
			break
		var t: Vector2i = free.pop_at(rng.randi_range(0, free.size() - 1))
		grid[t.y][t.x] = item
