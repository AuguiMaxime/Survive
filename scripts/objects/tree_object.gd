class_name TreeObject
extends StaticBody2D
## Arbre : donne du bois quand on le frappe, disparaît après 3 coups.

const CHOPS := 3

var object_id := ""
var hp := CHOPS
var _shake := 0.0
var _size := 1.0


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 9.0
	shape.shape = circle
	add_child(shape)
	_size = 0.85 + float(absi(hash(object_id)) % 100) / 300.0


func _process(delta: float) -> void:
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		queue_redraw()


## Toucher un arbre = le couper (un coup).
func interact(player: Player) -> void:
	player.try_attack_target(self)


func take_hit(_damage: float, attacker: Node2D) -> void:
	hp -= 1
	_shake = 0.25
	queue_redraw()
	if attacker is Player:
		var amount: int = attacker.get_weapon().get("chop", 1)
		var left: int = attacker.inventory.add_item("wood", amount)
		Events.toast.emit("Inventaire plein" if left > 0 else "+%d Bois" % amount)
		Progression.add_xp(2)
	if hp <= 0:
		WorldState.mark_removed(object_id)
		queue_free()


func _draw() -> void:
	var offset := Vector2(sin(_shake * 60.0) * 3.0 if _shake > 0.0 else 0.0, 0)
	CharacterArt.draw_shadow(self, 24.0 * _size)
	var tex: Texture2D = Art.trees[absi(hash(object_id)) % Art.trees.size()]
	draw_set_transform(offset, 0.0, Vector2(_size, _size))
	draw_texture(tex, Vector2(-40, -106))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


