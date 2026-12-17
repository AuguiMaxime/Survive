extends Node
## Coop en réseau local (ENet). L'hôte fait tourner le monde : zombies, gibier,
## survivants, événements, heure et météo. Chaque joueur pilote son propre
## personnage chez lui et envoie sa position aux autres.
## Les changements du monde (arbre coupé, construction, coffre...) sont appliqués
## localement puis envoyés à tous : chacun garde le même WorldState.
## Toutes les RPC passent par ce nœud (/root/Net, même chemin partout).

signal status_changed(text: String)
signal joined

const PORT := 24680
const MAX_PLAYERS := 4
const STATE_INTERVAL := 1.0 / 15.0
const ENTITY_INTERVAL := 0.1
const TIME_INTERVAL := 1.0
const SHIRTS := [Color(0.22, 0.42, 0.75), Color(0.85, 0.6, 0.15), Color(0.6, 0.25, 0.7), Color(0.2, 0.6, 0.55)]

enum Role { OFFLINE, HOST, CLIENT }

var role := Role.OFFLINE
var game: Node = null
## Position de l'hôte reçue à la connexion (point d'arrivée du client).
var host_spawn := Vector2.ZERO
var last_ip := "192.168.1.10"
## Les tests lancent la scène de jeu eux-mêmes.
var auto_start_game := true

var _next_net_id := 0
## net_id -> nœud (zombies, animaux, survivants) chez l'hôte comme chez le client.
var _entities := {}
## peer id -> Player distant.
var _remote_players := {}
var _applying := false
var _watched_inventories := {}
var _state_timer := 0.0
var _entity_timer := 0.0
var _time_timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func() -> void: status_changed.emit("Connecté, réception du monde..."))
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	WorldState.object_removed.connect(_on_object_removed)
	WorldState.structure_added.connect(_on_structure_added)
	WorldState.structure_removed.connect(_on_structure_removed)
	WorldState.container_stored.connect(_watch_inventory)
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		last_ip = str(cfg.get_value("coop", "last_ip", last_ip))


func is_online() -> bool:
	return role != Role.OFFLINE


func is_host() -> bool:
	return role == Role.HOST


func is_client() -> bool:
	return role == Role.CLIENT


func my_id() -> int:
	return multiplayer.get_unique_id() if is_online() else 1


func next_net_id() -> int:
	_next_net_id += 1
	return _next_net_id


# --- Connexion -------------------------------------------------------------------

## Ouvre la partie en cours aux autres joueurs du réseau local.
func host(port: int = PORT) -> Error:
	if is_online():
		return OK
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	role = Role.HOST
	return OK


func join(ip: String, port: int = PORT) -> Error:
	leave()
	last_ip = ip
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	cfg.set_value("coop", "last_ip", ip)
	cfg.save("user://settings.cfg")
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	role = Role.CLIENT
	status_changed.emit("Connexion à %s..." % ip)
	return OK


func leave() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	role = Role.OFFLINE
	_remote_players.clear()
	_entities.clear()


## Adresses IPv4 du réseau local, à donner aux amis.
func local_addresses() -> Array:
	var result: Array = []
	for address: String in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254"):
			result.append(address)
	result.sort_custom(func(a: String, b: String) -> bool: return a.begins_with("192.168") and not b.begins_with("192.168"))
	return result


func player_count() -> int:
	return 1 + _remote_players.size() if is_online() else 1


func _on_peer_connected(id: int) -> void:
	if not is_host() or id == 1:
		return
	var host_pos: Vector2 = game.player.global_position if game != null else Vector2.ZERO
	var snapshot := {
		"world": WorldState.to_data(),
		"time": GameTime.to_data(),
		"weather": Weather.to_data(),
		"spawn": [host_pos.x, host_pos.y],
	}
	_receive_world.rpc_id(id, var_to_bytes(snapshot).compress(FileAccess.COMPRESSION_ZSTD), var_to_bytes(snapshot).size())
	Events.toast.emit("Un survivant a rejoint la partie")


func _on_peer_disconnected(id: int) -> void:
	var node: Node = _remote_players.get(id)
	_remote_players.erase(id)
	if node != null and is_instance_valid(node):
		node.queue_free()
		Events.toast.emit("Un survivant a quitté la partie")


func _on_connection_failed() -> void:
	leave()
	status_changed.emit("Connexion impossible. Vérifiez l'adresse et le Wi-Fi.")


func _on_server_disconnected() -> void:
	leave()
	status_changed.emit("L'hôte a fermé la partie.")
	if game != null:
		Events.toast.emit("L'hôte a fermé la partie")
		SaveManager.go_to_menu()


@rpc("authority", "call_remote", "reliable")
func _receive_world(packed: PackedByteArray, size: int) -> void:
	var snapshot: Dictionary = bytes_to_var(packed.decompress(size, FileAccess.COMPRESSION_ZSTD))
	_applying = true
	WorldState.from_data(snapshot.get("world", {}))
	_applying = false
	GameTime.from_data(snapshot.get("time", {}))
	Weather.from_data(snapshot.get("weather", {}))
	host_spawn = WorldState.data_to_vec(snapshot.get("spawn", [0, 0]))
	# Le personnage du client (niveau, sac...) est gardé chez lui, par monde.
	SaveManager.prepare_coop_client(WorldState.world_seed)
	for id: String in WorldState.containers:
		_watch_inventory(id, WorldState.containers[id])
	joined.emit()
	if auto_start_game:
		SaveManager.start_game()


# --- Partie ------------------------------------------------------------------------

func attach_game(g: Node) -> void:
	game = g
	for id: String in WorldState.containers:
		_watch_inventory(id, WorldState.containers[id])


func detach_game(g: Node) -> void:
	if game == g:
		game = null
		_remote_players.clear()
		_entities.clear()
		if is_client():
			leave()


func _process(delta: float) -> void:
	if not is_online() or game == null or not is_instance_valid(game) or game.player == null:
		return
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state_timer = STATE_INTERVAL
		var p: Player = game.player
		_player_state.rpc(p.global_position, p.facing, p.is_dead, p.is_sleeping, p.get_weapon().has("ammo"), p.vehicle != null)
	if is_host():
		_entity_timer -= delta
		if _entity_timer <= 0.0:
			_entity_timer = ENTITY_INTERVAL
			_entities_state.rpc(_collect_entities())
		_time_timer -= delta
		if _time_timer <= 0.0:
			_time_timer = TIME_INTERVAL
			_time_state.rpc(GameTime.to_data(), Weather.to_data())


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _player_state(pos: Vector2, facing: Vector2, dead: bool, sleeping: bool, gun: bool, driving: bool) -> void:
	if game == null:
		return
	var id := multiplayer.get_remote_sender_id()
	var remote: Player = _remote_players.get(id)
	if remote == null or not is_instance_valid(remote):
		remote = Player.new()
		remote.remote_peer = id
		remote.net_name = "Hôte" if id == 1 else "Joueur %d" % (_remote_players.size() + 2)
		remote.shirt_color = SHIRTS[(_remote_players.size() + 1) % SHIRTS.size()]
		remote.position = pos
		game.entities.add_child(remote)
		_remote_players[id] = remote
	remote.apply_net_state(pos, facing, dead, sleeping, gun, driving)


func remote_player(peer: int) -> Player:
	return _remote_players.get(peer)


## Les zombies (de l'hôte) frappent un joueur distant : on le prévient.
func damage_remote_player(peer: int, amount: float) -> void:
	_take_damage.rpc_id(peer, amount)


@rpc("authority", "call_remote", "reliable")
func _take_damage(amount: float) -> void:
	if game != null:
		game.player.take_damage(amount)


func give_xp(peer: int, amount: int) -> void:
	_give_xp.rpc_id(peer, amount)


@rpc("authority", "call_remote", "reliable")
func _give_xp(amount: int) -> void:
	Progression.add_xp(amount)


# --- Zombies, gibier, survivants (l'hôte décide, les clients affichent) -----------

func register_entity(node: Node) -> void:
	_entities[node.get("net_id")] = node


func unregister_entity(node: Node) -> void:
	if _entities.get(node.get("net_id")) == node:
		_entities.erase(node.get("net_id"))


func _collect_entities() -> Array:
	var result: Array = []
	for id: int in _entities:
		var node: Node2D = _entities[id]
		if not is_instance_valid(node):
			continue
		var p := node.global_position
		if node is Zombie:
			result.append(["z", id, node.type_id, p, node.hp])
		elif node is Animal:
			result.append(["a", id, node.type_id, p, node.hp])
		elif node is Survivor:
			result.append(["s", id, node.faction, p, node.hp, node.display_name])
	return result


@rpc("authority", "call_remote", "unreliable_ordered")
func _entities_state(list: Array) -> void:
	if game == null:
		return
	var seen := {}
	for e: Array in list:
		var id: int = e[1]
		seen[id] = true
		var node: Node2D = _entities.get(id)
		if node == null or not is_instance_valid(node):
			node = _make_puppet(e)
			if node == null:
				continue
		node.call("apply_net_state", e)
	for id: int in _entities.keys():
		if not seen.has(id):
			var node: Node = _entities[id]
			_entities.erase(id)
			if is_instance_valid(node):
				node.queue_free()


func _make_puppet(e: Array) -> Node2D:
	var node: Node2D
	match e[0]:
		"z":
			var z := Zombie.new()
			z.setup(e[2])
			node = z
		"a":
			var a := Animal.new()
			a.setup(e[2])
			node = a
		"s":
			var s := Survivor.new()
			s.faction = e[2]
			s.display_name = e[5]
			node = s
		_:
			return null
	node.set("puppet", true)
	node.set("net_id", e[1])
	node.position = e[3]
	game.entities.add_child(node)
	_entities[e[1]] = node
	return node


## Un client frappe un zombie / animal / pillard : c'est l'hôte qui applique.
func hit_entity(net_id: int, damage: float) -> void:
	_hit_entity.rpc_id(1, net_id, damage)


@rpc("any_peer", "call_remote", "reliable")
func _hit_entity(net_id: int, damage: float) -> void:
	var node: Node = _entities.get(net_id)
	var attacker: Player = _remote_players.get(multiplayer.get_remote_sender_id())
	if node == null or not is_instance_valid(node) or attacker == null:
		return
	node.call("take_hit", damage, attacker)


@rpc("authority", "call_remote", "unreliable_ordered")
func _time_state(time: Dictionary, weather: Dictionary) -> void:
	GameTime.sync_from(time)
	if str(weather.get("state", "")) != Weather.state:
		Weather.from_data(weather)


# --- Changements du monde (tout le monde envoie, tout le monde applique) ----------

func _on_object_removed(id: String) -> void:
	if is_online() and not _applying:
		_object_removed.rpc(id)


@rpc("any_peer", "call_remote", "reliable")
func _object_removed(id: String) -> void:
	_applying = true
	WorldState.mark_removed(id)
	_applying = false
	if game == null:
		return
	for node: Node in get_tree().get_nodes_in_group("damageable"):
		if node is TreeObject and node.object_id == id:
			node.queue_free()


func _on_structure_added(entry: Dictionary) -> void:
	if is_online() and not _applying:
		_structure_added.rpc(_entry_to_net(entry))


@rpc("any_peer", "call_remote", "reliable")
func _structure_added(data: Dictionary) -> void:
	_applying = true
	var entry := WorldState.insert_structure(data["id"], data["type"], data["tile"], data["hp"], data["data"])
	_applying = false
	if game != null:
		var chunk: Chunk = game.chunks.get_chunk_at_tile(entry["tile"])
		if chunk != null:
			chunk.add_structure_node(entry)


func _on_structure_removed(id: String, tile: Vector2i) -> void:
	if is_online() and not _applying:
		_structure_removed.rpc(id, tile)


@rpc("any_peer", "call_remote", "reliable")
func _structure_removed(id: String, tile: Vector2i) -> void:
	_applying = true
	WorldState.remove_structure(id, tile)
	_applying = false
	var node := _structure_node(id)
	if node != null:
		node.queue_free()


## Points de vie, porte ouverte, munitions, eau...
func structure_updated(entry: Dictionary) -> void:
	if is_online() and not _applying:
		_structure_updated.rpc(_entry_to_net(entry))


@rpc("any_peer", "call_remote", "reliable")
func _structure_updated(data: Dictionary) -> void:
	var entry := WorldState.structure_at(data["tile"])
	if entry.is_empty() or entry["id"] != data["id"]:
		return
	entry["hp"] = data["hp"]
	entry["data"] = data["data"]
	var node := _structure_node(data["id"])
	if node != null:
		node.entry = entry
		node.refresh_from_entry()


func _structure_node(id: String) -> Structure:
	for node: Node in get_tree().get_nodes_in_group("structures"):
		if node is Structure and node.entry.get("id") == id:
			return node
	return null


func _entry_to_net(entry: Dictionary) -> Dictionary:
	return {"id": entry["id"], "type": entry["type"], "tile": entry["tile"],
		"hp": entry["hp"], "data": entry["data"].duplicate(true)}


func _watch_inventory(id: String, inventory: Inventory) -> void:
	var key := inventory.get_instance_id()
	if _watched_inventories.has(key):
		return
	_watched_inventories[key] = true
	inventory.changed.connect(func() -> void:
		if is_online() and not _applying:
			_container_changed.rpc(id, inventory.to_data()))


@rpc("any_peer", "call_remote", "reliable")
func _container_changed(id: String, slots: Array) -> void:
	_applying = true
	var inventory := WorldState.get_container(id)
	if inventory == null:
		inventory = Inventory.new(slots.size())
		WorldState.store_container(id, inventory)
	inventory.from_data(slots)
	_applying = false


## Véhicule conduit par le joueur local : position envoyée aux autres.
func vehicle_moved(id: String, pos: Vector2, facing: Vector2, fuel: float) -> void:
	if is_online():
		_vehicle_moved.rpc(id, pos, facing, fuel)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _vehicle_moved(id: String, pos: Vector2, facing: Vector2, fuel: float) -> void:
	if not WorldState.vehicles.has(id):
		return
	var v: Dictionary = WorldState.vehicles[id]
	v["pos"] = pos
	v["fuel"] = fuel
	for node: Node in get_tree().get_nodes_in_group("vehicles"):
		if node.get("vehicle_id") == id:
			node.call("apply_net_state", pos, facing, fuel)


## Butin ou cadavre posé au sol.
func loose_added(id: String, kind: String, pos: Vector2, items: Array) -> void:
	if is_online() and not _applying:
		_loose_added.rpc(id, kind, pos, items)


@rpc("any_peer", "call_remote", "reliable")
func _loose_added(id: String, kind: String, pos: Vector2, items: Array) -> void:
	WorldState.loose_containers[id] = {"kind": kind, "pos": pos}
	if game != null:
		_applying = true
		game.spawn_loose_container(id, kind, pos, items)
		_applying = false
