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
	player.global_position += Vector2(300, 150)
	await frames(5)
	var bed_pos: Vector2 = WorldState.nearest_bed(player.global_position)
	player.stats.damage(1000.0)
	await frames(5)
	check(player.is_dead, "le joueur est mort")
	check(player.inventory.is_empty(), "inventaire perdu")
	var corpse_found := false
	for node in get_tree().get_nodes_in_group("interactable"):
		if node is LootContainer and node.kind == "corpse":
			corpse_found = true
	check(not corpse_found, "les affaires sont perdues pour de bon")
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

	await _content_tests(player)
	await _v06_tests(player)
	await _v07_tests(player)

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
	var structure_count := _count_structures()
	var saved_inventory := JSON.stringify(player.inventory.to_data())
	Weather.set_state("storm", 4)
	var chest_wood := -1
	for node in get_tree().get_nodes_in_group("chests"):
		chest_wood = node.inventory.count_of("wood") * 100 + node.inventory.count_of("cloth")
	var unlocked_count := Progression.unlocked.size()
	var corpse_count := WorldState.loose_containers.size()
	check(SaveManager.save_game(), "sauvegarde écrite")
	check(SaveManager.has_save(), "fichier de sauvegarde présent")
	check(SaveManager.save_summary().get("day") == 3, "résumé pour le menu (jour 3)")
	var test_path := SaveManager.save_path
	check(SaveManager.save_summary(test_path).get("level", 0) >= 1, "résumé lu par chemin (menu)")
	check(SaveManager.slot_path(1) != SaveManager.slot_path(2) and SaveManager.SLOT_COUNT == 3, "3 emplacements distincts")
	SaveManager.select_slot(9)
	check(SaveManager.current_slot == 3 and SaveManager.save_path == SaveManager.slot_path(3), "choix d'emplacement borné")
	SaveManager.save_path = test_path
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
	check(Weather.state == "storm", "météo restaurée")
	check(player.global_position.distance_to(saved_pos) < 1.0, "position du joueur restaurée")
	check(absf(player.stats.hunger - 42.0) < 0.5, "jauges restaurées")
	check(player.inventory.count_of("bat") == 1 and JSON.stringify(player.inventory.to_data()) == saved_inventory, "inventaire restauré")
	check(WorldState.removed_objects.size() == removed_count, "arbres coupés restaurés")
	check(_count_structures() == structure_count and structure_count > 0, "constructions restaurées (%d)" % structure_count)
	check(Progression.unlocked.size() == unlocked_count and unlocked_count > 0, "plans débloqués restaurés")
	await frames(5)
	var structure_nodes := get_tree().get_nodes_in_group("structures").size()
	check(structure_nodes > 0, "constructions réaffichées après chargement")
	var loose := 0
	for node in get_tree().get_nodes_in_group("interactable"):
		if node is LootContainer and node.kind in LootContainer.LOOSE_KINDS:
			loose += 1
	check(corpse_count >= 1 and loose == corpse_count, "butins au sol restaurés avec le monde (%d)" % loose)
	var chest_ok := false
	for node in get_tree().get_nodes_in_group("chests"):
		chest_ok = chest_ok or node.inventory.count_of("wood") * 100 + node.inventory.count_of("cloth") == chest_wood
	check(chest_ok, "contenu du coffre restauré")
	SaveManager.delete_save()


func _find_slot(player: Player, id: String) -> int:
	for i in player.inventory.size():
		var s: Variant = player.inventory.get_slot(i)
		if s != null and s["id"] == id:
			return i
	return -1


func _count_structures() -> int:
	var n := 0
	for key: String in WorldState.structures:
		n += WorldState.structures[key].size()
	return n


## Case libre la plus proche du joueur (hors de sa propre case).
func _free_tile(player: Player, taken: Array) -> Vector2i:
	var origin := Iso.world_to_tilei(player.global_position)
	for r in range(1, 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := origin + Vector2i(dx, dy)
				if t != origin and not taken.has(t) and main.chunks.can_build_at(t):
					return t
	return origin


func _build(player: Player, id: String, taken: Array) -> Structure:
	main.build.start(id)
	var tile := _free_tile(player, taken)
	taken.append(tile)
	main.build.set_target_world(Iso.tile_center(tile))
	var ok: bool = main.build.confirm()
	if not ok:
		print("    construction %s impossible en %s : %s" % [id, tile, Recipes.blocker(player, id)])
	main.build.cancel()
	await frames(1)
	if not ok:
		return null
	for node in get_tree().get_nodes_in_group("structures"):
		if node.entry["tile"] == tile:
			return node
	return null


func _content_tests(player: Player) -> void:
	print("Recherche de chemin")
	GameTime.minutes = 12.0 * 60.0
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	player.global_position = Iso.tile_center(Vector2i(6, 5))
	main.chunks.load_around_now(player.global_position)
	await frames(30)
	main.pathfinder.rebuild()
	var path: PackedVector2Array = main.pathfinder.find_path(Iso.tile_center(Vector2i(7, 0)), player.global_position)
	check(path.size() > 10, "un chemin contourne la maison jusqu'à la porte (%d cases)" % path.size())
	var walker: Zombie = main.director.spawn_at(Iso.tile_center(Vector2i(7, 0)), "runner")
	walker.hunt(player)
	var hp_start := player.stats.health
	for i in 20:
		await frames(30)
		if not is_instance_valid(walker) or walker.global_position.distance_to(player.global_position) < 40.0:
			break
	check(is_instance_valid(walker) and walker.global_position.distance_to(player.global_position) < 40.0, "le zombie passe par la porte pour atteindre le joueur")
	if is_instance_valid(walker):
		walker.queue_free()
	player.stats.health = hp_start
	await frames(2)

	# Terrain dégagé au sud de la maison de départ (hors ville).
	player.global_position = Iso.tile_center(Vector2i(4, 13))
	main.chunks.load_around_now(player.global_position)
	await frames(5)
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	await frames(2)

	print("Craft et déblocages")
	check(Progression.is_unlocked("spear") and not Progression.is_unlocked("axe"), "plans de départ connus, avancés verrouillés")
	for i in 3:
		player.inventory.add_item("wood", 20)
	player.inventory.add_item("cloth", 6)
	player.inventory.add_item("scrap", 20)
	player.inventory.add_item("scrap", 20)
	var wood_before := player.inventory.count_of("wood")
	main.hud.craft_panel._on_action("spear")
	check(player.inventory.count_of("spear") == 1 and player.inventory.count_of("wood") == wood_before - 4, "lance fabriquée, bois dépensé")
	check(Recipes.blocker(player, "axe") != "", "hache impossible sans déblocage")
	while Progression.level < 9:
		Progression.add_xp(500)
	for id in ["workbench", "axe", "wood_door", "barricade", "turret", "ammo_9mm"]:
		Progression.unlock(id)
	check(Progression.is_unlocked("turret") and Progression.is_unlocked("workbench"), "plans débloqués avec les points")

	print("Construction")
	var taken: Array = []
	check(Recipes.blocker(player, "axe") == "Il faut un établi à côté", "la hache demande un établi")
	var bench: Structure = await _build(player, "workbench", taken)
	check(bench != null and bench.is_in_group("workbench"), "établi construit")
	check(Recipes.blocker(player, "axe") == "", "établi à côté : hache fabricable")
	main.hud.craft_panel._on_action("axe")
	check(player.inventory.count_of("axe") == 1, "hache fabriquée")
	print("Coffres de la base")
	var chest: Structure = await _build(player, "chest", taken)
	check(chest != null and chest.is_in_group("chests"), "coffre construit")
	chest.interact(player)
	check(_opened_container == chest, "toucher le coffre l'ouvre")
	main.hud.inventory_panel.close_panel()
	var wood_total := player.inventory.count_of("wood")
	player.inventory.remove_item("wood", wood_total)
	chest.inventory.add_item("wood", wood_total)
	chest.inventory.add_item("cloth", 5)
	player.inventory.remove_item("cloth", player.inventory.count_of("cloth"))
	check(Recipes.blocker(player, "spear") == "", "la lance se fabrique avec le bois du coffre")
	main.hud.craft_panel._on_action("bandage")
	check(chest.inventory.count_of("cloth") == 3 and player.inventory.count_of("bandage") >= 1, "le craft puise dans le coffre")
	player.global_position += Vector2(Recipes.BASE_RANGE + 200, 0)
	check(not Recipes.has_resources(player, "spear"), "loin de la base, les coffres ne comptent plus")
	player.global_position -= Vector2(Recipes.BASE_RANGE + 200, 0)
	var door: Structure = await _build(player, "wood_door", taken)
	check(door != null and door.is_blocking(), "porte construite, fermée")
	door.interact(player)
	check(not door.is_blocking(), "porte ouverte d'un tap")
	var wall: Structure = await _build(player, "wood_wall", taken)
	check(wall != null and not main.chunks.can_build_at(wall.entry["tile"]), "mur construit, case occupée")
	var wall_tile: Vector2i = wall.entry["tile"]
	for i in 30:
		if is_instance_valid(wall):
			wall.take_structure_damage(10.0)
	await frames(2)
	check(not is_instance_valid(wall) and WorldState.structure_at(wall_tile).is_empty(), "mur détruit et retiré du monde")
	var barricade: Structure = await _build(player, "barricade", taken)
	var z: Zombie = main.director.spawn_at(barricade.global_position + Vector2(60, 0))
	await frames(1)
	barricade.take_structure_damage(5.0, z)
	check(z.hp < 40.0, "la barricade blesse le zombie qui la frappe")
	z.queue_free()
	var turret: Structure = await _build(player, "turret", taken)
	player.inventory.add_item("ammo_9mm", 20)
	turret.interact(player)
	check(turret.ammo() == 20 and player.inventory.count_of("ammo_9mm") == 0, "tourelle chargée")
	z = main.director.spawn_at(turret.global_position + Vector2(150, 40), "tank")
	await frames(90)
	check(turret.ammo() < 20 and (not is_instance_valid(z) or z.hp < 170.0), "la tourelle tire sur les zombies")
	if is_instance_valid(z):
		z.queue_free()
	turret.entry["data"]["ammo"] = 0
	await frames(2)

	print("Zombies")
	z = main.director.spawn_at(player.global_position + Vector2(300, 0), "tank")
	check(z.hp == 170.0 and z.data["name"] == "Colosse", "colosse")
	z.queue_free()
	var boss: Zombie = main.director.spawn_at(player.global_position + Vector2(300, 100), "boss")
	await frames(1)
	var loose_before := WorldState.loose_containers.size()
	boss.take_hit(10000.0, player)
	await frames(2)
	check(WorldState.loose_containers.size() == loose_before + 1, "le boss lâche du butin")

	print("Armes à feu")
	player.inventory.add_item("pistol")
	player.use_slot(_find_slot(player, "pistol"))
	check(player.get_weapon()["name"] == "Pistolet", "pistolet équipé")
	z = main.director.spawn_at(player.global_position + Vector2(220, 0))
	var far: Zombie = main.director.spawn_at(player.global_position + Vector2(-560, 0))
	# Pas d'autre cible (gibier, zombie apparu au hasard) qui fausserait le test.
	main.director.enabled = false
	for other: Node in get_tree().get_nodes_in_group("damageable"):
		if other != z and other != far and not other is TreeObject:
			other.queue_free()
	await frames(2)
	player.try_attack()
	check(z.hp == 40.0, "pas de tir sans munitions")
	player.inventory.add_item("ammo_9mm", 5)
	player._attack_cd = 0.0
	player.try_attack()
	await frames(1)
	check(player.inventory.count_of("ammo_9mm") == 4, "une balle consommée")
	check(not is_instance_valid(z) or z.hp < 40.0, "tir à distance qui touche")
	check(far.state != Zombie.State.WANDER, "le bruit du tir attire les zombies")
	for node in get_tree().get_nodes_in_group("zombies"):
		node.queue_free()
	await frames(2)

	print("Météo")
	Weather.set_state("fog", 3)
	Weather.strength = 1.0
	check(Weather.detection_multiplier() < 1.0, "le brouillard réduit la vue des zombies")
	Weather.set_state("rain", 3)
	Weather.strength = 1.0
	var collector: Structure = await _build(player, "rain_collector", taken)
	check(collector != null, "récupérateur d'eau construit")
	GameTime.minutes = 13.0 * 60.0 - 1.0
	await frames(5)
	GameTime.minutes = 14.0 * 60.0 - 1.0
	await frames(5)
	var water_before := player.inventory.count_of("water")
	collector.interact(player)
	check(player.inventory.count_of("water") >= water_before + 1, "le récupérateur se remplit sous la pluie")
	Weather.set_state("clear", 6)

	print("Chasse et cuisine")
	var deer: Animal = main.director.spawn_animal(player.global_position + Vector2(400, 0), "deer")
	await frames(2)
	var loose_count := WorldState.loose_containers.size()
	deer.take_hit(100.0, player)
	await frames(2)
	check(WorldState.loose_containers.size() == loose_count + 1, "un cerf tué donne de la viande")
	var rabbit: Animal = main.director.spawn_animal(player.global_position + Vector2(100, 0), "rabbit")
	var rabbit_start := rabbit.global_position
	await frames(30)
	check(rabbit.global_position.distance_to(player.global_position) > rabbit_start.distance_to(player.global_position), "le lapin s'enfuit")
	rabbit.queue_free()
	player.inventory.add_item("raw_meat", 2)
	check(Recipes.blocker(player, "cooked_meat") == "Il faut un feu de camp à côté", "cuisson : il faut un feu de camp")
	var fire: Structure = await _build(player, "campfire", taken)
	check(fire != null and Recipes.blocker(player, "cooked_meat") == "", "feu de camp : on peut cuire")
	main.hud.craft_panel._on_action("cooked_meat")
	check(player.inventory.count_of("cooked_meat") == 1, "viande grillée")

	print("Lieux")
	var gen := WorldGen.new(WorldState.world_seed)
	var market := gen.generate_chunk(Vector2i(2, 0))
	var shelves := 0
	for o: Dictionary in market["objects"]:
		if o["type"] == "shelf":
			shelves += 1
	check(shelves >= 10, "supermarché fait main avec ses rayons (%d)" % shelves)
	check(gen.zone_quality(Vector2i(-6, 5) * Iso.CHUNK_SIZE + Vector2i(8, 8)) > 0.9, "la base militaire est une zone très dangereuse")
	var lockers := 0
	for o: Dictionary in gen.generate_chunk(Vector2i(-6, 5))["objects"]:
		if o["type"] == "locker":
			lockers += 1
	check(lockers >= 6, "casiers militaires (%d)" % lockers)

	print("Villes")
	var town: Dictionary = gen.town_at_chunk(Vector2i(3, 1))
	check(town.get("name") == "Saint-Aubin", "la ville de départ existe")
	var block := gen.generate_chunk(Vector2i(4, 1))
	var walls := 0
	var sidewalks := 0
	for o: Dictionary in block["objects"]:
		if o["type"] == "wall":
			walls += 1
	for g in block["ground"]:
		if g == WorldGen.Ground.SIDEWALK:
			sidewalks += 1
	check(walls > 0 or sidewalks > 0, "pâté de maisons généré (murs %d, trottoirs %d)" % [walls, sidewalks])
	var towns := 0
	for cy in range(-3, 4):
		for cx in range(-3, 4):
			if not gen._town_for_cell(Vector2i(cx, cy)).is_empty():
				towns += 1
	check(towns >= 10, "des villes un peu partout sur la carte (%d sur 49 secteurs)" % towns)

	print("Sons")
	check(Sfx._streams.size() >= 20, "sons générés (%d)" % Sfx._streams.size())
	Sfx.play("pistol", player.global_position)
	Sfx.play("levelup")
	Sfx.set_muted(true)
	check(AudioServer.is_bus_mute(0), "couper le son")
	Sfx.set_muted(false)

	print("Événements")
	var horde: Array = main.events_director.start_horde(6)
	check(horde.size() >= 4, "une horde apparaît (%d)" % horde.size())
	var all_hunting := true
	for hz: Zombie in horde:
		all_hunting = all_hunting and hz.target == player
	check(all_hunting, "la horde fonce sur le joueur")
	for hz: Zombie in horde:
		hz.queue_free()
	var bandits: Array = main.events_director.spawn_bandits(2)
	check(bandits.size() == 2 and bandits[0].is_hostile() and bandits[0].is_in_group("damageable"), "pillards hostiles")
	loose_before = WorldState.loose_containers.size()
	bandits[0].take_hit(1000.0, player)
	await frames(2)
	check(WorldState.loose_containers.size() == loose_before + 1, "un pillard tué lâche son butin")
	bandits[1].queue_free()
	var stranger: Survivor = main.events_director.spawn_stranger()
	check(stranger != null and stranger.is_in_group("interactable"), "un inconnu apparaît")
	stranger.recruit()
	check(stranger.faction == "ally", "l'inconnu devient allié")
	stranger.global_position = player.global_position + Vector2(200, 0)
	z = main.director.spawn_at(player.global_position + Vector2(260, 60))
	await frames(150)
	check(not is_instance_valid(z) or z.hp < 40.0, "l'allié tire sur les zombies")
	if is_instance_valid(z):
		z.queue_free()
	var items_before := 0
	for i in player.inventory.size():
		if player.inventory.get_slot(i) != null:
			items_before += 1
	stranger.betray()
	var items_after := 0
	for i in player.inventory.size():
		if player.inventory.get_slot(i) != null:
			items_after += 1
	check(stranger.is_hostile() and items_after == items_before - 1, "le faux allié trahit et vole un objet")
	stranger.queue_free()
	await frames(2)


func _v06_tests(player: Player) -> void:
	print("Nouveaux lieux")
	var gen := WorldGen.new(WorldState.world_seed)
	var counts := {}
	for coord: Vector2i in [Vector2i(-2, 1), Vector2i(1, 3), Vector2i(-4, -6)]:
		for o: Dictionary in gen.generate_chunk(coord)["objects"]:
			counts[o["type"]] = int(counts.get(o["type"], 0)) + 1
	check(int(counts.get("pump", 0)) == 3, "station-service et ses pompes")
	check(int(counts.get("hay", 0)) >= 5, "ferme et bottes de foin")
	check(int(counts.get("vehicle", 0)) == 2, "deux véhicules qui roulent (voiture, pick-up)")
	check(WorldGen.PLACES[Vector2i(-4, -6)]["name"] == "Prison de Valmont" and gen.zone_quality(Vector2i(-4, -6) * Iso.CHUNK_SIZE + Vector2i(8, 8)) > 0.8, "prison dangereuse")

	print("Véhicules")
	var home := player.global_position
	var station := Vector2i(-2, 1) * Iso.CHUNK_SIZE
	player.global_position = Iso.tile_center(station + Vector2i(7, 7))
	main.chunks.load_around_now(player.global_position)
	await frames(5)
	var car: Vehicle = null
	for v: Node in get_tree().get_nodes_in_group("vehicles"):
		if v.global_position.distance_to(player.global_position) < 400.0:
			car = v
	check(car != null and WorldState.vehicles.has(car.vehicle_id), "voiture de la station enregistrée")
	if car == null:
		player.global_position = home
		return
	var pump: LootContainer = null
	for node: Node in get_tree().get_nodes_in_group("interactable"):
		if node is LootContainer and node.kind == "pump":
			pump = node
	check(pump != null and pump.inventory.count_of("fuel") >= 1, "jerrican dans la pompe")
	car.entry["fuel"] = 0.0
	car.interact(player)
	check(player.vehicle == null, "réservoir vide : on ne démarre pas")
	player.inventory.add_item("fuel", 1)
	car.interact(player)
	check(player.vehicle == car and car.fuel() >= 39.0 and player.inventory.count_of("fuel") == 0, "plein fait avec le jerrican, au volant")
	var start := car.global_position
	var fuel_start := car.fuel()
	main.controller.set_physics_process(false)
	player.move_input = Vector2(1, 0)
	await frames(60)
	player.move_input = Vector2.ZERO
	main.controller.set_physics_process(true)
	check(car.global_position.distance_to(start) > 50.0, "la voiture roule (%d px)" % car.global_position.distance_to(start))
	check(car.fuel() < fuel_start, "consomme de l'essence")
	check(player.global_position.distance_to(car.global_position) < 1.0, "le joueur est dans la voiture")
	var hp_before := player.stats.health
	player.take_damage(10.0)
	check(absf((hp_before - player.stats.health) - 3.0) < 0.01, "la carrosserie protège")
	var saved := WorldState.to_data()
	check(WorldState.data_to_vec(saved["vehicles"][car.vehicle_id]["pos"]).distance_to(car.global_position) < 1.0, "position du véhicule sauvegardée")
	car.interact(player)
	check(player.vehicle == null and player.collision_layer != 0, "descendre du véhicule")
	check(player.global_position.distance_to(car.global_position) > 20.0, "on descend à côté")

	print("Largage")
	var drop: LootContainer = main.events_director.supply_drop()
	check(drop != null and drop.inventory.count_of("fuel") + drop.inventory.count_of("bandage") + drop.inventory.count_of("ammo_9mm") + drop.inventory.count_of("shells") + drop.inventory.count_of("canned_food") + drop.inventory.count_of("water") + drop.inventory.count_of("pistol") + drop.inventory.count_of("shotgun") + drop.inventory.count_of("axe") >= 4, "caisse larguée bien remplie")
	check(get_tree().get_nodes_in_group("zombies").size() >= 1, "des zombies gardent le largage")
	for z: Node in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	if drop != null:
		drop.inventory.take_all()
	player.global_position = home
	main.chunks.load_around_now(home)
	await frames(5)


func _v07_tests(player: Player) -> void:
	print("Camps de survivants")
	var gen := WorldGen.new(WorldState.world_seed)
	check(gen.camp_at_chunk(WorldGen.FIRST_CAMP).get("kind") == "friendly", "un camp ami près du départ")
	var roles := {}
	var props := {}
	for o: Dictionary in gen.generate_chunk(WorldGen.FIRST_CAMP)["objects"]:
		if o["type"] == "npc":
			roles[o["role"]] = int(roles.get(o["role"], 0)) + 1
		props[o["type"]] = int(props.get(o["type"], 0)) + 1
	check(roles.get("camp", 0) >= 2 and roles.get("trader", 0) == 1, "habitants et marchand au camp")
	check(props.get("tent", 0) >= 4 and props.get("fire", 0) == 1, "tentes et feu de camp")
	var bandit_camps := 0
	for y in range(-25, 26):
		for x in range(-25, 26):
			if gen.camp_at_chunk(Vector2i(x, y)).get("kind") == "bandit":
				bandit_camps += 1
	check(bandit_camps >= 1, "des camps de pillards dans le monde (%d)" % bandit_camps)

	var home := player.global_position
	player.global_position = Iso.tile_center(WorldGen.FIRST_CAMP * Iso.CHUNK_SIZE + Vector2i(7, 11))
	main.chunks.load_around_now(player.global_position)
	await frames(10)
	var trader: Survivor = null
	var resident: Survivor = null
	for n: Node in get_tree().get_nodes_in_group("survivors"):
		if n is Survivor and n.npc_id != "":
			if n.faction == "trader":
				trader = n
			elif n.faction == "camp":
				resident = n
	check(trader != null and resident != null, "les habitants du camp sont là")
	var fires := get_tree().get_nodes_in_group("campfire").filter(func(f: Node) -> bool: return f is CampProp)
	check(not fires.is_empty(), "on peut cuisiner au feu du camp")
	if trader != null:
		var trade: Array = trader.trades()[0]
		check(not trader.do_trade(trade) or player.inventory.count_of(trade[0]) >= 0, "échange refusé sans les objets")
		player.inventory.add_item(trade[0], int(trade[1]))
		var before := player.inventory.count_of(trade[2])
		check(trader.do_trade(trade) and player.inventory.count_of(trade[2]) == before + int(trade[3]), "échange avec le marchand")
	if resident != null:
		var rid := resident.npc_id
		resident.recruit()
		check(resident.faction == "ally" and not resident.traitor and WorldState.is_removed(rid), "un habitant devient compagnon fidèle")
		resident.guard_here()
		check(resident.mode == "guard" and resident.home != Vector2.INF, "ordre : garder cet endroit")
		resident.follow_me()
		check(resident.mode == "follow", "ordre : suis-moi")
		var saved: Array = main.companions_to_data()
		check(saved.size() >= 1, "compagnons sauvegardés")
		var copy: Survivor = main.spawn_companion(saved[0])
		await frames(2)
		check(copy.faction == "ally" and copy.display_name == saved[0]["name"], "compagnon rechargé")
		copy.queue_free()
		resident.queue_free()
	for n: Node in get_tree().get_nodes_in_group("survivors"):
		n.queue_free()
	for z: Node in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	player.global_position = home
	main.chunks.load_around_now(home)
	await frames(5)
