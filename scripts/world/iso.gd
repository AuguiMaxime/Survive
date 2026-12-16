class_name Iso
## Conversions entre la grille du monde (cases) et l'écran isométrique.
## Une case fait 64x32 pixels à l'écran ; un chunk fait 16x16 cases.

const TILE_W := 64.0
const TILE_H := 32.0
const CHUNK_SIZE := 16


static func tile_to_world(t: Vector2) -> Vector2:
	return Vector2((t.x - t.y) * TILE_W * 0.5, (t.x + t.y) * TILE_H * 0.5)


static func world_to_tile(p: Vector2) -> Vector2:
	var a := p.x / (TILE_W * 0.5)
	var b := p.y / (TILE_H * 0.5)
	return Vector2((a + b) * 0.5, (b - a) * 0.5)


static func world_to_tilei(p: Vector2) -> Vector2i:
	var t := world_to_tile(p)
	return Vector2i(floori(t.x), floori(t.y))


## Centre (au sol) d'une case, en coordonnées monde.
static func tile_center(t: Vector2i) -> Vector2:
	return tile_to_world(Vector2(t.x + 0.5, t.y + 0.5))


static func tile_to_chunk(t: Vector2i) -> Vector2i:
	return Vector2i(floori(float(t.x) / CHUNK_SIZE), floori(float(t.y) / CHUNK_SIZE))


static func world_to_chunk(p: Vector2) -> Vector2i:
	return tile_to_chunk(world_to_tilei(p))


## Losange d'une case centré sur `center`.
static func diamond(center: Vector2, scale := 1.0) -> PackedVector2Array:
	var hw := TILE_W * 0.5 * scale
	var hh := TILE_H * 0.5 * scale
	return PackedVector2Array([
		center + Vector2(0, -hh), center + Vector2(hw, 0),
		center + Vector2(0, hh), center + Vector2(-hw, 0),
	])
