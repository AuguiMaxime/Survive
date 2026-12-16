class_name Zombie
extends CharacterBody2D
## Zombie de base : erre, repère le joueur, le poursuit et le frappe.
## Les types sont décrits dans TYPES ; en ajouter un (coureur, tank, boss)
## ne demande qu'une nouvelle entrée.

const TYPES := {
	"walker": {
		"name": "Rôdeur", "hp": 40.0, "speed": 45.0, "night_speed": 68.0,
		"damage": 8.0, "attack_cooldown": 1.1, "detect": 300.0,
		"color": Color(0.42, 0.55, 0.35), "xp": 10,
	},
}

enum State { WANDER, CHASE }

var type_id := "walker"
var data: Dictionary = TYPES["walker"]
var hp := 40.0
var state := State.WANDER
var target: Player = null

var _wander_dir := Vector2.ZERO
var _wander_timer := 0.0
var _attack_cd := 0.0
var _hit_flash := 0.0
var _knockback := Vector2.ZERO
var _stuck_time := 0.0
var _sidestep := Vector2.ZERO
var _sidestep_time := 0.0
var _anim := 0.0


func setup(zombie_type: String) -> void:
	type_id = zombie_type
	data = TYPES[zombie_type]
	hp = data["hp"]


func _ready() -> void:
	add_to_group("zombies")
	add_to_group("damageable")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	shape.shape = circle
	add_child(shape)
	_anim = randf() * TAU


func _physics_process(delta: float) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_sidestep_time = maxf(0.0, _sidestep_time - delta)
	_update_target()

	var speed: float = data["night_speed"] if GameTime.is_night() else data["speed"]
	var dir := Vector2.ZERO
	if target != null:
		state = State.CHASE
		var to := target.global_position - global_position
		if to.length() < 26.0:
			if _attack_cd <= 0.0:
				_attack_cd = data["attack_cooldown"]
				target.take_damage(data["damage"])
		else:
			dir = to.normalized()
			if _sidestep_time > 0.0:
				dir = (dir + _sidestep).normalized()
	else:
		state = State.WANDER
		dir = _wander(delta)
		speed *= 0.5

	velocity = Vector2(dir.x, dir.y * Player.ISO_Y) * speed + _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, 900.0 * delta)
	var before := global_position
	move_and_slide()
	if dir != Vector2.ZERO:
		_anim += delta * 6.0
	_check_stuck(before, dir, speed, delta)
	queue_redraw()


func _update_target() -> void:
	var detect: float = data["detect"] * (1.3 if GameTime.is_night() else 1.0)
	if target != null:
		if not is_instance_valid(target) or target.is_dead \
				or global_position.distance_to(target.global_position) > detect * 2.0:
			target = null
	if target == null:
		for p: Player in get_tree().get_nodes_in_group("players"):
			if not p.is_dead and global_position.distance_to(p.global_position) < detect:
				target = p
				break


func _wander(delta: float) -> Vector2:
	_wander_timer -= delta
	if _wander_timer <= 0.0:
		_wander_timer = randf_range(1.5, 4.0)
		_wander_dir = Vector2.ZERO if randf() < 0.4 else Vector2.from_angle(randf() * TAU)
	return _wander_dir


## Pas encore de pathfinding : si on bute contre un mur, on contourne sur le côté.
func _check_stuck(before: Vector2, dir: Vector2, speed: float, delta: float) -> void:
	if target == null or dir == Vector2.ZERO:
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
	hp -= damage
	_hit_flash = 0.15
	_knockback = (global_position - attacker.global_position).normalized() * 220.0
	if attacker is Player:
		target = attacker
	if hp <= 0.0:
		Progression.add_xp(int(data["xp"]))
		queue_free()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, 13.0, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var skin: Color = data["color"]
	var clothes := Color(0.35, 0.28, 0.25)
	if _hit_flash > 0.0:
		skin = Color(1, 1, 1)
		clothes = Color(1, 1, 1)
	var sway := sin(_anim) * 2.0
	draw_rect(Rect2(-7, -12, 5, 12 + sway), Color(0.2, 0.18, 0.16))
	draw_rect(Rect2(2, -12, 5, 12 - sway), Color(0.2, 0.18, 0.16))
	draw_rect(Rect2(-9, -33, 18, 22), clothes)
	draw_circle(Vector2(sway * 0.5, -41), 8.0, skin)
	# Bras tendus vers la cible
	var arm_dir := Vector2(0, 1)
	if target != null:
		arm_dir = (target.global_position - global_position).normalized()
	draw_line(Vector2(-6, -28), Vector2(-6, -28) + arm_dir * 16.0, skin, 4.0)
	draw_line(Vector2(6, -28), Vector2(6, -28) + arm_dir * 16.0, skin, 4.0)
	if state == State.CHASE:
		draw_circle(Vector2(-3, -43), 1.6, Color(0.9, 0.1, 0.1))
		draw_circle(Vector2(3, -43), 1.6, Color(0.9, 0.1, 0.1))
