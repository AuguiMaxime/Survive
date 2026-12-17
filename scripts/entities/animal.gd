class_name Animal
extends CharacterBody2D
## Gibier : broute, s'enfuit quand un humain approche. Donne de la viande crue.

const TYPES := {
	"rabbit": {"name": "Lapin", "hp": 10.0, "speed": 120.0, "flee": 180.0, "meat": 1, "xp": 4,
		"color": Color(0.70, 0.62, 0.52), "scale": 0.6},
	"deer": {"name": "Cerf", "hp": 45.0, "speed": 140.0, "flee": 280.0, "meat": 3, "xp": 10,
		"color": Color(0.55, 0.38, 0.24), "scale": 1.2},
}

var type_id := "rabbit"
var data: Dictionary = TYPES["rabbit"]
var hp := 10.0
var _dir := Vector2.ZERO
var _timer := 0.0
var _fleeing := false
var _flash := 0.0
var _anim := 0.0
var net_id := 0
var puppet := false
var _net_pos := Vector2.ZERO


func setup(animal_type: String) -> void:
	type_id = animal_type
	data = TYPES[animal_type]
	hp = data["hp"]


func _ready() -> void:
	add_to_group("animals")
	add_to_group("damageable")
	collision_layer = 4
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 8.0 * float(data["scale"])
	shape.shape = circle
	add_child(shape)
	if not puppet:
		net_id = Net.next_net_id()
	_net_pos = position
	Net.register_entity(self)


func _exit_tree() -> void:
	Net.unregister_entity(self)


func apply_net_state(e: Array) -> void:
	_net_pos = e[3]
	hp = e[4]


func _physics_process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if puppet:
		var step := _net_pos - global_position
		_dir = step.normalized() if step.length() > 0.5 else Vector2.ZERO
		global_position = _net_pos if step.length() > 200.0 else global_position + step * minf(1.0, delta * 12.0)
		_anim += delta * step.length() * 0.5
		queue_redraw()
		return
	var threat := _nearest_threat()
	var speed: float = data["speed"]
	if threat != Vector2.INF:
		_fleeing = true
		_dir = (global_position - threat).normalized()
	else:
		_fleeing = false
		speed *= 0.25
		_timer -= delta
		if _timer <= 0.0:
			_timer = randf_range(1.0, 3.5)
			_dir = Vector2.ZERO if randf() < 0.5 else Vector2.from_angle(randf() * TAU)
	velocity = Vector2(_dir.x, _dir.y * Player.ISO_Y) * speed
	move_and_slide()
	if _dir != Vector2.ZERO:
		_anim += delta * speed * 0.15
	queue_redraw()


func _nearest_threat() -> Vector2:
	var flee: float = data["flee"]
	for group in ["players", "survivors"]:
		for node: Node2D in get_tree().get_nodes_in_group(group):
			if global_position.distance_to(node.global_position) < flee:
				return node.global_position
	return Vector2.INF


func take_hit(damage: float, attacker: Node2D) -> void:
	if hp <= 0.0:
		return
	if puppet:
		_flash = 0.15
		Net.hit_entity(net_id, damage)
		return
	hp -= damage
	_flash = 0.15
	if hp <= 0.0:
		Player.give_xp(attacker, int(data["xp"]))
		Events.loot_dropped.emit(global_position, [{"id": "raw_meat", "count": int(data["meat"])}])
		queue_free()


func _draw() -> void:
	var s: float = data["scale"]
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, 12.0 * s, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
	var color: Color = Color.WHITE if _flash > 0.0 else data["color"]
	var hop := absf(sin(_anim)) * (6.0 if type_id == "rabbit" else 2.0)
	var side := -1.0 if _dir.x < 0.0 else 1.0
	if type_id == "deer":
		for x in [-9.0, -4.0, 5.0, 10.0]:
			draw_line(Vector2(x, -14), Vector2(x, 0), color.darkened(0.3), 3.0)
	draw_set_transform(Vector2(0, -hop * s), 0.0, Vector2(s, s))
	draw_colored_polygon(PackedVector2Array([Vector2(-14, -12), Vector2(12, -12), Vector2(14, -22), Vector2(-12, -24)]), color)
	draw_circle(Vector2(14 * side, -26), 6.0, color.lightened(0.1))
	if type_id == "rabbit":
		draw_line(Vector2(14 * side, -30), Vector2(12 * side, -42), color, 3.0)
		draw_line(Vector2(17 * side, -30), Vector2(18 * side, -41), color, 3.0)
	else:
		draw_line(Vector2(14 * side, -31), Vector2(10 * side, -44), Color(0.85, 0.8, 0.7), 2.0)
		draw_line(Vector2(16 * side, -31), Vector2(22 * side, -44), Color(0.85, 0.8, 0.7), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
