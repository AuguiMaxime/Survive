class_name EventDirector
extends Node
## Événements du monde, tirés au sort à chaque heure de jeu :
## - hordes la nuit (plus fréquentes et plus grosses au fil des jours),
## - pillards en journée,
## - inconnus qui demandent à vous suivre (souvent de faux alliés).

const DIRECTIONS := ["l'est", "le sud", "l'ouest", "le nord"]

var game: Node
var player: Player
var zombies: ZombieDirector
var chunks: ChunkManager
var spawn_parent: Node2D


func setup(game_scene: Node) -> void:
	game = game_scene
	player = game.player
	zombies = game.director
	chunks = game.chunks
	spawn_parent = game.entities
	GameTime.hour_changed.connect(_on_hour)


func _on_hour(hour: int) -> void:
	if player.is_dead or player.is_sleeping and hour != 21:
		return
	var day := GameTime.day
	if hour == 13 and day >= 2 and randf() < 0.35:
		supply_drop()
		return
	if hour == 21 and day >= 2 and randf() < minf(0.25 + 0.1 * (day - 2), 0.8):
		start_horde()
	elif hour >= 8 and hour <= 18:
		var roll := randf()
		if day >= 2 and roll < 0.06:
			spawn_bandits()
		elif roll < 0.12 and _count_faction("ally") + _count_faction("stranger") == 0:
			spawn_stranger()


## Horde : un groupe de zombies arrive d'une direction et fonce sur le joueur.
func start_horde(size: int = -1) -> Array:
	var day := GameTime.day
	if size < 0:
		size = mini(8 + day * 2, 30)
	var angle := randf() * TAU
	var horde: Array = []
	for i in size:
		var roll := randf()
		var type := "walker"
		if roll < 0.15 + 0.03 * day:
			type = "runner"
		elif roll < 0.2 + 0.04 * day and day >= 3:
			type = "tank"
		var z := zombies.spawn_around(player.global_position, type, angle)
		if z != null:
			z.hunt(player)
			horde.append(z)
	var direction: String = DIRECTIONS[int(round(angle / (PI / 2.0))) % 4]
	Events.toast.emit("Une horde arrive par %s ! (%d zombies)" % [direction, horde.size()])
	Sfx.play("horde")
	return horde


## Largage de ravitaillement : une caisse militaire tombe au loin, avec de
## bonnes affaires... et quelques zombies attirés par le bruit de l'avion.
func supply_drop() -> LootContainer:
	var angle := randf() * TAU
	for attempt in 12:
		var a := angle + randf_range(-0.4, 0.4)
		var pos := player.global_position + Vector2(cos(a), sin(a) * 0.6) * randf_range(500.0, 750.0)
		if not chunks.is_walkable(pos) or chunks.is_indoors(pos):
			continue
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var items := ItemDB.roll_loot(0.9, rng, "supply")
		while items.size() < 4:
			items.append_array(ItemDB.roll_loot(0.9, rng, "supply"))
		game.spawn_loot("supply", pos, items)
		for i in randi_range(3, 5):
			var zpos := pos + Vector2.from_angle(randf() * TAU) * randf_range(60.0, 140.0)
			if chunks.is_walkable(zpos):
				zombies.spawn_at(zpos, "runner" if randf() < 0.3 else "walker")
		var direction: String = DIRECTIONS[int(round(a / (PI / 2.0))) % 4]
		Events.toast.emit("Un avion largue du ravitaillement par %s !" % direction)
		Sfx.play("plane")
		for node: Node in get_tree().get_nodes_in_group("supply_drops"):
			if node.global_position.distance_to(pos) < 1.0:
				return node
		return null
	return null


func spawn_bandits(count: int = -1) -> Array:
	if count < 0:
		count = randi_range(2, 3)
	var group: Array = []
	var angle := randf() * TAU
	for i in count:
		var s := _spawn_survivor("hostile", angle)
		if s != null:
			group.append(s)
	if not group.is_empty():
		Events.toast.emit("Des pillards approchent !")
	return group


func spawn_stranger() -> Survivor:
	var s := _spawn_survivor("stranger", randf() * TAU)
	if s != null:
		Events.toast.emit("Quelqu'un vous fait signe au loin...")
	return s


func _spawn_survivor(faction: String, angle: float) -> Survivor:
	for attempt in 10:
		var a := angle + randf_range(-0.5, 0.5)
		var pos := player.global_position + Vector2(cos(a), sin(a) * 0.6) * randf_range(600.0, 800.0)
		if chunks.is_walkable(pos):
			var s := Survivor.new()
			s.setup(faction, player)
			s.position = pos
			spawn_parent.add_child(s)
			return s
	return null


func _count_faction(faction: String) -> int:
	var n := 0
	for s: Node in get_tree().get_nodes_in_group("survivors"):
		if s.get("faction") == faction:
			n += 1
	return n
