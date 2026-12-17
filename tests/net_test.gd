extends Node
## Test du coop : deux instances sans écran sur la même machine.
##   godot --headless --path . res://tests/net_test.tscn -- host &
##   godot --headless --path . res://tests/net_test.tscn -- client
## Code de sortie 0 = tout va bien (pour chacune des deux).

const PORT := 24999
const TIMEOUT := 40.0

var main: Node2D
var failures := 0


func _ready() -> void:
	var is_host := "host" in OS.get_cmdline_user_args()
	SaveManager.save_path = "user://saves/test_net_%s.json" % ("host" if is_host else "client")
	SaveManager.delete_save()
	Net.auto_start_game = false
	if is_host:
		await _run_host()
	else:
		await _run_client()
	print("NET TEST %s: %s (%d échec(s))" % ["HOST" if is_host else "CLIENT", "OK" if failures == 0 else "ÉCHEC", failures])
	Net.leave()
	await seconds(0.5)
	get_tree().quit(1 if failures > 0 else 0)


func check(cond: bool, label: String) -> void:
	print(("  [ok]   " if cond else "  [FAIL] ") + label)
	if not cond:
		failures += 1


func seconds(t: float) -> void:
	await get_tree().create_timer(t).timeout


## Attend qu'une condition soit vraie (ou le délai écoulé).
func wait_for(cond: Callable, limit: float = TIMEOUT) -> bool:
	var t := 0.0
	while t < limit:
		if cond.call():
			return true
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	return false


func _run_host() -> void:
	SaveManager.new_game(777)
	main = load("res://scenes/game.tscn").instantiate()
	add_child(main)
	main.director.enabled = false
	check(Net.host(PORT) == OK, "partie ouverte")
	var ok := await wait_for(func() -> bool: return get_tree().get_nodes_in_group("players").size() == 2)
	check(ok, "le client apparaît chez l'hôte")
	if not ok:
		return
	var remote: Player
	for p: Player in get_tree().get_nodes_in_group("players"):
		if p.remote_peer != 0:
			remote = p
	await seconds(1.0)
	# Un zombie de l'hôte attaque le client.
	var z: Zombie = main.director.spawn_at(remote.global_position + Vector2(18, 0), "walker")
	z.hunt(remote)
	var zid := z.get_instance_id()
	ok = await wait_for(func() -> bool: return not is_instance_id_valid(zid))
	check(ok, "le client tue le zombie de l'hôte")
	ok = await wait_for(func() -> bool: return not WorldState.structure_at(Vector2i(3, 10)).is_empty())
	check(ok, "mur posé par le client reçu")
	ok = await wait_for(func() -> bool: return WorldState.removed_objects.size() > 0)
	check(ok, "arbre coupé par le client reçu")
	ok = await wait_for(func() -> bool: return Net.player_count() == 1)
	check(ok, "le client se déconnecte proprement")


func _run_client() -> void:
	await seconds(1.0)
	var joined := [false]
	Net.joined.connect(func() -> void: joined[0] = true)
	check(Net.join("127.0.0.1", PORT) == OK, "connexion lancée")
	check(await wait_for(func() -> bool: return joined[0], 15.0), "monde reçu de l'hôte")
	check(WorldState.world_seed == 777, "même graine que l'hôte")
	main = load("res://scenes/game.tscn").instantiate()
	add_child(main)
	var player: Player = main.player
	check(not main.director.enabled, "pas de zombies générés chez le client")
	check(await wait_for(func() -> bool: return get_tree().get_nodes_in_group("players").size() == 2, 10.0), "l'hôte est visible")
	check(await wait_for(func() -> bool: return player.stats.health < 100.0, 15.0), "le zombie de l'hôte blesse le client")
	await wait_for(func() -> bool: return not get_tree().get_nodes_in_group("zombies").is_empty(), 5.0)
	var puppets := get_tree().get_nodes_in_group("zombies")
	check(puppets.size() >= 1 and puppets.all(func(n: Node) -> bool: return n.puppet), "zombie de l'hôte affiché chez le client (%d)" % puppets.size())
	if puppets.size() > 0:
		var z: Zombie = puppets[0]
		var zid := z.get_instance_id()
		var xp_before := Progression.xp + Progression.level * 1000
		z.take_hit(1000.0, player)
		check(await wait_for(func() -> bool: return not is_instance_id_valid(zid), 5.0), "zombie tué via l'hôte")
		check(await wait_for(func() -> bool: return Progression.xp + Progression.level * 1000 > xp_before, 5.0), "XP du kill reçue")
	main.chunks.place_structure("wood_wall", Vector2i(3, 10))
	for tree: Node in get_tree().get_nodes_in_group("damageable"):
		if tree is TreeObject:
			for i in TreeObject.CHOPS:
				tree.take_hit(1.0, player)
			break
	await seconds(1.5)
