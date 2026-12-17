extends Node
## Capture quelques images du jeu (utile pour vérifier le rendu sans téléphone).
## Lancer avec un affichage : godot --path . res://tests/screenshot.tscn -- <dossier>

var main: Node2D


func _ready() -> void:
	var out_dir := "user://screenshots"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	SaveManager.save_path = "user://saves/test_screenshot.json"
	var menu: Control = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await _wait(5)
	await _shot(out_dir + "/0_menu.png")
	menu.queue_free()
	main = load("res://scenes/game.tscn").instantiate()
	add_child(main)
	main.director.enabled = false
	var player: Player = main.player
	await _wait(40)
	await _shot(out_dir + "/1_depart.png")

	player.global_position += Vector2(0, 260)
	main._camera.reset_smoothing()
	for i in 4:
		main.director.spawn_at(player.global_position + Vector2(-200 + i * 120, 180))
	await _wait(30)
	await _shot(out_dir + "/2_zombies.png")

	GameTime.minutes = 22.0 * 60.0
	await _wait(10)
	await _shot(out_dir + "/3_nuit.png")

	GameTime.minutes = 10.0 * 60.0
	player.inventory.add_item("water", 3)
	player.inventory.add_item("knife")
	player.inventory.add_item("wood", 7)
	player.use_slot(1)
	main.hud.inventory_panel.open_inventory()
	await _wait(10)
	await _shot(out_dir + "/4_inventaire.png")
	main.hud.inventory_panel.close_panel()
	main.hud.toggle_pause_menu()
	await _wait(5)
	await _shot(out_dir + "/5_pause.png")
	main.hud.toggle_pause_menu()

	# Base construite, ennemis variés, PNJ.
	while Progression.level < 8:
		Progression.add_xp(500)
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	var origin := Iso.world_to_tilei(player.global_position)
	var layout := {
		Vector2i(-2, -2): "workbench", Vector2i(2, -2): "turret", Vector2i(0, -3): "campfire",
		Vector2i(-3, 1): "wood_wall", Vector2i(-3, 2): "wood_wall", Vector2i(-3, 3): "metal_wall",
		Vector2i(3, 1): "barricade", Vector2i(3, 2): "barricade", Vector2i(3, 0): "wood_door",
	}
	for offset: Vector2i in layout:
		if main.chunks.can_build_at(origin + offset):
			main.chunks.place_structure(layout[offset], origin + offset)
	main.director.spawn_at(player.global_position + Vector2(260, 120), "runner")
	main.director.spawn_at(player.global_position + Vector2(-300, 150), "tank")
	main.director.spawn_at(player.global_position + Vector2(40, 240), "boss")
	var bandit: Survivor = main.events_director._spawn_survivor("hostile", 0.0)
	bandit.global_position = player.global_position + Vector2(330, -80)
	var ally: Survivor = main.events_director._spawn_survivor("stranger", 0.0)
	ally.global_position = player.global_position + Vector2(-120, -40)
	ally.recruit()
	player.inventory.add_item("pistol")
	player.inventory.add_item("ammo_9mm", 20)
	player.use_slot(_slot_of(player, "pistol"))
	await _wait(20)
	player._attack_cd = 0.0
	player.try_attack()
	await _wait(2)
	await _shot(out_dir + "/6_base.png")
	GameTime.minutes = 23.0 * 60.0
	await _wait(5)
	await _shot(out_dir + "/7_base_nuit.png")
	GameTime.minutes = 12.0 * 60.0
	main.hud.craft_panel.open("structure")
	await _wait(5)
	await _shot(out_dir + "/8_craft.png")
	main.hud.craft_panel.hide()

	main.chunks.place_structure("chest", origin + Vector2i(-1, 3))
	main.chunks.place_structure("rain_collector", origin + Vector2i(1, 3))
	main.director.spawn_animal(player.global_position + Vector2(-220, 60), "deer")
	main.director.spawn_animal(player.global_position + Vector2(180, 200), "rabbit")
	Weather.set_state("rain", 5)
	Weather.strength = 1.0
	await _wait(30)
	await _shot(out_dir + "/9_pluie.png")
	Weather.set_state("fog", 5)
	Weather.strength = 1.0
	await _wait(5)
	await _shot(out_dir + "/10_brouillard.png")
	Weather.set_state("clear", 5)

	for place: Array in [[Vector2i(4, 1), "14_ville"], [Vector2i(2, 0), "11_supermarche"], [Vector2i(3, -3), "12_hopital"], [Vector2i(-6, 5), "13_base_militaire"], [Vector2i(-2, 1), "15_station"], [Vector2i(1, 3), "16_ferme"], [Vector2i(-4, -6), "17_prison"]]:
		var chunk: Vector2i = place[0]
		player.global_position = Iso.tile_center(chunk * Iso.CHUNK_SIZE + Vector2i(7, 9))
		main.chunks.load_around_now(player.global_position)
		main._camera.reset_smoothing()
		await _wait(20)
		await _shot(out_dir + "/" + place[1] + ".png")

	# En voiture à la station-service.
	player.global_position = Iso.tile_center(Vector2i(-2, 1) * Iso.CHUNK_SIZE + Vector2i(5, 9))
	main.chunks.load_around_now(player.global_position)
	await _wait(5)
	for v: Node in get_tree().get_nodes_in_group("vehicles"):
		if v.global_position.distance_to(player.global_position) < 300.0:
			v.entry["fuel"] = 80.0
			v.interact(player)
			break
	main.controller.set_physics_process(false)
	player.move_input = Vector2(1, 0.3)
	await _wait(40)
	player.move_input = Vector2.ZERO
	main._camera.reset_smoothing()
	for i in 3:
		main.director.spawn_at(player.global_position + Vector2(160 + i * 50, 40 - i * 40))
	await _wait(10)
	await _shot(out_dir + "/18_voiture.png")
	if player.vehicle != null:
		player.vehicle.interact(player)
	main.controller.set_physics_process(true)

	player.global_position = Iso.tile_center(Vector2i(1, 4) * Iso.CHUNK_SIZE + Vector2i(8, 8))
	main.chunks.load_around_now(player.global_position)
	main._camera.reset_smoothing()
	await _wait(5)
	var drop: Node2D = main.events_director.supply_drop()
	if drop != null:
		player.global_position = drop.global_position + Vector2(-330, 140)
		main._camera.reset_smoothing()
	await _wait(20)
	await _shot(out_dir + "/19_largage.png")

	# Camp de survivants et marchand.
	for z: Node in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	player.global_position = Iso.tile_center(WorldGen.FIRST_CAMP * Iso.CHUNK_SIZE + Vector2i(7, 10))
	main.chunks.load_around_now(player.global_position)
	main._camera.reset_smoothing()
	GameTime.minutes = 19.5 * 60.0
	await _wait(40)
	await _shot(out_dir + "/20_camp.png")
	for n: Node in get_tree().get_nodes_in_group("survivors"):
		if n is Survivor and n.faction == "trader":
			n.interact(player)
	await _wait(5)
	await _shot(out_dir + "/21_marchand.png")
	get_tree().quit()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("capture : ", path)


func _slot_of(player: Player, id: String) -> int:
	for i in player.inventory.size():
		var s: Variant = player.inventory.get_slot(i)
		if s != null and s["id"] == id:
			return i
	return -1
