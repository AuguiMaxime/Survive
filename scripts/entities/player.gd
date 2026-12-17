class_name Player
extends CharacterBody2D
## Le survivant. Il ne lit pas lui-même les entrées : un PlayerController
## remplit `move_input` et appelle ses actions. Un joueur distant (coop) pourra
## donc être piloté par le réseau sans toucher à cette classe.

signal died
signal respawned
signal sleep_changed(sleeping: bool)
signal equipment_changed

const SPEED := 150.0
const REACH := 72.0
## Les déplacements verticaux sont un peu plus lents à l'écran (perspective iso).
const ISO_Y := 0.7

var stats: SurvivalStats
var inventory := Inventory.new(20)
var equipped_index := -1
var move_input := Vector2.ZERO
var facing := Vector2(0, 1)
var is_dead := false
var is_sleeping := false
var interact_target: Node2D = null
## Coop : joueur d'une autre machine (0 = joueur local). Il est affiché ici,
## mais c'est sa machine qui le pilote.
var remote_peer := 0
var net_name := ""
var shirt_color := Color(0.22, 0.42, 0.75)
var _net_pos := Vector2.ZERO
var _net_gun := false
## Véhicule conduit (null = à pied).
var vehicle: Node2D = null
var _saved_layers := Vector2i.ZERO
var _net_driving := false

var _attack_cd := 0.0
var _swing := 0.0
var _hit_flash := 0.0
var _walk_anim := 0.0
var _light: PointLight2D
var _tracers: Array = []
var _tracer_time := 0.0


func _ready() -> void:
	add_to_group("players")
	collision_layer = 2
	collision_mask = 1 | 4
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	shape.shape = circle
	add_child(shape)

	stats = SurvivalStats.new()
	stats.name = "Stats"
	add_child(stats)
	stats.died.connect(_on_died)
	_add_light()
	if remote_peer != 0:
		stats.set_process(false)
		_net_pos = position


## Coop : état envoyé par la machine du joueur distant.
func apply_net_state(pos: Vector2, new_facing: Vector2, dead: bool, sleeping: bool, gun: bool, driving := false) -> void:
	_net_driving = driving
	_net_pos = pos
	facing = new_facing
	is_dead = dead
	is_sleeping = sleeping
	_net_gun = gun


## XP d'une victime : au joueur local, ou envoyée au joueur distant qui a tué.
static func give_xp(attacker: Node, amount: int) -> void:
	if attacker is Player and attacker.remote_peer != 0:
		Net.give_xp(attacker.remote_peer, amount)
	elif attacker is Player:
		Progression.add_xp(amount)


## Texture de halo lumineux partagée (joueur, feux de camp).
static func make_light_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 0.95, 0.8, 1))
	gradient.set_color(1, Color(1, 0.95, 0.8, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	return tex


func _add_light() -> void:
	_light = PointLight2D.new()
	_light.texture = make_light_texture()
	_light.texture_scale = 2.5
	_light.energy = 0.0
	_light.position = Vector2(0, -20)
	add_child(_light)


## 0 = pas de lumière (jour), 1 = pleine lumière (nuit).
func set_light_strength(strength: float) -> void:
	_light.energy = strength * 0.9
	_light.visible = strength > 0.01


func _physics_process(delta: float) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_swing = maxf(0.0, _swing - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_tracer_time = maxf(0.0, _tracer_time - delta)
	queue_redraw()
	if remote_peer != 0:
		var step := _net_pos - global_position
		if step.length() > 300.0:
			global_position = _net_pos
		else:
			global_position += step * minf(1.0, delta * 12.0)
		if step.length() > 1.0:
			_walk_anim += delta * 12.0
		return
	if vehicle != null:
		velocity = Vector2.ZERO
		global_position = vehicle.global_position
		return
	if is_dead:
		velocity = Vector2.ZERO
		return
	if is_sleeping:
		velocity = Vector2.ZERO
		if stats.fatigue <= 0.0:
			wake_up()
		return

	var dir := move_input.limit_length(1.0)
	if dir.length() > 0.1:
		interact_target = null
	elif interact_target != null:
		dir = _walk_to_interact_target()

	velocity = Vector2(dir.x, dir.y * ISO_Y) * SPEED * stats.speed_multiplier()
	if dir.length() > 0.1:
		facing = dir.normalized()
		_walk_anim += delta * 12.0
	move_and_slide()


func _walk_to_interact_target() -> Vector2:
	if not is_instance_valid(interact_target):
		interact_target = null
		return Vector2.ZERO
	var to := interact_target.global_position - global_position
	if to.length() <= REACH:
		var target := interact_target
		interact_target = null
		facing = to.normalized()
		target.call("interact", self)
		return Vector2.ZERO
	return to.normalized()


## Marche jusqu'à l'objet touché puis l'utilise.
func set_interact_target(target: Node2D) -> void:
	if is_dead or is_sleeping:
		return
	interact_target = target


# --- Combat -----------------------------------------------------------------

func get_weapon() -> Dictionary:
	var slot: Variant = inventory.get_slot(equipped_index)
	if slot != null:
		var def := ItemDB.get_item(slot["id"])
		if def.get("kind") == "weapon":
			return def
	equipped_index = -1
	return ItemDB.FISTS


## Attaque la cible la plus proche (ennemis en priorité, puis arbres).
## Arme à feu : il faut des munitions, le tir fait du bruit.
func try_attack() -> void:
	if not _can_attack():
		return
	var weapon := get_weapon()
	if weapon.has("ammo"):
		_shoot(weapon)
		return
	_start_attack(weapon)
	var target := _find_attack_target(weapon["range"])
	if target != null:
		_hit(target, weapon)


func _shoot(weapon: Dictionary) -> void:
	var ammo_id: String = weapon["ammo"]
	if inventory.count_of(ammo_id) <= 0:
		_attack_cd = 0.5
		Sfx.play("click")
		Events.toast.emit("Plus de %s !" % ItemDB.get_item(ammo_id)["name"])
		return
	var targets := _find_shot_targets(weapon["range"], int(weapon.get("spread", 1)))
	if targets.is_empty():
		_attack_cd = 0.2
		return
	_attack_cd = weapon["cooldown"]
	inventory.remove_item(ammo_id, 1)
	Sfx.play("shotgun" if weapon.get("spread", 1) > 1 else "pistol", global_position)
	_tracers.clear()
	for target: Node2D in targets:
		_tracers.append(target.global_position + Vector2(0, -24) - global_position)
		target.call("take_hit", float(weapon["damage"]) / sqrt(float(targets.size())), self)
	_tracer_time = 0.07
	facing = (targets[0].global_position - global_position).normalized()
	Events.noise.emit(global_position, float(weapon.get("noise", 600.0)))
	_wear_weapon()


## Cibles d'un tir : l'ennemi le plus proche, plus (fusil à pompe) ceux
## qui sont dans le même cône.
func _find_shot_targets(attack_range: float, max_targets: int) -> Array:
	var enemies: Array = []
	for node: Node2D in get_tree().get_nodes_in_group("damageable"):
		if node is TreeObject:
			continue
		var d := global_position.distance_to(node.global_position)
		if d <= attack_range:
			enemies.append([d, node])
	if enemies.is_empty():
		return []
	enemies.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var first: Node2D = enemies[0][1]
	var aim := (first.global_position - global_position).normalized()
	var result: Array = [first]
	for i in range(1, enemies.size()):
		if result.size() >= max_targets:
			break
		var node: Node2D = enemies[i][1]
		if aim.angle_to((node.global_position - global_position).normalized()) < 0.45:
			result.append(node)
	return result


## Frappe une cible précise (ex. arbre touché à l'écran).
func try_attack_target(target: Node2D) -> void:
	if not _can_attack():
		return
	var weapon := get_weapon()
	if global_position.distance_to(target.global_position) > float(weapon["range"]) + 20.0:
		return
	_start_attack(weapon)
	_hit(target, weapon)


func _can_attack() -> bool:
	return not is_dead and not is_sleeping and vehicle == null and _attack_cd <= 0.0


## Flèche vers le largage de ravitaillement le plus proche (s'il est loin).
func _draw_supply_arrow() -> void:
	if remote_peer != 0:
		return
	var best: Node2D = null
	var best_dist := 2500.0
	for drop: Node2D in get_tree().get_nodes_in_group("supply_drops"):
		var d := global_position.distance_to(drop.global_position)
		if d < best_dist:
			best_dist = d
			best = drop
	if best == null or best_dist < 160.0:
		return
	var dir := (best.global_position - global_position).normalized()
	var tip := Vector2(0, -20) + dir * 56.0
	var side := dir.orthogonal() * 7.0
	draw_colored_polygon(PackedVector2Array([tip, tip - dir * 14.0 + side, tip - dir * 14.0 - side]), Color(1.0, 0.75, 0.2, 0.9))


# --- Véhicule -----------------------------------------------------------------

func enter_vehicle(v: Node2D) -> void:
	vehicle = v
	interact_target = null
	_saved_layers = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0


func exit_vehicle(pos: Vector2) -> void:
	vehicle = null
	global_position = pos
	collision_layer = _saved_layers.x
	collision_mask = _saved_layers.y


func _start_attack(weapon: Dictionary) -> void:
	_attack_cd = weapon["cooldown"]
	_swing = 0.18
	Sfx.play("swing", global_position, -6.0)


func _hit(target: Node2D, weapon: Dictionary) -> void:
	facing = (target.global_position - global_position).normalized()
	target.call("take_hit", float(weapon["damage"]), self)
	if target is TreeObject:
		Sfx.play("chop", target.global_position)
	else:
		Sfx.play("hit", target.global_position)
		_wear_weapon()


func _find_attack_target(attack_range: float) -> Node2D:
	var best: Node2D = null
	var best_score := INF
	for node: Node2D in get_tree().get_nodes_in_group("damageable"):
		var d := global_position.distance_to(node.global_position)
		if d > attack_range:
			continue
		var score := d
		if node is TreeObject:
			score += 10000.0
		elif node is Animal:
			score += 500.0
		if score < best_score:
			best_score = score
			best = node
	return best


func _wear_weapon() -> void:
	var slot: Variant = inventory.get_slot(equipped_index)
	if slot == null:
		return
	slot["durability"] = int(slot["durability"]) - 1
	if int(slot["durability"]) <= 0:
		Events.toast.emit("%s s'est cassé(e) !" % ItemDB.get_item(slot["id"])["name"])
		inventory.remove_from(equipped_index, 1)
		equipped_index = -1
		equipment_changed.emit()
	else:
		inventory.changed.emit()


func take_damage(amount: float, _attacker: Node2D = null) -> void:
	if is_dead:
		return
	if remote_peer != 0:
		Net.damage_remote_player(remote_peer, amount)
		return
	if vehicle != null:
		amount *= 0.3  # la carrosserie protège
	_hit_flash = 0.2
	Sfx.play("hurt", global_position, -2.0, 0.35)
	if is_sleeping:
		wake_up()
		Events.toast.emit("Vous êtes attaqué !")
	stats.damage(amount)


# --- Objets -----------------------------------------------------------------

## Consomme ou équipe l'objet d'une case.
func use_slot(index: int) -> void:
	var slot: Variant = inventory.get_slot(index)
	if slot == null or is_dead:
		return
	var def := ItemDB.get_item(slot["id"])
	match def.get("kind"):
		"consumable":
			stats.apply(def["use"])
			inventory.remove_from(index, 1)
			Sfx.play("eat")
			var risk: Dictionary = def.get("risk", {})
			if not risk.is_empty() and randf() < float(risk["chance"]):
				var effects := risk.duplicate()
				effects.erase("chance")
				stats.apply(effects)
				Events.toast.emit("Beurk... vous avez mal au ventre.")
			else:
				Events.toast.emit("%s utilisé(e)" % def["name"])
		"weapon":
			equipped_index = -1 if equipped_index == index else index
			equipment_changed.emit()
			Events.toast.emit("Arme : %s" % get_weapon()["name"])
		_:
			Events.toast.emit("Matériau : servira à fabriquer et construire")


func drop_slot(index: int) -> void:
	var slot: Variant = inventory.get_slot(index)
	if slot == null:
		return
	if index == equipped_index:
		equipped_index = -1
		equipment_changed.emit()
	inventory.remove_from(index, int(slot["count"]))


# --- Sommeil, mort ------------------------------------------------------------

func try_sleep() -> void:
	if is_dead or is_sleeping:
		return
	if stats.fatigue < 25.0:
		Events.toast.emit("Vous n'êtes pas assez fatigué pour dormir")
		return
	for z: Node2D in get_tree().get_nodes_in_group("zombies"):
		if z.global_position.distance_to(global_position) < 350.0:
			Events.toast.emit("Impossible de dormir, des zombies rôdent")
			return
	is_sleeping = true
	stats.sleeping = true
	interact_target = null
	# En coop, seul l'hôte fait avancer le temps (il le donne aux autres).
	if not Net.is_client():
		GameTime.time_scale = 30.0
	sleep_changed.emit(true)


func wake_up() -> void:
	if not is_sleeping:
		return
	is_sleeping = false
	stats.sleeping = false
	GameTime.time_scale = 1.0
	sleep_changed.emit(false)


func _on_died() -> void:
	if vehicle != null:
		vehicle.call("get_out")
	is_dead = true
	interact_target = null
	if is_sleeping:
		wake_up()
	died.emit()


func respawn_at(pos: Vector2) -> void:
	global_position = pos
	velocity = Vector2.ZERO
	is_dead = false
	equipped_index = -1
	stats.reset_for_respawn()
	respawned.emit()


# --- Sauvegarde --------------------------------------------------------------

func to_data() -> Dictionary:
	return {
		"position": [global_position.x, global_position.y + (40.0 if vehicle != null else 0.0)],
		"stats": stats.to_data(),
		"inventory": inventory.to_data(),
		"equipped": equipped_index,
	}


func from_data(data: Dictionary) -> void:
	global_position = WorldState.data_to_vec(data.get("position", [0, 0]))
	stats.from_data(data.get("stats", {}))
	inventory.from_data(data.get("inventory", []))
	if inventory.size() < 20:
		var slots := inventory.to_data()
		slots.resize(20)
		inventory.from_data(slots)
	equipped_index = int(data.get("equipped", -1))
	get_weapon()  # remet à -1 si la case n'est plus une arme
	equipment_changed.emit()


# --- Dessin provisoire (placeholder) ---------------------------------------

func _draw() -> void:
	if vehicle != null or _net_driving:
		return  # dans le véhicule
	CharacterArt.draw_shadow(self, 14.0)
	if is_dead:
		draw_rect(Rect2(-18, -8, 36, 12), Color(0.35, 0.1, 0.1))
		return
	if is_sleeping:
		draw_rect(Rect2(-17, -15, 34, 14), CharacterArt.OUTLINE)
		draw_rect(Rect2(-16, -14, 32, 12), Color(0.25, 0.45, 0.8))
		draw_circle(Vector2(-16, -10), 7.0, Color(0.93, 0.78, 0.63))
		return
	var weapon := get_weapon()
	if remote_peer != 0:
		var font := ThemeDB.fallback_font
		draw_string_outline(font, Vector2(-60, -58), net_name, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, 4, Color.BLACK)
		draw_string(font, Vector2(-60, -58), net_name, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(0.6, 0.85, 1.0))
	CharacterArt.draw_humanoid(self, {
		"shirt": shirt_color, "pants": Color(0.2, 0.22, 0.3),
		"hair": Color(0.3, 0.2, 0.1), "facing": facing, "walk": _walk_anim,
		"flash": _hit_flash > 0.0, "backpack": true, "gun": weapon.has("ammo") or _net_gun,
	})
	_draw_supply_arrow()
	if _tracer_time > 0.0:
		for tracer: Vector2 in _tracers:
			draw_line(Vector2(0, -26), tracer, Color(1.0, 0.9, 0.5, 0.9), 2.0)
		draw_circle(Vector2(0, -26) + facing * 24.0, 5.0, Color(1.0, 0.8, 0.3))
	if _swing > 0.0:
		var reach: float = weapon["range"] * 0.6
		var angle := facing.angle()
		draw_arc(Vector2(0, -20), reach, angle - 0.9, angle + 0.9, 12, Color(1, 1, 1, 0.6), 3.0)


