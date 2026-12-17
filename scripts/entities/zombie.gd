class_name Zombie
extends CharacterBody2D
## Zombies : errent, repèrent les vivants (joueur, survivants), les poursuivent,
## cassent les constructions qui les bloquent et viennent voir les bruits.
## Les types sont décrits dans TYPES : ajouter un type = ajouter une entrée.

const TYPES := {
	"walker": {
		"name": "Rôdeur", "hp": 40.0, "speed": 45.0, "night_speed": 68.0,
		"damage": 8.0, "attack_cooldown": 1.1, "detect": 300.0, "scale": 1.0,
		"color": Color(0.42, 0.55, 0.35), "xp": 10, "drop_chance": 0.12, "struct_damage": 1.0,
	},
	"runner": {
		"name": "Coureur", "hp": 25.0, "speed": 95.0, "night_speed": 125.0,
		"damage": 6.0, "attack_cooldown": 0.8, "detect": 380.0, "scale": 0.9,
		"color": Color(0.68, 0.62, 0.48), "xp": 15, "drop_chance": 0.15, "struct_damage": 0.6,
	},
	"tank": {
		"name": "Colosse", "hp": 170.0, "speed": 32.0, "night_speed": 44.0,
		"damage": 18.0, "attack_cooldown": 1.6, "detect": 260.0, "scale": 1.35,
		"color": Color(0.33, 0.45, 0.30), "xp": 40, "drop_chance": 0.45, "struct_damage": 2.5,
		"heavy": true,
	},
	"boss": {
		"name": "Mastodonte", "hp": 700.0, "speed": 40.0, "night_speed": 58.0,
		"damage": 28.0, "attack_cooldown": 1.4, "detect": 460.0, "scale": 1.9,
		"color": Color(0.48, 0.30, 0.48), "xp": 250, "drop_chance": 1.0, "struct_damage": 4.0,
		"heavy": true, "boss": true, "loot": "boss",
	},
}

enum State { WANDER, CHASE, INVESTIGATE }

var type_id := "walker"
var data: Dictionary = TYPES["walker"]
var hp := 40.0
var state := State.WANDER
## Cible vivante (Player ou Survivor).
var target: Node2D = null

var _wander_dir := Vector2.ZERO
var _wander_timer := 0.0
var _investigate := Vector2.ZERO
var _attack_cd := 0.0
var _hit_flash := 0.0
var _knockback := Vector2.ZERO
var _stuck_time := 0.0
var _sidestep := Vector2.ZERO
var _sidestep_time := 0.0
var _anim := 0.0
## Vêtements en lambeaux, différents pour chaque zombie.
const SHIRTS := [Color(0.45, 0.25, 0.22), Color(0.3, 0.35, 0.45), Color(0.5, 0.48, 0.4), Color(0.25, 0.32, 0.25), Color(0.55, 0.52, 0.5), Color(0.4, 0.3, 0.45)]
var _shirt: Color = SHIRTS[0]
var _pants := Color(0.25, 0.22, 0.2)
var _path := PackedVector2Array()
var _repath_timer := 0.0
var _los_timer := 0.0
var _has_los := true
## Coop : identifiant réseau ; chez un client, le zombie n'est qu'un reflet
## (« puppet ») de celui de l'hôte.
var net_id := 0
var puppet := false
var _net_pos := Vector2.ZERO


func setup(zombie_type: String) -> void:
	type_id = zombie_type
	data = TYPES[zombie_type]
	hp = data["hp"]


func is_boss() -> bool:
	return data.get("boss", false)


func _ready() -> void:
	add_to_group("zombies")
	add_to_group("damageable")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0 * float(data["scale"])
	shape.shape = circle
	add_child(shape)
	_anim = randf() * TAU
	_shirt = SHIRTS[randi() % SHIRTS.size()].darkened(randf() * 0.2)
	_pants = Color(0.2, 0.2, 0.25).lerp(Color(0.3, 0.25, 0.18), randf())
	if type_id == "boss":
		_shirt = Color(0.25, 0.15, 0.22)
	Events.noise.connect(_on_noise)
	if not puppet:
		net_id = Net.next_net_id()
	_net_pos = position
	Net.register_entity(self)


func _exit_tree() -> void:
	Net.unregister_entity(self)


func apply_net_state(e: Array) -> void:
	_net_pos = e[3]
	if float(e[4]) < hp:
		_hit_flash = 0.15
	hp = e[4]


func _puppet_update(delta: float) -> void:
	_hit_flash = maxf(0.0, _hit_flash - delta)
	var step := _net_pos - global_position
	velocity = step * 10.0
	global_position = _net_pos if step.length() > 200.0 else global_position + step * minf(1.0, delta * 12.0)
	if step.length() > 0.5:
		_anim += delta * 6.0
	queue_redraw()


## Force la poursuite (hordes).
func hunt(who: Node2D) -> void:
	target = who


func _physics_process(delta: float) -> void:
	if puppet:
		_puppet_update(delta)
		return
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_sidestep_time = maxf(0.0, _sidestep_time - delta)
	_update_target()

	var speed: float = data["night_speed"] if GameTime.is_night() else data["speed"]
	var dir := Vector2.ZERO
	var reach := 26.0 * float(data["scale"])
	if target != null:
		if state != State.CHASE or randf() < delta * 0.25:
			Sfx.play("groan_big" if data.get("heavy", false) else "groan", global_position, -4.0, 0.8)
		state = State.CHASE
		var to := target.global_position - global_position
		if to.length() < reach:
			if _attack_cd <= 0.0:
				_attack_cd = data["attack_cooldown"]
				target.call("take_damage", float(data["damage"]))
		else:
			dir = _chase_direction(to, delta)
	elif state == State.INVESTIGATE:
		var to := _investigate - global_position
		if to.length() < 30.0:
			state = State.WANDER
		else:
			dir = to.normalized()
	else:
		state = State.WANDER
		dir = _wander(delta)
		speed *= 0.5
	if dir != Vector2.ZERO and _sidestep_time > 0.0:
		dir = (dir + _sidestep).normalized()

	velocity = Vector2(dir.x, dir.y * Player.ISO_Y) * speed + _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, 900.0 * delta)
	var before := global_position
	move_and_slide()
	if dir != Vector2.ZERO:
		_anim += delta * 6.0 * speed / 50.0
	_attack_blocking_structure()
	_check_stuck(before, dir, speed, delta)
	queue_redraw()


## Ligne droite si on voit la cible, sinon on suit un chemin A* qui contourne
## les murs. S'il n'existe aucun chemin (base fermée), on fonce et on casse.
func _chase_direction(to: Vector2, delta: float) -> Vector2:
	_los_timer -= delta
	if _los_timer <= 0.0:
		_los_timer = randf_range(0.25, 0.4)
		var query := PhysicsRayQueryParameters2D.create(global_position, target.global_position, 1)
		_has_los = get_world_2d().direct_space_state.intersect_ray(query).is_empty()
	if _has_los:
		_path.clear()
		return to.normalized()
	_repath_timer -= delta
	var finder := Pathfinder.instance
	if (_path.is_empty() or _repath_timer <= 0.0) and finder != null and finder.can_search():
		_repath_timer = randf_range(0.8, 1.2)
		_path = finder.find_path(global_position, target.global_position)
	while not _path.is_empty() and global_position.distance_to(_path[0]) < 14.0:
		_path.remove_at(0)
	if _path.is_empty():
		return to.normalized()
	return (_path[0] - global_position).normalized()


func _update_target() -> void:
	var detect: float = data["detect"] * (1.3 if GameTime.is_night() else 1.0) * Weather.detection_multiplier()
	if target != null:
		if not is_instance_valid(target) or target.get("is_dead") \
				or global_position.distance_to(target.global_position) > detect * 2.5:
			target = null
	if target == null:
		var best_dist := detect
		for group in ["players", "survivors"]:
			for living: Node2D in get_tree().get_nodes_in_group(group):
				var d := global_position.distance_to(living.global_position)
				if not living.get("is_dead") and d < best_dist:
					best_dist = d
					target = living


func _on_noise(pos: Vector2, radius: float) -> void:
	if target == null and global_position.distance_to(pos) < radius:
		_investigate = pos
		state = State.INVESTIGATE


func _wander(delta: float) -> Vector2:
	_wander_timer -= delta
	if _wander_timer <= 0.0:
		_wander_timer = randf_range(1.5, 4.0)
		_wander_dir = Vector2.ZERO if randf() < 0.4 else Vector2.from_angle(randf() * TAU)
	return _wander_dir


## Une construction nous bloque : on tape dessus.
func _attack_blocking_structure() -> void:
	if _attack_cd > 0.0 or state == State.WANDER:
		return
	for i in get_slide_collision_count():
		var other := get_slide_collision(i).get_collider()
		if other is Structure and other.is_blocking():
			_attack_cd = data["attack_cooldown"]
			other.take_structure_damage(float(data["damage"]) * float(data["struct_damage"]), self)
			return


## Pas encore de pathfinding : si on bute contre un obstacle, on contourne sur le côté.
func _check_stuck(before: Vector2, dir: Vector2, speed: float, delta: float) -> void:
	if state == State.WANDER or dir == Vector2.ZERO:
		_stuck_time = 0.0
		return
	if global_position.distance_to(before) < speed * delta * 0.25:
		_stuck_time += delta
		if _stuck_time > 0.35:
			_stuck_time = 0.0
			_sidestep = dir.orthogonal() * (1.0 if randf() < 0.5 else -1.0)
			_sidestep_time = 0.8
	else:
		_stuck_time = 0.0


func take_hit(damage: float, attacker: Node2D) -> void:
	if hp <= 0.0:
		return
	if puppet:
		_hit_flash = 0.15
		Net.hit_entity(net_id, damage)
		return
	hp -= damage
	_hit_flash = 0.15
	var push := 80.0 if data.get("heavy", false) else 220.0
	_knockback = (global_position - attacker.global_position).normalized() * push
	if attacker is Player or attacker.is_in_group("survivors"):
		target = attacker
	if hp <= 0.0:
		_die(attacker)


func _die(attacker: Node2D) -> void:
	if attacker is Structure:
		Progression.add_xp(int(data["xp"]))
	else:
		Player.give_xp(attacker, int(data["xp"]))
	Sfx.play("zombie_death", global_position, -3.0, 0.3)
	if is_boss():
		Events.toast.emit("Le %s est tombé !" % data["name"])
	if randf() < float(data["drop_chance"]):
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var items := ItemDB.roll_loot(0.8 if is_boss() else 0.2, rng, data.get("loot", "zombie"))
		if not items.is_empty():
			Events.loot_dropped.emit(global_position, items)
	queue_free()


func _draw() -> void:
	var s: float = data["scale"]
	CharacterArt.draw_shadow(self, 14.0 * s)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
	var facing := Vector2(0, 1)
	if target != null and is_instance_valid(target):
		facing = (target.global_position - global_position).normalized()
	elif velocity.length() > 1.0:
		facing = velocity.normalized()
	CharacterArt.draw_humanoid(self, {
		"skin": data["color"], "shirt": _shirt, "pants": _pants,
		"hair": Color(0.15, 0.13, 0.1), "facing": facing, "walk": _anim,
		"flash": _hit_flash > 0.0, "zombie": true, "blood": true,
	})
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if is_boss() or data.get("heavy", false):
		var ratio := hp / float(data["hp"])
		var y := -60.0 * s - 10.0
		draw_rect(Rect2(-25, y - 1, 50, 7), CharacterArt.OUTLINE)
		draw_rect(Rect2(-24, y, 48 * ratio, 5), Color(0.8, 0.15, 0.6) if is_boss() else Color(0.8, 0.3, 0.2))


