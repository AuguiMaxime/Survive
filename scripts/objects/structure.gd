class_name Structure
extends StaticBody2D
## Construction posée par le joueur (mur, porte, barricade, feu, lit, établi,
## tourelle). Son état (points de vie, porte ouverte, munitions) vit dans
## l'entrée WorldState correspondante, donc il est sauvegardé.

const TYPES := {
	"campfire": {"name": "Feu de camp", "hp": 60.0, "blocks": false, "color": Color(0.55, 0.35, 0.20)},
	"wood_wall": {"name": "Mur en bois", "hp": 150.0, "blocks": true, "color": Color(0.55, 0.40, 0.25)},
	"metal_wall": {"name": "Mur renforcé", "hp": 450.0, "blocks": true, "color": Color(0.50, 0.53, 0.58)},
	"wood_door": {"name": "Porte", "hp": 120.0, "blocks": true, "color": Color(0.48, 0.33, 0.20)},
	"barricade": {"name": "Barricade", "hp": 120.0, "blocks": true, "color": Color(0.45, 0.35, 0.22)},
	"workbench": {"name": "Établi", "hp": 100.0, "blocks": true, "color": Color(0.50, 0.38, 0.24)},
	"bed": {"name": "Lit", "hp": 80.0, "blocks": false, "color": Color(0.45, 0.30, 0.20)},
	"rain_collector": {"name": "Récupérateur d'eau", "hp": 60.0, "blocks": true, "color": Color(0.35, 0.45, 0.60)},
	"chest": {"name": "Coffre", "hp": 100.0, "blocks": true, "color": Color(0.60, 0.42, 0.22)},
	"turret": {"name": "Tourelle", "hp": 150.0, "blocks": true, "color": Color(0.35, 0.37, 0.40)},
}
const TURRET_RANGE := 320.0
const TURRET_DAMAGE := 14.0
const TURRET_COOLDOWN := 0.5
const SPIKE_DAMAGE := 6.0

var entry: Dictionary
var type := ""
var def: Dictionary

var _shape: CollisionPolygon2D
var _flash := 0.0
var _cooldown := 0.0
var _tracer := Vector2.ZERO
var _tracer_time := 0.0
var _light: PointLight2D
## Contenu d'un coffre (gardé dans WorldState.containers sous l'id de la construction).
var inventory: Inventory


## Une construction (même déchargée) bloque-t-elle le passage ?
static func entry_blocks(structure_entry: Dictionary) -> bool:
	var structure_type: String = structure_entry["type"]
	if not TYPES[structure_type]["blocks"]:
		return false
	return not (structure_type == "wood_door" and bool(structure_entry["data"].get("open", false)))


static func max_hp(structure_type: String) -> float:
	return TYPES[structure_type]["hp"]


func setup(structure_entry: Dictionary) -> void:
	entry = structure_entry
	type = entry["type"]
	def = TYPES[type]
	position = Iso.tile_center(entry["tile"])


func _ready() -> void:
	add_to_group("structures")
	collision_layer = 1
	collision_mask = 0
	if type == "chest":
		add_to_group("chests")
		inventory = WorldState.get_container(entry["id"])
		if inventory == null:
			inventory = Inventory.new(20)
			WorldState.store_container(entry["id"], inventory)
	if type in ["wood_door", "workbench", "turret", "bed", "campfire", "chest"]:
		add_to_group("interactable")
	if type == "workbench":
		add_to_group("workbench")
	if type == "campfire":
		add_to_group("campfire")
	if type == "rain_collector":
		add_to_group("interactable")
		GameTime.hour_changed.connect(_on_hour)
	if type == "bed":
		WorldState.register_bed(entry["id"], global_position)
	if def["blocks"]:
		_shape = CollisionPolygon2D.new()
		_shape.polygon = Iso.diamond(Vector2.ZERO, 0.95)
		add_child(_shape)
	if type == "campfire":
		_light = PointLight2D.new()
		_light.texture = Player.make_light_texture()
		_light.texture_scale = 3.5
		_light.color = Color(1.0, 0.7, 0.4)
		_light.position = Vector2(0, -10)
		add_child(_light)
	_apply_door_state()


func is_open() -> bool:
	return bool(entry["data"].get("open", false))


func ammo() -> int:
	return int(entry["data"].get("ammo", 0))


## Vrai si la construction bloque le passage (murs, porte fermée...).
func is_blocking() -> bool:
	return def["blocks"] and not (type == "wood_door" and is_open())


func display_name() -> String:
	return def["name"]


func interact(player: Player) -> void:
	match type:
		"wood_door":
			entry["data"]["open"] = not is_open()
			_apply_door_state()
			Net.structure_updated(entry)
			Events.terrain_changed.emit()
			Sfx.play("door", global_position)
		"workbench":
			Events.crafting_requested.emit()
		"chest":
			Events.container_opened.emit(self, player)
		"rain_collector":
			var water := int(entry["data"].get("water", 0))
			if water == 0:
				Events.toast.emit("Le récupérateur est vide. Attendez la pluie.")
				return
			var left := player.inventory.add_item("water", water)
			entry["data"]["water"] = left
			Net.structure_updated(entry)
			Events.toast.emit("+%d Eau" % (water - left))
			queue_redraw()
		"turret":
			var amount := player.inventory.count_of("ammo_9mm")
			if amount == 0:
				Events.toast.emit("Tourelle : %d balles. Il vous faut des balles 9mm." % ammo())
				return
			player.inventory.remove_item("ammo_9mm", amount)
			entry["data"]["ammo"] = ammo() + amount
			Net.structure_updated(entry)
			Events.toast.emit("Tourelle chargée : %d balles" % ammo())
		"bed", "campfire":
			player.try_sleep()


## Coop : l'entrée a été modifiée par un autre joueur.
func refresh_from_entry() -> void:
	_apply_door_state()
	queue_redraw()


func _apply_door_state() -> void:
	if _shape != null:
		_shape.set_deferred("disabled", not is_blocking())
	queue_redraw()


## Dégâts reçus (zombies, pillards).
func take_structure_damage(amount: float, attacker: Node2D = null) -> void:
	entry["hp"] = float(entry["hp"]) - amount
	_flash = 0.15
	Sfx.play("chop", global_position, -6.0, 0.25)
	if type == "barricade" and attacker is Zombie:
		attacker.take_hit(SPIKE_DAMAGE, self)
	if float(entry["hp"]) <= 0.0:
		Events.toast.emit("%s détruit(e) !" % def["name"])
		if inventory != null:
			# Le contenu d'un coffre détruit tombe au sol.
			Events.loot_dropped.emit(global_position, inventory.take_all())
			WorldState.forget_container(entry["id"])
		WorldState.remove_structure(entry["id"], entry["tile"])
		queue_free()
	else:
		Net.structure_updated(entry)
	queue_redraw()


func _on_hour(_hour: int) -> void:
	if Weather.is_raining() and not Net.is_client():
		entry["data"]["water"] = mini(int(entry["data"].get("water", 0)) + 1, 5)
		Net.structure_updated(entry)
		queue_redraw()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if _tracer_time > 0.0:
		_tracer_time -= delta
		queue_redraw()
	if type == "turret":
		_turret_update(delta)
	elif type == "campfire":
		var night := 1.0 - GameTime.daylight()
		_light.energy = (0.5 + 0.6 * night) * (0.9 + 0.1 * sin(Time.get_ticks_msec() * 0.02))
		queue_redraw()


func _turret_update(delta: float) -> void:
	_cooldown -= delta
	# En coop, ce sont les tourelles de l'hôte qui tirent (zombies réels).
	if _cooldown > 0.0 or ammo() <= 0 or Net.is_client():
		return
	var best: Node2D = null
	var best_dist := TURRET_RANGE
	for z: Node2D in get_tree().get_nodes_in_group("zombies"):
		var d := global_position.distance_to(z.global_position)
		if d < best_dist:
			best_dist = d
			best = z
	if best == null:
		return
	_cooldown = TURRET_COOLDOWN
	entry["data"]["ammo"] = ammo() - 1
	Net.structure_updated(entry)
	_tracer = best.global_position - global_position + Vector2(0, -20)
	_tracer_time = 0.06
	best.call("take_hit", TURRET_DAMAGE, self)
	Sfx.play("turret", global_position, -4.0)
	Events.noise.emit(global_position, 350.0)


func _draw() -> void:
	var color: Color = def["color"]
	if _flash > 0.0:
		color = Color(1, 0.6, 0.6)
	match type:
		"wood_wall", "metal_wall":
			_draw_block(color, 0.95, 44.0)
			if type == "wood_wall":
				for i in 3:
					draw_line(Vector2(-30, -12 - i * 12), Vector2(0, 4 - i * 12), color.darkened(0.45), 1.0)
		"wood_door":
			if is_open():
				_draw_block(color, 0.95, 6.0)
			else:
				_draw_block(color, 0.95, 40.0)
				draw_circle(Vector2(8, -18), 2.5, Color(0.9, 0.8, 0.3))
		"barricade":
			_draw_block(color, 0.8, 16.0)
			for i in 5:
				var x := -24.0 + i * 12.0
				draw_line(Vector2(x, -10), Vector2(x + 6, -34), Color(0.75, 0.75, 0.70), 3.0)
		"rain_collector":
			_draw_block(color, 0.55, 26.0)
			var level := int(entry["data"].get("water", 0)) / 5.0
			draw_colored_polygon(Iso.diamond(Vector2(0, -26), 0.45), Color(0.15, 0.2, 0.3))
			if level > 0.0:
				draw_colored_polygon(Iso.diamond(Vector2(0, -26), 0.45 * level), Color(0.35, 0.6, 1.0))
		"chest":
			_draw_block(color, 0.6, 20.0)
			draw_line(Vector2(-19, -12), Vector2(0, -3), color.darkened(0.6), 2.0)
			draw_line(Vector2(0, -3), Vector2(19, -12), color.darkened(0.6), 2.0)
			draw_rect(Rect2(-3, -10, 6, 6), Color(0.85, 0.75, 0.3))
		"workbench":
			_draw_block(color, 0.75, 22.0)
			draw_rect(Rect2(-8, -30, 16, 5), Color(0.6, 0.62, 0.65))
		"bed":
			draw_colored_polygon(Iso.diamond(Vector2(0, -6), 0.8), color)
			draw_colored_polygon(Iso.diamond(Vector2(0, -10), 0.7), Color(0.55, 0.65, 0.45))
		"campfire":
			for i in 4:
				var a := i * PI / 2.0 + 0.4
				draw_line(Vector2.ZERO, Vector2(cos(a), sin(a) * 0.5) * 16.0, color, 4.0)
			var flicker := sin(Time.get_ticks_msec() * 0.015) * 3.0
			draw_circle(Vector2(0, -8), 8.0 + flicker * 0.3, Color(1.0, 0.55, 0.15, 0.9))
			draw_circle(Vector2(0, -12 - flicker), 4.5, Color(1.0, 0.9, 0.4, 0.9))
		"turret":
			_draw_block(color, 0.6, 18.0)
			draw_rect(Rect2(-6, -38, 12, 16), color.lightened(0.2))
			var aim := _tracer.normalized() if _tracer != Vector2.ZERO else Vector2(1, 0.3).normalized()
			draw_line(Vector2(0, -30), Vector2(0, -30) + aim * 22.0, Color(0.15, 0.15, 0.15), 5.0)
			if _tracer_time > 0.0:
				draw_line(Vector2(0, -30), _tracer, Color(1, 0.9, 0.5), 2.0)
	# Barre de vie si abîmé
	var ratio := float(entry["hp"]) / float(def["hp"])
	if ratio < 0.999:
		draw_rect(Rect2(-16, 8, 32, 4), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-16, 8, 32 * ratio, 4), Color(0.9, 0.3, 0.2))


func _draw_block(color: Color, scale: float, height: float) -> void:
	var material := "wood"
	if type in ["metal_wall", "turret", "rain_collector"]:
		material = "metal"
	var tint := Color(1, 0.6, 0.6) if _flash > 0.0 else Color.WHITE
	Art.draw_block(self, color, scale, height, material, tint)
