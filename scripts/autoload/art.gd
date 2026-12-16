extends Node
## Textures générées par le code au lancement (pas de fichiers image) :
## cases de sol, faces de murs, arbres. Remplaçables plus tard par de vraies
## images : il suffira de charger des PNG ici à la place.

const TILE_TEX_SIZE := Vector2i(66, 34)
const VARIANTS := 4

## ground[type][variant] -> Texture2D
var ground: Array = []
## Faces de murs par matériau : "stone", "wood", "metal", "brick"
var wall_faces := {}
var trees: Array[Texture2D] = []
var vignette: Texture2D

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 2024
	_noise.seed = 77
	_noise.frequency = 0.12
	_noise.fractal_octaves = 3
	for type in 6:
		var variants: Array = []
		for v in VARIANTS:
			variants.append(_make_ground(type, v))
		ground.append(variants)
	wall_faces["stone"] = _make_wall_face(Color(0.56, 0.53, 0.49), "bricks")
	wall_faces["brick"] = _make_wall_face(Color(0.55, 0.30, 0.24), "bricks")
	wall_faces["wood"] = _make_wall_face(Color(0.55, 0.40, 0.25), "planks")
	wall_faces["metal"] = _make_wall_face(Color(0.50, 0.53, 0.58), "panels")
	for i in 3:
		trees.append(_make_tree(i))
	vignette = _make_vignette()


func ground_texture(type: int, tile: Vector2i) -> Texture2D:
	var variants: Array = ground[type]
	return variants[absi(hash(tile)) % VARIANTS]


# --- Sol ----------------------------------------------------------------------

func _inside_diamond(x: float, y: float) -> bool:
	var cx := TILE_TEX_SIZE.x * 0.5
	var cy := TILE_TEX_SIZE.y * 0.5
	return absf(x + 0.5 - cx) / cx + absf(y + 0.5 - cy) / cy <= 1.0


func _make_ground(type: int, variant: int) -> Texture2D:
	var img := Image.create(TILE_TEX_SIZE.x, TILE_TEX_SIZE.y, false, Image.FORMAT_RGBA8)
	var base: Color = ChunkGround.COLORS[type]
	var offset := Vector2(variant * 97.0, variant * 53.0)
	for y in TILE_TEX_SIZE.y:
		for x in TILE_TEX_SIZE.x:
			if not _inside_diamond(x, y):
				continue
			var n := _noise.get_noise_2d(x + offset.x, y * 2.0 + offset.y)
			var c := base.lightened(n * 0.12) if n > 0.0 else base.darkened(-n * 0.15)
			# Repère iso : u, v le long des deux axes de la case.
			var u := (x / 32.0 + y / 16.0) * 0.5
			var v := (y / 16.0 - x / 32.0) * 0.5 + 1.0
			match type:
				WorldGen.Ground.FLOOR:
					var plank := fmod(u * 4.0, 1.0)
					if plank < 0.08:
						c = c.darkened(0.3)
					c = c.lightened(sin(v * 40.0 + u * 3.0) * 0.03)
				WorldGen.Ground.SIDEWALK:
					if fmod(u * 2.0, 1.0) < 0.05 or fmod(v * 2.0, 1.0) < 0.05:
						c = c.darkened(0.18)
				WorldGen.Ground.ROAD:
					if _rng.randf() < 0.02:
						c = c.lightened(0.1)
			img.set_pixel(x, y, c)
	# Détails : brins d'herbe, feuilles, cailloux, fissures.
	for i in 14:
		var px := _rng.randi_range(6, TILE_TEX_SIZE.x - 7)
		var py := _rng.randi_range(4, TILE_TEX_SIZE.y - 5)
		if not _inside_diamond(px, py) or not _inside_diamond(px, py - 3):
			continue
		match type:
			WorldGen.Ground.GRASS, WorldGen.Ground.FOREST:
				var blade := base.lightened(0.18) if i % 2 == 0 else base.darkened(0.25)
				img.set_pixel(px, py, blade)
				img.set_pixel(px, py - 1, blade)
				img.set_pixel(px + (1 if i % 3 == 0 else -1), py - 2, blade)
				if type == WorldGen.Ground.GRASS and i == 0 and variant == 2:
					img.set_pixel(px, py - 3, Color(0.95, 0.85, 0.3))
				if type == WorldGen.Ground.FOREST and i % 4 == 0:
					img.set_pixel(px, py, Color(0.45, 0.32, 0.15))
					img.set_pixel(px + 1, py, Color(0.45, 0.32, 0.15))
			WorldGen.Ground.DIRT:
				img.set_pixel(px, py, base.lightened(0.2))
				img.set_pixel(px + 1, py, base.darkened(0.2))
			WorldGen.Ground.ROAD:
				if i < 3 and variant == 1:
					for k in 6:
						if _inside_diamond(px + k, py + k / 2):
							img.set_pixel(px + k, py + k / 2, base.darkened(0.35))
	return ImageTexture.create_from_image(img)


# --- Murs ---------------------------------------------------------------------

func _make_wall_face(base: Color, pattern: String) -> Texture2D:
	var w := 32
	var h := 48
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var n := _noise.get_noise_2d(x * 2.0 + base.r * 100.0, y * 2.0)
			var c := base.lightened(n * 0.1)
			match pattern:
				"bricks":
					var row := y / 6
					var shift := 0 if row % 2 == 0 else 5
					if y % 6 == 0 or (x + shift) % 10 == 0:
						c = c.darkened(0.3)
				"planks":
					if x % 8 == 0:
						c = c.darkened(0.35)
					c = c.lightened(sin(y * 0.9 + x) * 0.03)
					if (x % 8 == 3) and (y % 16 == 4):
						c = Color(0.25, 0.25, 0.25)
				"panels":
					if y % 16 == 0 or x % 16 == 0:
						c = c.darkened(0.3)
					if (x % 16 == 3 or x % 16 == 12) and (y % 16 == 3 or y % 16 == 12):
						c = c.lightened(0.3)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## Dessine un bloc isométrique texturé (murs, meubles) sur `canvas`.
func draw_block(canvas: CanvasItem, color: Color, scale: float, height: float, material := "stone", tint := Color.WHITE) -> void:
	var hw := Iso.TILE_W * 0.5 * scale
	var hh := Iso.TILE_H * 0.5 * scale
	var up := Vector2(0, -height)
	var left := Vector2(-hw, 0)
	var right := Vector2(hw, 0)
	var bottom := Vector2(0, hh)
	var tex: Texture2D = wall_faces.get(material)
	var v1 := height / 48.0
	var uvs := PackedVector2Array([Vector2(0, v1), Vector2(scale, v1), Vector2(scale, 0), Vector2(0, 0)])
	canvas.draw_colored_polygon(PackedVector2Array([left, bottom, bottom + up, left + up]), Color(0.78, 0.78, 0.8) * tint, uvs, tex)
	canvas.draw_colored_polygon(PackedVector2Array([bottom, right, right + up, bottom + up]), Color(0.58, 0.58, 0.62) * tint, uvs, tex)
	canvas.draw_colored_polygon(Iso.diamond(up, scale), color.lightened(0.08) * tint)
	# Arêtes
	var edge := Color(0, 0, 0, 0.35)
	canvas.draw_polyline(PackedVector2Array([left + up, bottom + up, right + up]), edge, 1.0)
	canvas.draw_line(bottom, bottom + up, edge, 1.0)
	canvas.draw_polyline(PackedVector2Array([left, bottom, right]), Color(0, 0, 0, 0.25), 1.0)


# --- Arbres -------------------------------------------------------------------

func _make_tree(kind: int) -> Texture2D:
	var w := 80
	var h := 110
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	# Tronc
	for y in range(62, h - 4):
		for x in range(36, 45):
			var shade := 0.85 if x < 39 else (1.15 if x > 42 else 1.0)
			img.set_pixel(x, y, Color(0.36, 0.25, 0.15) * shade)
	# Feuillage : boules éclairées par le haut-gauche.
	var leaf: Color = [Color(0.18, 0.38, 0.18), Color(0.22, 0.42, 0.16), Color(0.16, 0.33, 0.2)][kind]
	var blobs := []
	for i in 9:
		blobs.append(Vector3(_rng.randf_range(18, 62), _rng.randf_range(16, 64), _rng.randf_range(12, 20)))
	if kind == 2:
		# Sapin : triangles empilés.
		blobs.clear()
		for i in 5:
			blobs.append(Vector3(40, 18 + i * 10, 8 + i * 4))
	for y in h:
		for x in w:
			var best := -1.0
			for b: Vector3 in blobs:
				var d := Vector2(x - b.x, (y - b.y) * 1.1).length() / b.z
				if d < 1.0:
					var light := clampf(1.0 - Vector2(x - (b.x - b.z * 0.4), y - (b.y - b.z * 0.4)).length() / (b.z * 1.6), 0.0, 1.0)
					best = maxf(best, light)
			if best >= 0.0:
				var n := _noise.get_noise_2d(x * 3.0, y * 3.0)
				var c := leaf.darkened(0.35).lerp(leaf.lightened(0.25), best).lightened(n * 0.12)
				img.set_pixel(x, y, c)
	# Contour sombre
	var outline := img.duplicate()
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			if img.get_pixel(x, y).a == 0.0:
				for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if img.get_pixel(x + o.x, y + o.y).a > 0.0:
						outline.set_pixel(x, y, Color(0.05, 0.1, 0.05, 0.8))
						break
	return ImageTexture.create_from_image(outline)


func _make_vignette() -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0))
	gradient.set_color(1, Color(0, 0, 0, 0.45))
	gradient.add_point(0.6, Color(0, 0, 0, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.05, 0.5)
	tex.width = 256
	tex.height = 256
	return tex
