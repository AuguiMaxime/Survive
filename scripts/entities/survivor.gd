class_name Survivor
extends CharacterBody2D
## Autre survivant humain, armé d'un pistolet.
## - "stranger" : vient à vous, on peut lui parler et l'emmener.
## - "ally" : vous suit et tire sur les zombies... mais un faux allié finit
##   par vous trahir (il vole un objet et vous tire dessus).
## - "hostile" : pillard, vous tire dessus à vue.
## Les zombies attaquent tous les survivants, alliés comme pillards.

const NAMES := ["Marc", "Julie", "Karim", "Sarah", "Léo", "Nina", "Hugo", "Inès", "Tom", "Eva", "Yanis", "Chloé"]
const SPEED := 85.0
const GUN_RANGE := 300.0
const GUN_DAMAGE := 11.0
const GUN_COOLDOWN := 0.9
const ACCURACY := 0.65
const DESPAWN_DISTANCE := 2200.0

var faction := "hostile"
var display_name := "Pillard"
## Faux allié : trahira tôt ou tard.
var traitor := false
var hp := 70.0
var is_dead := false
var player: Player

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


func setup(survivor_faction: String, p: Player) -> void:
	faction = survivor_faction
	player = p
	display_name = NAMES[randi() % NAMES.size()]
	if faction == "hostile":
		display_name = "Pillard"
	traitor = randf() < 0.7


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
	if faction == "stranger":
		Events.dialog_requested.emit(
			"%s : « Hé, ne tire pas ! Je suis seul depuis des semaines... À deux, on tiendrait plus longtemps, non ? »" % display_name,
			[["Viens avec moi", recruit], ["Passe ton chemin", leave]])
	elif faction == "ally":
		Events.dialog_requested.emit(
			"%s : « Je te couvre. »" % display_name,
			[["Continue", func() -> void: pass], ["Nos routes se séparent", leave]])


func recruit() -> void:
	faction = "ally"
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
	_cooldown = maxf(0.0, _cooldown - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_tracer_time = maxf(0.0, _tracer_time - delta)
	if player == null or not is_instance_valid(player):
		queue_free()
		return
	var to_player := player.global_position - global_position
	if to_player.length() > DESPAWN_DISTANCE:
		queue_free()
		return

	var dir := Vector2.ZERO
	match faction:
		"ally":
			if traitor:
				_betray_in -= GameTime.game_hours(delta)
				if _betray_in <= 0.0 or (player.stats.health < 35.0 and randf() < 0.01):
					betray()
			dir = _ally_behavior(to_player)
		"hostile":
			dir = _hostile_behavior(delta)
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


func _hostile_behavior(delta: float) -> Vector2:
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
	hp -= amount
	_hit_flash = 0.15
	if attacker is Player and faction != "hostile":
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
	if attacker is Player:
		Progression.add_xp(30)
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
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, 13.0, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var body := Color(0.70, 0.22, 0.20) if is_hostile() else Color(0.30, 0.58, 0.42)
	if _hit_flash > 0.0:
		body = Color(1, 1, 1)
	var skin := Color(0.85, 0.68, 0.52)
	var bob := sin(_anim) * 2.0
	draw_rect(Rect2(-7, -12, 5, 12 + bob), Color(0.22, 0.22, 0.26))
	draw_rect(Rect2(2, -12, 5, 12 - bob), Color(0.22, 0.22, 0.26))
	draw_rect(Rect2(-9, -34 + bob * 0.3, 18, 23), body)
	draw_circle(Vector2(0, -42), 8.0, skin)
	if is_hostile():
		draw_rect(Rect2(-8, -46, 16, 5), Color(0.15, 0.15, 0.15))  # bandana
	var aim := _tracer.normalized() if _tracer_time > 0.0 else Vector2(0.8, 0.4)
	draw_line(Vector2(0, -26), Vector2(0, -26) + aim * 16.0, Color(0.15, 0.15, 0.15), 4.0)
	if _tracer_time > 0.0:
		draw_line(Vector2(0, -26), _tracer, Color(1.0, 0.85, 0.4, 0.9), 2.0)
	var font := ThemeDB.fallback_font
	var label_color := Color(1, 0.5, 0.45) if is_hostile() else Color(0.6, 1, 0.7)
	draw_string(font, Vector2(-60, -56), display_name, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, label_color)
