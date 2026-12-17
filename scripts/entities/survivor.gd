class_name Survivor
extends CharacterBody2D
## Autre survivant humain, armé d'un pistolet.
## - "stranger" : vient à vous, on peut lui parler et l'emmener.
## - "ally" : vous suit et tire sur les zombies... mais un faux allié finit
##   par vous trahir (il vole un objet et vous tire dessus).
## - "hostile" : pillard, vous tire dessus à vue (seul ou dans un camp de pillards).
## - "camp" : habitant d'un camp de survivants. Défend le camp et peut vous
##   rejoindre : lui est un compagnon fidèle.
## - "trader" : marchand d'un camp, propose des échanges.
## Un compagnon (allié) reçoit des ordres : « Suis-moi » ou « Garde cet endroit ».
## Les zombies attaquent tous les survivants, alliés comme pillards.

const NAMES := ["Marc", "Julie", "Karim", "Sarah", "Léo", "Nina", "Hugo", "Inès", "Tom", "Eva", "Yanis", "Chloé"]
const SPEED := 85.0
const GUN_RANGE := 300.0
const GUN_DAMAGE := 11.0
const GUN_COOLDOWN := 0.9
const ACCURACY := 0.65
const DESPAWN_DISTANCE := 2200.0
const MAX_HP := 70.0
const SHIRTS := {
	"hostile": Color(0.62, 0.2, 0.18), "ally": Color(0.28, 0.55, 0.4), "stranger": Color(0.45, 0.45, 0.4),
	"camp": Color(0.3, 0.45, 0.6), "trader": Color(0.75, 0.6, 0.2),
}
const LABEL_COLORS := {
	"hostile": Color(1, 0.5, 0.45), "ally": Color(0.6, 1, 0.7), "stranger": Color(0.85, 0.85, 0.8),
	"camp": Color(0.6, 0.8, 1.0), "trader": Color(1.0, 0.85, 0.4),
}
const HOME_RADIUS := 160.0
const LEASH := 650.0
## Échanges possibles chez les marchands : [donner, nombre, recevoir, nombre].
const TRADES := [
	["scrap", 6, "ammo_9mm", 8],
	["cloth", 4, "bandage", 1],
	["canned_food", 2, "water", 3],
	["wood", 10, "canned_food", 2],
	["scrap", 8, "shells", 4],
	["raw_meat", 3, "cooked_meat", 2],
	["ammo_9mm", 16, "fuel", 1],
	["scrap", 12, "pistol", 1],
	["bandage", 2, "shells", 4],
	["water", 3, "soda", 3],
]

var faction := "hostile"
var display_name := "Pillard"
## Faux allié : trahira tôt ou tard.
var traitor := false
var hp := 70.0
var is_dead := false
var player: Player
## Point d'attache (camp, poste de garde). Vector2.INF = aucun.
var home := Vector2.INF
## Ordre d'un compagnon : "follow" (suit le joueur) ou "guard" (reste à home).
var mode := "follow"
## Id du personnage dans le monde (habitants de camps) : mort = retiré pour de bon.
var npc_id := ""

var _target: Node2D = null
var _cooldown := 0.0
var _hit_flash := 0.0
var _tracer := Vector2.ZERO
var _tracer_time := 0.0
var _betray_in := 0.0
var _stolen: Array = []
var _wander := Vector2.ZERO
var _wander_timer := 0.0
var _leaving := false
var _anim := 0.0
var net_id := 0
var puppet := false
var _net_pos := Vector2.ZERO


func setup(survivor_faction: String, p: Player) -> void:
	faction = survivor_faction
	player = p
	display_name = NAMES[randi() % NAMES.size()]
	if faction == "hostile":
		display_name = "Pillard"
	# Les inconnus croisés en route sont souvent des traîtres ; les gens des camps, jamais.
	traitor = faction == "stranger" and randf() < 0.6


func _ready() -> void:
	add_to_group("survivors")
	collision_layer = 2
	collision_mask = 1 | 4
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	shape.shape = circle
	add_child(shape)
	_apply_faction()
	if not puppet:
		net_id = Net.next_net_id()
		GameTime.hour_changed.connect(_on_hour)
	else:
		remove_from_group("interactable")
		remove_from_group("survivors")
	_net_pos = position
	Net.register_entity(self)


func _exit_tree() -> void:
	Net.unregister_entity(self)


## Compagnon sauvegardé avec la partie.
func to_data() -> Dictionary:
	return {
		"name": display_name, "pos": [global_position.x, global_position.y], "hp": hp,
		"mode": mode, "home": [home.x, home.y] if home != Vector2.INF else null,
		"traitor": traitor, "betray_in": _betray_in,
	}


func from_data(data: Dictionary) -> void:
	faction = "ally"
	display_name = str(data.get("name", display_name))
	position = WorldState.data_to_vec(data.get("pos"))
	hp = float(data.get("hp", MAX_HP))
	mode = str(data.get("mode", "follow"))
	home = WorldState.data_to_vec(data["home"]) if data.get("home") != null else Vector2.INF
	traitor = bool(data.get("traitor", false))
	_betray_in = float(data.get("betray_in", 3.0))


func apply_net_state(e: Array) -> void:
	_net_pos = e[3]
	if float(e[4]) < hp:
		_hit_flash = 0.15
	hp = e[4]
	if faction != e[2]:
		faction = e[2]
		_apply_faction()
		remove_from_group("interactable")
	display_name = e[5]


func _apply_faction() -> void:
	if faction == "hostile":
		add_to_group("damageable")
		remove_from_group("interactable")
	else:
		add_to_group("interactable")
		remove_from_group("damageable")


func is_hostile() -> bool:
	return faction == "hostile"


# --- Dialogue ---------------------------------------------------------------

func interact(_who: Player) -> void:
	match faction:
		"stranger":
			Events.dialog_requested.emit(
				"%s : « Hé, ne tire pas ! Je suis seul depuis des semaines... À deux, on tiendrait plus longtemps, non ? »" % display_name,
				[["Viens avec moi", recruit], ["Passe ton chemin", leave]])
		"ally":
			var order: Array = ["Garde cet endroit", guard_here] if mode == "follow" else ["Suis-moi", follow_me]
			Events.dialog_requested.emit(
				"%s : « %s »  (santé %d/%d)" % [display_name, "Je te couvre." if mode == "follow" else "Je tiens la position.", int(hp), int(MAX_HP)],
				[order, ["Continue", func() -> void: pass], ["Nos routes se séparent", leave]])
		"camp":
			Events.dialog_requested.emit(
				"%s : « Bienvenue au camp. Ici, on s'entraide. Si tu as besoin d'un coup de main dehors, je peux venir. »" % display_name,
				[["Rejoins-moi", recruit], ["À plus tard", func() -> void: pass]])
		"trader":
			_show_trades()


## Les échanges proposés dépendent du marchand (toujours les mêmes pour lui).
func trades() -> Array:
	var result: Array = []
	var start := absi(hash(npc_id if npc_id != "" else display_name))
	for i in 4:
		result.append(TRADES[(start + i * 3) % TRADES.size()])
	return result


func _show_trades() -> void:
	var options: Array = []
	for trade: Array in trades():
		var give := ItemDB.get_item(trade[0])
		var get_item := ItemDB.get_item(trade[2])
		options.append(["%d %s → %d %s" % [trade[1], give["name"], trade[3], get_item["name"]], do_trade.bind(trade)])
	options.append(["Au revoir", func() -> void: pass])
	Events.dialog_requested.emit("%s, marchand : « Tout se troque. Qu'est-ce que tu as ? »" % display_name, options)


func do_trade(trade: Array) -> bool:
	if player.inventory.count_of(trade[0]) < int(trade[1]):
		Events.toast.emit("Il vous faut %d %s" % [trade[1], ItemDB.get_item(trade[0])["name"]])
		_show_trades.call_deferred()
		return false
	player.inventory.remove_item(trade[0], int(trade[1]))
	var left := player.inventory.add_item(trade[2], int(trade[3]))
	if left > 0:
		Events.loot_dropped.emit(player.global_position, [{"id": trade[2], "count": left}])
	Events.toast.emit("Échange fait : +%d %s" % [trade[3], ItemDB.get_item(trade[2])["name"]])
	Sfx.play("pickup")
	_show_trades.call_deferred()
	return true


func guard_here() -> void:
	mode = "guard"
	home = global_position
	Events.toast.emit("%s garde cet endroit" % display_name)


func follow_me() -> void:
	mode = "follow"
	Events.toast.emit("%s vous suit" % display_name)


func recruit() -> void:
	if npc_id != "":
		# Il quitte son camp pour de bon.
		WorldState.mark_removed(npc_id)
		npc_id = ""
	faction = "ally"
	mode = "follow"
	home = Vector2.INF
	_apply_faction()
	# Le faux allié attend son heure : quelques heures de jeu, ou que vous soyez faible.
	_betray_in = randf_range(2.0, 6.0)
	Events.toast.emit("%s vous accompagne" % display_name)


func leave() -> void:
	_leaving = true
	faction = "stranger"
	remove_from_group("interactable")
	Events.toast.emit("%s s'éloigne" % display_name)


func betray() -> void:
	faction = "hostile"
	_apply_faction()
	_target = player
	# Il se sert dans votre sac avant de tirer.
	var filled: Array = []
	for i in player.inventory.size():
		if player.inventory.get_slot(i) != null and i != player.equipped_index:
			filled.append(i)
	var stolen_text := ""
	if not filled.is_empty():
		var index: int = filled[randi() % filled.size()]
		var slot: Dictionary = player.inventory.get_slot(index)
		_stolen.append(slot.duplicate())
		stolen_text = " Il vous a volé : %s." % ItemDB.get_item(slot["id"])["name"]
		player.inventory.remove_from(index, int(slot["count"]))
	Events.toast.emit("%s vous trahit !%s" % [display_name, stolen_text])


# --- Comportement -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if puppet:
		_hit_flash = maxf(0.0, _hit_flash - delta)
		var step := _net_pos - global_position
		velocity = step * 10.0
		global_position = _net_pos if step.length() > 200.0 else global_position + step * minf(1.0, delta * 12.0)
		if step.length() > 0.5:
			_anim += delta * 10.0
		queue_redraw()
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_tracer_time = maxf(0.0, _tracer_time - delta)
	if player == null or not is_instance_valid(player):
		queue_free()
		return
	var to_player := player.global_position - global_position
	# Les compagnons restent (ils sont sauvegardés) ; les autres disparaissent au loin.
	if to_player.length() > DESPAWN_DISTANCE and faction != "ally":
		queue_free()
		return

	var dir := Vector2.ZERO
	match faction:
		"ally":
			if traitor:
				_betray_in -= GameTime.game_hours(delta)
				if _betray_in <= 0.0 or (player.stats.health < 35.0 and randf() < 0.01):
					betray()
			dir = _ally_behavior(to_player) if mode == "follow" else _stay_behavior(delta)
		"hostile":
			dir = _hostile_behavior(delta)
		"camp", "trader":
			dir = _stay_behavior(delta)
		_:
			if _leaving:
				dir = -to_player.normalized()
			elif to_player.length() > 140.0:
				dir = to_player.normalized()  # l'inconnu s'approche pour parler

	velocity = Vector2(dir.x, dir.y * Player.ISO_Y) * SPEED
	move_and_slide()
	if dir != Vector2.ZERO:
		_anim += delta * 10.0
	queue_redraw()


func _ally_behavior(to_player: Vector2) -> Vector2:
	var zombie := _nearest_in_group("zombies", GUN_RANGE)
	if zombie != null:
		_try_shoot(zombie)
	if to_player.length() > 110.0:
		return to_player.normalized()
	return Vector2.ZERO


## Reste près de son point d'attache et tire sur les zombies qui approchent.
func _stay_behavior(delta: float) -> Vector2:
	var zombie := _nearest_in_group("zombies", GUN_RANGE)
	if zombie != null:
		_try_shoot(zombie)
	if home == Vector2.INF:
		home = global_position
	var to_home := home - global_position
	if to_home.length() > HOME_RADIUS:
		return to_home.normalized()
	_wander_timer -= delta
	if _wander_timer <= 0.0:
		_wander_timer = randf_range(2.0, 5.0)
		_wander = Vector2.from_angle(randf() * TAU) if randf() < 0.4 else Vector2.ZERO
	return _wander * 0.4


func _on_hour(_hour: int) -> void:
	if faction == "ally" or faction == "camp" or faction == "trader":
		hp = minf(MAX_HP, hp + 5.0)


func _hostile_behavior(delta: float) -> Vector2:
	# Pillard d'un camp : il ne s'éloigne pas trop de chez lui.
	if home != Vector2.INF and global_position.distance_to(home) > LEASH:
		_target = null
		return (home - global_position).normalized()
	if _target == null or not is_instance_valid(_target) or _target.get("is_dead"):
		_target = null
		if not player.is_dead and global_position.distance_to(player.global_position) < 450.0:
			_target = player
		else:
			for ally: Node2D in get_tree().get_nodes_in_group("survivors"):
				if ally != self and ally.get("faction") == "ally" \
						and global_position.distance_to(ally.global_position) < 450.0:
					_target = ally
	if _target == null:
		var zombie := _nearest_in_group("zombies", 200.0)
		if zombie != null:
			_try_shoot(zombie)
		_wander_timer -= delta
		if _wander_timer <= 0.0:
			_wander_timer = randf_range(2.0, 4.0)
			_wander = Vector2.from_angle(randf() * TAU) if randf() < 0.6 else Vector2.ZERO
		return _wander * 0.5
	var to := _target.global_position - global_position
	_try_shoot(_target)
	# Garde ses distances : ni trop près, ni hors de portée.
	if to.length() > GUN_RANGE * 0.8:
		return to.normalized()
	if to.length() < 140.0:
		return -to.normalized()
	return to.normalized().orthogonal() * 0.4


func _nearest_in_group(group: String, max_range: float) -> Node2D:
	var best: Node2D = null
	var best_dist := max_range
	for node: Node2D in get_tree().get_nodes_in_group(group):
		var d := global_position.distance_to(node.global_position)
		if d < best_dist:
			best_dist = d
			best = node
	return best


func _try_shoot(target: Node2D) -> void:
	if _cooldown > 0.0 or global_position.distance_to(target.global_position) > GUN_RANGE:
		return
	if not _has_line_of_sight(target.global_position):
		return
	_cooldown = GUN_COOLDOWN * randf_range(0.8, 1.3)
	_tracer = target.global_position + Vector2(0, -24) - global_position
	_tracer_time = 0.07
	Sfx.play("pistol", global_position, -3.0)
	Events.noise.emit(global_position, 500.0)
	if randf() > ACCURACY:
		_tracer += Vector2(randf_range(-30, 30), randf_range(-20, 20))
		return
	if target is Zombie:
		target.take_hit(GUN_DAMAGE * 1.5, self)
	else:
		target.call("take_damage", GUN_DAMAGE, self)


func _has_line_of_sight(to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(global_position, to, 1)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func take_damage(amount: float, attacker: Node2D = null) -> void:
	_take(amount, attacker)


func take_hit(amount: float, attacker: Node2D) -> void:
	_take(amount, attacker)


func _take(amount: float, attacker: Node2D) -> void:
	if is_dead:
		return
	if puppet:
		_hit_flash = 0.15
		Net.hit_entity(net_id, amount)
		return
	hp -= amount
	_hit_flash = 0.15
	if attacker is Player and faction != "hostile" and faction != "trader":
		# Tirer sur un allié le rend hostile.
		faction = "hostile"
		_apply_faction()
		Events.toast.emit("%s riposte !" % display_name)
	if attacker != null and faction == "hostile" and not attacker is Zombie:
		_target = attacker
	if hp <= 0.0:
		_die(attacker)


func _die(attacker: Node2D) -> void:
	is_dead = true
	if npc_id != "":
		WorldState.mark_removed(npc_id)
	Player.give_xp(attacker, 30)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var items := ItemDB.roll_loot(0.5, rng, "bandit")
	items.append_array(_stolen)
	if not items.is_empty():
		Events.loot_dropped.emit(global_position, items)
	if faction != "hostile":
		Events.toast.emit("%s est mort." % display_name)
	queue_free()


func _draw() -> void:
	CharacterArt.draw_shadow(self, 14.0)
	var facing := Vector2(0.8, 0.4).normalized()
	if _tracer_time > 0.0:
		facing = _tracer.normalized()
	elif velocity.length() > 1.0:
		facing = velocity.normalized()
	CharacterArt.draw_humanoid(self, {
		"shirt": SHIRTS.get(faction, Color(0.28, 0.55, 0.4)),
		"pants": Color(0.25, 0.25, 0.2), "hair": Color(0.15, 0.1, 0.08),
		"facing": facing, "walk": _anim, "flash": _hit_flash > 0.0,
		"bandana": is_hostile(), "gun": true,
	})
	if _tracer_time > 0.0:
		draw_line(Vector2(0, -26), _tracer, Color(1.0, 0.85, 0.4, 0.9), 2.0)
	var font := ThemeDB.fallback_font
	var label_color: Color = LABEL_COLORS.get(faction, Color(0.6, 1, 0.7))
	draw_string_outline(font, Vector2(-60, -58), display_name, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, 4, Color.BLACK)
	draw_string(font, Vector2(-60, -58), display_name, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, label_color)


