class_name ZombieDirector
extends Node
## Fait apparaître des zombies hors de l'écran autour du joueur et retire les
## trop lointains. Plus nombreux la nuit et dans les zones dangereuses.
## C'est aussi ici que viendront les hordes et les événements.

const SPAWN_MIN := 750.0
const SPAWN_MAX := 1100.0
const DESPAWN_DISTANCE := 1800.0
const DAY_COUNT := 5
const NIGHT_COUNT := 14

var player: Player
var chunks: ChunkManager
var spawn_parent: Node2D
var enabled := true

var _timer := 0.0


func setup(p: Player, chunk_manager: ChunkManager, parent: Node2D) -> void:
	player = p
	chunks = chunk_manager
	spawn_parent = parent


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or not enabled or player == null or player.is_dead:
		return
	_timer = 1.5
	var zombies := get_tree().get_nodes_in_group("zombies")
	for z: Node2D in zombies:
		if z.global_position.distance_to(player.global_position) > DESPAWN_DISTANCE:
			z.queue_free()
	if zombies.size() < target_count():
		spawn_around(player.global_position)


func target_count() -> int:
	var base := NIGHT_COUNT if GameTime.is_night() else DAY_COUNT
	var quality := chunks.gen.zone_quality(Iso.world_to_tilei(player.global_position))
	return base + int(quality * 6.0)


func spawn_around(center: Vector2) -> Zombie:
	for attempt in 8:
		var angle := randf() * TAU
		var dist := randf_range(SPAWN_MIN, SPAWN_MAX)
		var pos := center + Vector2(cos(angle), sin(angle) * 0.6) * dist
		if chunks.is_walkable(pos) and not chunks.is_indoors(pos):
			return spawn_at(pos)
	return null


func spawn_at(pos: Vector2, zombie_type := "walker") -> Zombie:
	var z := Zombie.new()
	z.setup(zombie_type)
	z.position = pos
	spawn_parent.add_child(z)
	return z


## Retire les zombies proches d'un point (réapparition équitable).
func clear_near(pos: Vector2, radius: float) -> void:
	for z: Node2D in get_tree().get_nodes_in_group("zombies"):
		if z.global_position.distance_to(pos) < radius:
			z.queue_free()
