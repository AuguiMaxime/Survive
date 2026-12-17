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
	# En coop, chaque joueur a sa part de zombies autour de lui.
	var players := get_tree().get_nodes_in_group("players").filter(
		func(p: Node2D) -> bool: return not p.get("is_dead"))
	if players.is_empty():
		return
	var zombies := get_tree().get_nodes_in_group("zombies")
	for z: Zombie in zombies:
		if _distance_to_players(z.global_position, players) > DESPAWN_DISTANCE and not z.is_boss():
			z.queue_free()
	if zombies.size() < target_count() * players.size():
		var who: Node2D = players[randi() % players.size()]
		spawn_around(who.global_position, pick_type())
	_manage_animals()


func _distance_to_players(pos: Vector2, players: Array) -> float:
	var best := INF
	for p: Node2D in players:
		best = minf(best, pos.distance_to(p.global_position))
	return best


## Le gibier vit dehors, surtout en forêt, et se fait plus rare la nuit.
func _manage_animals() -> void:
	var animals := get_tree().get_nodes_in_group("animals")
	for a: Node2D in animals:
		if a.global_position.distance_to(player.global_position) > DESPAWN_DISTANCE:
			a.queue_free()
	var wanted := 2 if GameTime.is_night() else 5
	if animals.size() >= wanted:
		return
	for attempt in 6:
		var angle := randf() * TAU
		var pos := player.global_position + Vector2(cos(angle), sin(angle) * 0.6) * randf_range(500.0, 900.0)
		if chunks.is_walkable(pos) and not chunks.is_indoors(pos):
			spawn_animal(pos, "deer" if randf() < 0.3 else "rabbit")
			return


func spawn_animal(pos: Vector2, animal_type: String) -> Animal:
	var animal := Animal.new()
	animal.setup(animal_type)
	animal.position = pos
	spawn_parent.add_child(animal)
	return animal


## Type de zombie selon la qualité de la zone et l'heure : les bonnes zones
## sont gardées par des coureurs, des colosses et parfois un boss.
func pick_type() -> String:
	var quality := chunks.gen.zone_quality(Iso.world_to_tilei(player.global_position))
	if quality > 0.6 and not _boss_alive() and randf() < 0.02:
		Events.toast.emit("Un grondement... un Mastodonte rôde par ici.")
		return "boss"
	var weights := {
		"walker": 100.0,
		"runner": 10.0 + 50.0 * quality + (20.0 if GameTime.is_night() else 0.0),
		"tank": maxf(0.0, 60.0 * quality - 15.0),
	}
	var total := 0.0
	for w: float in weights.values():
		total += w
	var roll := randf() * total
	for id: String in weights:
		roll -= weights[id]
		if roll <= 0.0:
			return id
	return "walker"


func _boss_alive() -> bool:
	for z: Zombie in get_tree().get_nodes_in_group("zombies"):
		if z.is_boss():
			return true
	return false


func target_count() -> int:
	var base := NIGHT_COUNT if GameTime.is_night() else DAY_COUNT
	var tile := Iso.world_to_tilei(player.global_position)
	var quality := chunks.gen.zone_quality(tile)
	var town_bonus := 8 if not chunks.gen.town_at_chunk(Iso.tile_to_chunk(tile)).is_empty() else 0
	return base + int(quality * 6.0) + town_bonus


func spawn_around(center: Vector2, zombie_type := "walker", angle := -1.0) -> Zombie:
	for attempt in 8:
		var a := randf() * TAU if angle < 0.0 else angle + randf_range(-0.4, 0.4)
		var dist := randf_range(SPAWN_MIN, SPAWN_MAX)
		var pos := center + Vector2(cos(a), sin(a) * 0.6) * dist
		if chunks.is_walkable(pos) and not chunks.is_indoors(pos):
			return spawn_at(pos, zombie_type)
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
