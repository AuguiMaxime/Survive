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
	get_tree().quit()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("capture : ", path)
