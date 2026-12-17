class_name Vehicle
extends CharacterBody2D
## Véhicule conduisible (voiture, pick-up). Toucher le véhicule = monter ;
## le toucher à nouveau en roulant = descendre. Il consomme de l'essence
## (jerricans trouvés aux pompes et dans les garages) et renverse les zombies.
## Son état vit dans WorldState.vehicles, donc il est sauvegardé.

const MODELS := {
	"car": {"name": "Voiture", "speed": 330.0, "accel": 420.0, "ram": 45.0, "color": Color(0.25, 0.42, 0.62)},
	"pickup": {"name": "Pick-up", "speed": 290.0, "accel": 360.0, "ram": 70.0, "color": Color(0.62, 0.22, 0.18)},
}
const FUEL_PER_PIXEL := 1.0 / 450.0
const JERRICAN_FUEL := 40.0
const MAX_FUEL := 100.0
const NET_INTERVAL := 1.0 / 15.0

var vehicle_id := ""
var entry: Dictionary
var model: Dictionary
var driver: Player = null
var facing := Vector2(1, 0.5).normalized()
var chunks: ChunkManager

var _noise_timer := 0.0
var _net_timer := 0.0
var _net_pos := Vector2.ZERO
var _remote_driven := 0.0


func setup(id: String, chunk_manager: ChunkManager) -> void:
	vehicle_id = id
	entry = WorldState.vehicles[id]
	model = MODELS.get(entry["model"], MODELS["car"])
	chunks = chunk_manager
	position = entry["pos"]
	_net_pos = position


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("vehicles")
	collision_layer = 1
	collision_mask = 1 | 4
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 20.0
	shape.shape = circle
	add_child(shape)


func display_name() -> String:
	return model["name"]


func fuel() -> float:
	return float(entry["fuel"])


func is_driven_by_other() -> bool:
	return _remote_driven > 0.0


func interact(player: Player) -> void:
	if driver == player:
		get_out()
		return
	if driver != null or is_driven_by_other():
		Events.toast.emit("Quelqu'un conduit déjà")
		return
	if fuel() <= MAX_FUEL - JERRICAN_FUEL and player.inventory.remove_item("fuel", 1):
		entry["fuel"] = fuel() + JERRICAN_FUEL
		Events.toast.emit("Plein fait : %d %% d'essence" % int(fuel()))
		Sfx.play("pickup", global_position)
	if fuel() < 1.0:
		Events.toast.emit("Réservoir vide. Il faut un jerrican d'essence (pompes, garages).")
		return
	driver = player
	player.enter_vehicle(self)
	Sfx.play("engine", global_position)
	Events.toast.emit("%s : %d %% d'essence. Touchez le véhicule pour descendre." % [model["name"], int(fuel())])


func get_out() -> void:
	if driver == null:
		return
	var out := _exit_spot()
	driver.exit_vehicle(out)
	driver = null
	Sfx.play("door", global_position)


## Case libre à côté du véhicule pour descendre.
func _exit_spot() -> Vector2:
	var side := Vector2(-facing.y, facing.x)
	for offset: Vector2 in [side * 40.0, -side * 40.0, -facing * 50.0, facing * 50.0, side * 70.0, -side * 70.0]:
		var p := global_position + offset
		if chunks == null or chunks.is_walkable(p):
			return p
	return global_position + side * 40.0


func _physics_process(delta: float) -> void:
	_remote_driven = maxf(0.0, _remote_driven - delta)
	if driver != null and not is_instance_valid(driver):
		driver = null
	if driver == null:
		if _remote_driven > 0.0:
			var step := _net_pos - global_position
			global_position = _net_pos if step.length() > 200.0 else global_position + step * minf(1.0, delta * 12.0)
			queue_redraw()
		return
	var input := driver.move_input.limit_length(1.0)
	var target := Vector2.ZERO
	if fuel() > 0.0:
		target = Vector2(input.x, input.y * Player.ISO_Y) * float(model["speed"])
	velocity = velocity.move_toward(target, float(model["accel"]) * delta)
	var before := global_position
	move_and_slide()
	var moved := global_position.distance_to(before)
	var had_fuel := fuel() > 0.0
	entry["fuel"] = maxf(0.0, fuel() - moved * FUEL_PER_PIXEL)
	if had_fuel and fuel() <= 0.0:
		Events.toast.emit("Panne d'essence !")
	entry["pos"] = global_position
	if velocity.length() > 20.0:
		facing = velocity.normalized()
	_ram(delta)
	_noise_timer -= delta
	if _noise_timer <= 0.0 and velocity.length() > 30.0:
		_noise_timer = 1.0
		Events.noise.emit(global_position, 450.0)
	_net_timer -= delta
	if _net_timer <= 0.0:
		_net_timer = NET_INTERVAL
		Net.vehicle_moved(vehicle_id, global_position, facing, fuel())
	queue_redraw()


## Renverser : dégâts selon la vitesse.
func _ram(_delta: float) -> void:
	var speed := velocity.length()
	if speed < 120.0:
		return
	for i in get_slide_collision_count():
		var other := get_slide_collision(i).get_collider()
		if other is Zombie or other is Animal or (other is Survivor and other.is_hostile()):
			var damage := float(model["ram"]) * speed / float(model["speed"])
			other.call("take_hit", damage, driver)
			Sfx.play("hit", other.global_position)
			velocity *= 0.7


## Coop : le véhicule est conduit par un autre joueur.
func apply_net_state(pos: Vector2, new_facing: Vector2, new_fuel: float) -> void:
	if driver != null:
		return
	_net_pos = pos
	facing = new_facing
	entry["pos"] = pos
	entry["fuel"] = new_fuel
	_remote_driven = 0.6


func _draw() -> void:
	var color: Color = model["color"]
	CharacterArt.draw_shadow(self, 30.0)
	var a := Vector2(facing.x, facing.y * 0.6).normalized()
	var b := Vector2(-a.y, a.x * 0.5)
	if b.y < 0.0:
		b = -b
	var length := 30.0
	var width := 26.0
	var body_h := 14.0
	var base := [a * length + b * width, a * length - b * width, -a * length - b * width, -a * length + b * width]
	# Roues
	for corner: Vector2 in base:
		draw_circle(corner * 0.8 + Vector2(0, -2), 5.0, Color(0.07, 0.07, 0.07))
	_draw_box(base, body_h, 4.0, color)
	if entry["model"] == "pickup":
		# Cabine à l'avant, benne ouverte à l'arrière.
		var cab := _quad(a, b, length * 0.45, length * 0.1, width * 0.85)
		_draw_box(cab, 12.0, 4.0 + body_h, color.lightened(0.05), true)
		var bed := _quad(a, b, -length * 0.15, -length * 0.9, width * 0.75)
		draw_colored_polygon(_lift(bed, 4.0 + body_h - 1.0), color.darkened(0.45))
	else:
		var cabin := _quad(a, b, length * 0.35, -length * 0.55, width * 0.8)
		_draw_box(cabin, 12.0, 4.0 + body_h, color.lightened(0.05), true)
	# Phares
	draw_circle(_lift([a * length + b * width * 0.6], 10.0)[0], 2.5, Color(1, 0.95, 0.7))
	draw_circle(_lift([a * length - b * width * 0.6], 10.0)[0], 2.5, Color(1, 0.95, 0.7))
	if driver != null and driver.remote_peer == 0:
		var ratio := fuel() / MAX_FUEL
		draw_rect(Rect2(-25, -58, 50, 7), CharacterArt.OUTLINE)
		draw_rect(Rect2(-24, -57, 48 * ratio, 5), Color(0.95, 0.65, 0.15) if ratio > 0.2 else Color(0.9, 0.2, 0.15))


func _quad(a: Vector2, b: Vector2, front: float, back: float, half_width: float) -> Array:
	return [a * front + b * half_width, a * front - b * half_width, a * back - b * half_width, a * back + b * half_width]


func _lift(points: Array, height: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for p: Vector2 in points:
		result.append(p + Vector2(0, -height))
	return result


## Boîte extrudée : flancs (les plus proches de la caméra en dernier) puis dessus.
func _draw_box(points: Array, height: float, lift: float, color: Color, glass := false) -> void:
	var low := _lift(points, lift)
	var high := _lift(points, lift + height)
	var sides: Array = []
	for i in 4:
		var j := (i + 1) % 4
		var mid_y := (low[i].y + low[j].y) * 0.5
		sides.append([mid_y, i, j])
	sides.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for side: Array in sides:
		var i: int = side[1]
		var j: int = side[2]
		var shade := 0.62 if (low[i] + low[j]).x < 0.0 else 0.78
		var side_color := Color(0.55, 0.7, 0.8, 0.9) * shade if glass else color * shade
		side_color.a = 1.0
		draw_colored_polygon(PackedVector2Array([low[i], low[j], high[j], high[i]]), side_color)
	draw_colored_polygon(high, color.lightened(0.12))
	draw_polyline(PackedVector2Array([high[0], high[1], high[2], high[3], high[0]]), Color(0, 0, 0, 0.35), 1.0)
