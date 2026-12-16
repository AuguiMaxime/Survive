extends Node
## Test de fumée : lance le jeu sans écran et vérifie les systèmes principaux.
## Lancer : godot --headless --path . res://tests/smoke_test.tscn
## Code de sortie 0 = tout va bien.

var main: Node2D
var failures := 0
var _opened_container: Node = null


func _ready() -> void:
	# Ne jamais toucher à la vraie sauvegarde du joueur.
	SaveManager.save_path = "user://saves/test_smoke.json"
	SaveManager.delete_save()
	SaveManager.new_game(4242)
	main = load("res://scenes/game.tscn").instantiate()
	add_child(main)
	Events.container_opened.connect(func(c: Node, _p: Node) -> void: _opened_container = c)
	await _run()
	print("SMOKE TEST: %s (%d échec(s))" % ["OK" if failures == 0 else "ÉCHEC", failures])
	get_tree().quit(1 if failures > 0 else 0)


func check(cond: bool, label: String) -> void:
	print(("  [ok]   " if cond else "  [FAIL] ") + label)
	if not cond:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _run() -> void:
	var player: Player = main.player
	main.director.enabled = false
	await frames(30)

	print("Monde")
	check(main.chunks.loaded_count() >= 9, "chunks chargés autour du joueur (%d)" % main.chunks.loaded_count())
	check(WorldState.beds.size() >= 1, "lit de départ enregistré")
	check(main.chunks.is_indoors(player.global_position), "le joueur démarre dans la maison")
	var gen := WorldGen.new(WorldState.world_seed)
	check(gen.generate_chunk(Vector2i(5, -3)).hash() == gen.generate_chunk(Vector2i(5, -3)).hash(), "génération déterministe")

	print("Tap + fouille")
	var crate: LootContainer = null
	for node in get_tree().get_nodes_in_group("interactable"):
		if node is LootContainer and node.kind == "crate" and node.global_position.distance_to(player.global_position) < 400.0:
			crate = node
	check(crate != null, "caisse dans la maison de départ")
	var screen_pos: Vector2 = get_viewport().get_canvas_transform() * crate.global_position
	main.on_world_tap(screen_pos)
	check(player.interact_target == crate, "tap sur la caisse = cible d'interaction")
	await frames(240)
	check(_opened_container == crate, "le joueur marche jusqu'à la caisse et l'ouvre")
	crate.inventory.add_item("water", 2)
	var water_slot := -1
	for i in crate.inventory.size():
		var s: Variant = crate.inventory.get_slot(i)
		if s != null and s["id"] == "water":
			water_slot = i
	var moved := crate.inventory.move_slot_to(water_slot, player.inventory)
	check(moved and player.inventory.count_of("water") >= 1, "transfert caisse -> sac")
	main.hud.inventory_panel.close_panel()

	print("Survie")
	player.stats.thirst = 20.0
	var idx := _find_slot(player, "water")
	player.use_slot(idx)
	check(player.stats.thirst >= 59.0, "boire de l'eau remonte la soif")
	var hunger_before := player.stats.hunger
	GameTime.time_scale = 60.0
	await frames(60)
	GameTime.time_scale = 1.0
	check(player.stats.hunger < hunger_before, "la faim baisse avec le temps")

	print("Combat")
	player.inventory.add_item("knife")
	player.use_slot(_find_slot(player, "knife"))
	check(player.get_weapon()["name"] == "Couteau", "couteau équipé")
	var xp_before := Progression.xp + Progression.level * 1000
	var z: Zombie = main.director.spawn_at(player.global_position + Vector2(40, 0))
	await frames(2)
	for i in 30:
		player.try_attack()
		await frames(30)
		if not is_instance_valid(z):
			break
	check(not is_instance_valid(z), "zombie tué au couteau")
	check(Progression.xp + Progression.level * 1000 > xp_before, "XP gagnée")
	var slot: Dictionary = player.inventory.get_slot(player.equipped_index)
	check(int(slot["durability"]) < 60, "le couteau s'use")
	var hp_before := player.stats.health
	z = main.director.spawn_at(player.global_position + Vector2(30, 0))
	await frames(90)
	check(player.stats.health < hp_before, "le zombie poursuit et blesse le joueur")
	z.queue_free()
	await frames(2)

	print("Bois")
	var tree: TreeObject = null
	for node in get_tree().get_nodes_in_group("damageable"):
		if node is TreeObject:
			tree = node
			break
	var tree_id := tree.object_id
	for i in 3:
		tree.take_hit(1.0, player)
	await frames(2)
	check(player.inventory.count_of("wood") == 3, "3 bois récoltés")
	check(WorldState.is_removed(tree_id), "arbre coupé mémorisé dans WorldState")

	print("Jour / nuit")
	GameTime.minutes = 23.0 * 60.0
	await frames(2)
	check(GameTime.is_night() and GameTime.daylight() == 0.0, "il fait nuit à 23h")
	var night_count: int = main.director.target_count()
	GameTime.minutes = 12.0 * 60.0
	check(night_count > main.director.target_count(), "plus de zombies la nuit")

	print("Mort et réapparition")
	var bed_pos: Vector2 = WorldState.nearest_bed(player.global_position)
	player.global_position += Vector2(300, 150)
	await frames(5)
	player.stats.damage(1000.0)
	await frames(5)
	check(player.is_dead, "le joueur est mort")
	check(player.inventory.is_empty(), "inventaire perdu")
	var corpse_found := false
	for node in get_tree().get_nodes_in_group("interactable"):
		if node is LootContainer and node.kind == "corpse":
			corpse_found = not node.inventory.is_empty()
	check(corpse_found, "les affaires sont sur le cadavre")
	await get_tree().create_timer(3.5).timeout
	check(not player.is_dead, "réapparition")
	check(player.global_position.distance_to(bed_pos) < 1.0, "réapparition au lit")
	check(player.stats.health == 100.0, "santé restaurée")

	print("Streaming de la carte")
	player.global_position += Iso.tile_to_world(Vector2(80, 0))
	await frames(120)
	var center := Iso.world_to_chunk(player.global_position)
	check(main.chunks.get_chunk_at_tile(center * Iso.CHUNK_SIZE) != null, "chunks chargés à la nouvelle position")
	check(main.chunks.get_chunk_at_tile(Vector2i.ZERO) == null, "chunk de départ déchargé")
	check(main.chunks.loaded_count() <= 49, "nombre de chunks en mémoire borné (%d)" % main.chunks.loaded_count())

	print("Zombies")
	main.director.enabled = true
	main.director._timer = 0.0
	await frames(5)
	check(get_tree().get_nodes_in_group("zombies").size() >= 1, "le directeur fait apparaître des zombies")

	print("Pause")
	main.hud.toggle_pause_menu()
	check(get_tree().paused, "le menu pause met le jeu en pause")
	main.hud.toggle_pause_menu()
	check(not get_tree().paused, "reprendre relance le jeu")

	print("Sauvegarde")
	check(WorldState.world_seed == 4242, "nouvelle partie avec la graine demandée")
	player.inventory.add_item("bat")
	player.stats.hunger = 42.0
	GameTime.day = 3
	var saved_pos := player.global_position
	var removed_count := WorldState.removed_objects.size()
	var corpse_count := WorldState.corpses.size()
	check(SaveManager.save_game(), "sauvegarde écrite")
	check(SaveManager.has_save(), "fichier de sauvegarde présent")
	check(SaveManager.save_summary().get("day") == 3, "résumé pour le menu (jour 3)")
	main.queue_free()
	await frames(2)
	SaveManager.new_game(1)
	check(WorldState.removed_objects.is_empty() and GameTime.day == 1, "nouvelle partie = monde vierge")
	check(SaveManager.load_game(), "chargement")
	main = load("res://scenes/game.tscn").instantiate()
	add_child(main)
	await frames(10)
	player = main.player
	check(WorldState.world_seed == 4242, "graine restaurée")
	check(GameTime.day == 3, "jour restauré")
	check(player.global_position.distance_to(saved_pos) < 1.0, "position du joueur restaurée")
	check(absf(player.stats.hunger - 42.0) < 0.5, "jauges restaurées")
	check(player.inventory.count_of("bat") == 1 and player.inventory.count_of("wood") == 0, "inventaire restauré")
	check(WorldState.removed_objects.size() == removed_count, "arbres coupés restaurés")
	var corpses := 0
	for node in get_tree().get_nodes_in_group("interactable"):
		if node is LootContainer and node.kind == "corpse":
			corpses += 1
	check(corpse_count == 1 and corpses == 1, "cadavre restauré avec le monde")
	SaveManager.delete_save()


func _find_slot(player: Player, id: String) -> int:
	for i in player.inventory.size():
		var s: Variant = player.inventory.get_slot(i)
		if s != null and s["id"] == id:
			return i
	return -1
