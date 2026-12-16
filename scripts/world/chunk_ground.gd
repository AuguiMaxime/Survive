class_name ChunkGround
extends Node2D
## Dessine le sol d'un chunk (un losange par case). Le dessin est mis en cache
## par Godot : il ne coûte quelque chose qu'à la création du chunk.

const COLORS := [
	Color(0.29, 0.40, 0.21),  # GRASS
	Color(0.19, 0.30, 0.16),  # FOREST
	Color(0.27, 0.27, 0.29),  # ROAD
	Color(0.45, 0.35, 0.24),  # FLOOR
	Color(0.42, 0.34, 0.23),  # DIRT
	Color(0.46, 0.46, 0.44),  # SIDEWALK
]

var coord: Vector2i
var ground: PackedByteArray


func setup(chunk_coord: Vector2i, ground_data: PackedByteArray) -> void:
	coord = chunk_coord
	ground = ground_data
	z_index = -10


func _draw() -> void:
	var size := Iso.CHUNK_SIZE
	var origin := coord * size
	var half := Vector2(Art.TILE_TEX_SIZE) * 0.5
	for ly in size:
		for lx in size:
			var t := origin + Vector2i(lx, ly)
			var type := ground[ly * size + lx]
			draw_texture(Art.ground_texture(type, t), Iso.tile_center(t) - half)


