extends Node2D
## Scène de jeu : construit le monde, le joueur et l'interface, puis relie
## les systèmes entre eux (taps, mort et réapparition, jour/nuit, sauvegarde).
## Lancée depuis le menu principal (nouvelle partie ou partie chargée).

## Case de départ, à côté du lit de la maison de départ (chunk fait main 0,0).
const START_TILE := Vector2i(7, 6)
const NIGHT_COLOR := Color(0.16, 0.18, 0.32)
const TAP_MAX_MOVE := 24.0
const TAP_RADIUS := 48.0
const RESPAWN_DELAY := 3.0
## Les murs devant le joueur deviennent transparents pour qu'il reste visible.
const WALL_FADE_RADIUS := 110.0
const WALL_FADE_ALPHA := 0.35

var gen: WorldGen
var entities: Node2D
var chunks: ChunkManager
var player: Player
var controller: PlayerController
var director: ZombieDirector
var hud: Hud
var day_night: CanvasModulate
var build: BuildController
var pathfinder: Pathfinder
var events_director: EventDirector

var _touch_starts := {}
var _camera: Camera2D
var _wall_fade_timer := 0.0
var _last_chunk := Vector2i(1 << 30, 0)
var _last_town := ""
var _vehicles := {}
## Habitants des camps présents (id -> Survivor).
var _npcs := {}


func _ready() -> void:
	gen = WorldGen.new(WorldState.world_seed)

	day_night = CanvasModulate.new()
	add_child(day_night)

	# Tout ce qui doit être trié en profondeur (iso) vit sous ce nœud.
	entities = Node2D.new()
	entities.name = "Entities"
	entities.y_sort_enabled = true
	add_child(entities)

	chunks = ChunkManager.new()
	chunks.name = "Chunks"
	entities.add_child(chunks)

	player = Player.new()
	player.name = "Player"
	player.position = Iso.tile_center(START_TILE)
	entities.add_child(player)
	var loaded := not SaveManager.pending_player.is_empty()
	if loaded:
		player.from_data(SaveManager.pending_player)
		SaveManager.pending_player = {}
	elif Net.is_client():
		player.position = Net.host_spawn + Vector2(40, 20)

	_camera = Camera2D.new()
	_camera.zoom = Vector2(1.2, 1.2)
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 8.0
	player.add_child(_camera)
	_camera.make_current()
	_camera.reset_smoothing()

	chunks.setup(gen, player)
	WorldState.vehicle_added.connect(spawn_vehicle)
	Events.npc_requested.connect(_on_npc_requested)
	chunks.load_around_now(player.global_position)
	for id: String in WorldState.vehicles:
		spawn_vehicle(id)

	pathfinder = Pathfinder.new()
	pathfinder.name = "Pathfinder"
	add_child(pathfinder)
	pathfinder.setup(chunks)
	pathfinder.rebuild()

	director = ZombieDirector.new()
	director.name = "ZombieDirector"
	director.setup(player, chunks, entities)
	# En coop, zombies, gibier et événements viennent de l'hôte.
	director.enabled = not Net.is_client()
	add_child(director)

	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(player)

	var weather_overlay := WeatherOverlay.new()
	weather_overlay.name = "WeatherOverlay"
	add_child(weather_overlay)

	build = BuildController.new()
	build.name = "BuildController"
	add_child(build)
	build.setup(player, chunks)
	hud.set_build_controller(build)

	events_director = EventDirector.new()
	events_director.name = "EventDirector"
	add_child(events_director)
	if not Net.is_client():
		events_director.setup(self)
		for data: Dictionary in SaveManager.pending_companions:
			spawn_companion(data)
	SaveManager.pending_companions = []
	# Les habitants des chunks déjà chargés (signal émis avant d'être prêt).
	for c: Node in chunks.get_children():
		if c is Chunk:
			c.request_npcs()

	controller = PlayerController.new()
	controller.name = "PlayerController"
	controller.setup(player, hud.joystick)
	add_child(controller)

	for id: String in WorldState.loose_containers:
		var entry: Dictionary = WorldState.loose_containers[id]
		spawn_loose_container(id, entry["kind"], entry["pos"])
	Events.loot_dropped.connect(func(pos: Vector2, items: Array) -> void:
		spawn_loot("bag", pos, items))

	player.died.connect(_on_player_died)
	# Le réveil est un bon moment pour sauvegarder.
	player.sleep_changed.connect(func(sleeping: bool) -> void:
		if not sleeping:
			SaveManager.save_game())
	SaveManager.saved.connect(_on_saved)
	SaveManager.game = self
	Net.attach_game(self)
	if Net.is_client():
		Events.toast.emit("Coop : vous avez rejoint la partie")
	elif loaded:
		Events.toast.emit("Partie chargée — Jour %d" % GameTime.day)
	else:
		Events.toast.emit("Survivez. Fouillez la maison, coupez du bois.")


func _exit_tree() -> void:
	if SaveManager.game == self:
		SaveManager.game = null
	Net.detach_game(self)


func _notification(what: int) -> void:
	# Bouton retour d'Android : ouvre le menu pause.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and hud != null:
		hud.toggle_pause_menu()


func _on_saved() -> void:
	hud.show_save_indicator()


func _process(delta: float) -> void:
	var daylight := GameTime.daylight()
	day_night.color = NIGHT_COLOR.lerp(Color.WHITE, daylight) * Weather.tint()
	player.set_light_strength(1.0 - daylight)
	var chunk := Iso.world_to_chunk(player.global_position)
	if chunk != _last_chunk:
		_last_chunk = chunk
		var place: Dictionary = WorldGen.PLACES.get(chunk, {})
		var camp: Dictionary = gen.camp_at_chunk(chunk)
		var town: Dictionary = gen.town_at_chunk(chunk)
		var town_name: String = town.get("name", "")
		if not place.is_empty():
			Events.toast.emit("Lieu : %s" % place["name"])
		elif not camp.is_empty():
			Events.toast.emit(("Camp de survivants : %s" if camp["kind"] == "friendly" else "Danger, camp de pillards : %s") % camp["name"])
		elif town_name != _last_town and town_name != "":
			Events.toast.emit("Ville : %s" % town_name)
		_last_town = town_name
	_wall_fade_timer -= delta
	if _wall_fade_timer <= 0.0:
		_wall_fade_timer = 0.1
		_update_wall_fade()


func _update_wall_fade() -> void:
	var p := player.global_position
	for wall: Node2D in get_tree().get_nodes_in_group("walls"):
		var offset := wall.global_position - p
		var hides_player := offset.y > 0.0 and offset.y < WALL_FADE_RADIUS and absf(offset.x) < WALL_FADE_RADIUS
		wall.modulate.a = WALL_FADE_ALPHA if hides_player else 1.0


# --- Taps sur le décor -------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventScreenTouch:
		return
	var touch := event as InputEventScreenTouch
	if touch.pressed:
		_touch_starts[touch.index] = touch.position
	elif _touch_starts.has(touch.index):
		var start: Vector2 = _touch_starts[touch.index]
		_touch_starts.erase(touch.index)
		if start.distance_to(touch.position) < TAP_MAX_MOVE and not hud.blocks_point(touch.position):
			on_world_tap(touch.position)


func screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_pos


func on_world_tap(screen_pos: Vector2) -> void:
	if player.is_dead or player.is_sleeping:
		return
	if build.is_active():
		build.set_target_world(screen_to_world(screen_pos))
		return
	var target := find_interactable_near(screen_to_world(screen_pos))
	if player.vehicle != null:
		# En voiture : toucher le véhicule pour descendre.
		if target == player.vehicle:
			player.vehicle.interact(player)
		return
	if target != null:
		player.set_interact_target(target)


## Objet interactif le plus proche d'un point du monde. On teste le pied et le
## haut de l'objet, car les objets sont dessinés au-dessus de leur case.
func find_interactable_near(world_pos: Vector2) -> Node2D:
	var best: Node2D = null
	var best_dist := TAP_RADIUS
	for node: Node2D in get_tree().get_nodes_in_group("interactable"):
		var d := minf(node.global_position.distance_to(world_pos),
			(node.global_position + Vector2(0, -32)).distance_to(world_pos))
		if d < best_dist:
			best_dist = d
			best = node
	return best


# --- Mort et réapparition -------------------------------------------------------

func _on_player_died() -> void:
	# Tout ce que le joueur portait est perdu. Les coffres de la base sont là
	# pour mettre ses affaires à l'abri.
	player.inventory.take_all()
	await get_tree().create_timer(RESPAWN_DELAY).timeout
	respawn_player()


func respawn_player() -> void:
	var bed: Variant = WorldState.nearest_bed(player.global_position)
	var pos: Vector2 = bed if bed != null else Iso.tile_center(START_TILE)
	chunks.load_around_now(pos)
	director.clear_near(pos, 500.0)
	player.respawn_at(pos)
	_camera.reset_smoothing()


func _on_npc_requested(id: String, role: String, pos: Vector2) -> void:
	if Net.is_client() or events_director == null:
		return  # en coop, c'est l'hôte qui fait vivre les camps
	var existing: Variant = _npcs.get(id)
	if is_instance_valid(existing) and not (existing as Node).is_queued_for_deletion():
		return
	if WorldState.is_removed(id):
		return
	var s := Survivor.new()
	s.setup(role, player)
	s.npc_id = id
	s.home = pos
	s.position = pos
	if role == "hostile":
		s.display_name = "Pillard"
	entities.add_child(s)
	_npcs[id] = s


## Compagnon fidèle (ou pas...) rechargé depuis la sauvegarde.
func spawn_companion(data: Dictionary) -> Survivor:
	var s := Survivor.new()
	s.setup("ally", player)
	s.from_data(data)
	entities.add_child(s)
	return s


func companions_to_data() -> Array:
	var result: Array = []
	for s: Node in get_tree().get_nodes_in_group("survivors"):
		if s is Survivor and s.faction == "ally" and not s.is_dead and not s.puppet:
			result.append(s.to_data())
	return result


func spawn_vehicle(id: String) -> void:
	if _vehicles.has(id) or not WorldState.vehicles.has(id):
		return
	var v := Vehicle.new()
	v.setup(id, chunks)
	entities.add_child(v)
	_vehicles[id] = v


## Cadavre ou sac de butin au sol. Son contenu vit dans WorldState (sauvegardé).
func spawn_loot(kind: String, pos: Vector2, items: Array) -> void:
	if items.is_empty():
		return
	var id := WorldState.new_id(kind)
	WorldState.loose_containers[id] = {"kind": kind, "pos": pos}
	spawn_loose_container(id, kind, pos, items)
	Net.loose_added(id, kind, pos, items)


func spawn_loose_container(id: String, kind: String, pos: Vector2, items: Array = []) -> void:
	var box := LootContainer.new()
	box.kind = kind
	box.object_id = id
	box.preset_items = items
	box.position = pos
	entities.add_child(box)
