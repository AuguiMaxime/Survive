class_name CharacterArt
## Dessin des personnages (joueur, survivants, zombies) en formes simples
## mais ombrées et cernées, pour une lecture claire sur petit écran.

const OUTLINE := Color(0.06, 0.05, 0.05, 0.9)


## p : {skin, shirt, pants, hair, facing: Vector2, walk: float, flash: bool,
##      zombie: bool, backpack: bool, bandana: bool, gun: bool, blood: bool}
static func draw_humanoid(c: CanvasItem, p: Dictionary) -> void:
	var facing: Vector2 = p.get("facing", Vector2(0, 1))
	var walk: float = p.get("walk", 0.0)
	var flash: bool = p.get("flash", false)
	var zombie: bool = p.get("zombie", false)
	var skin: Color = p.get("skin", Color(0.93, 0.78, 0.63))
	var shirt: Color = p.get("shirt", Color(0.25, 0.45, 0.8))
	var pants: Color = p.get("pants", Color(0.22, 0.23, 0.3))
	var hair: Color = p.get("hair", Color(0.25, 0.18, 0.12))
	if flash:
		skin = Color.WHITE
		shirt = Color.WHITE
		pants = Color.WHITE
	var bob := sin(walk) * 2.0
	var back := facing.y < -0.3  # vu de dos
	var side := -1.0 if facing.x < 0.0 else 1.0
	var lean := Vector2(facing.x * 2.0, 0) if zombie else Vector2.ZERO

	# Jambes
	_rect(c, Rect2(-7, -13, 6, 13 + bob), pants.darkened(0.1))
	_rect(c, Rect2(1, -13, 6, 13 - bob), pants)
	draw_shoes(c, bob)
	# Sac à dos (derrière le corps sauf vu de dos)
	if p.get("backpack", false) and not back:
		_rect(c, Rect2(-8 - side * 4, -32, 10, 14), Color(0.35, 0.3, 0.2))
	# Torse ombré
	var torso := Rect2(-9 + lean.x, -35 + bob * 0.3, 18, 23)
	_rect(c, torso, shirt)
	c.draw_rect(Rect2(torso.position.x + 11, torso.position.y, 7, torso.size.y), shirt.darkened(0.2))
	if zombie and p.get("blood", false):
		c.draw_circle(torso.position + Vector2(5, 9), 3.5, Color(0.45, 0.05, 0.05, 0.85))
		c.draw_circle(torso.position + Vector2(12, 15), 2.5, Color(0.45, 0.05, 0.05, 0.85))
		c.draw_line(torso.position + Vector2(2, 23), torso.position + Vector2(6, 18), OUTLINE, 2.0)
	if p.get("backpack", false) and back:
		_rect(c, Rect2(-7, -33, 14, 16), Color(0.38, 0.32, 0.22))
	# Bras
	var shoulder_l := Vector2(-8, -30 + bob * 0.3) + lean
	var shoulder_r := Vector2(8, -30 + bob * 0.3) + lean
	var arm_dir := facing if zombie else Vector2(0, 1)
	var swing := sin(walk) * 4.0
	var hand_l := shoulder_l + (arm_dir * 16.0 if zombie else Vector2(-2, 14 + swing))
	var hand_r := shoulder_r + (arm_dir * 16.0 if zombie else Vector2(2, 14 - swing))
	if p.get("gun", false) and not zombie:
		hand_r = shoulder_r + facing * 15.0
	for arm: Array in [[shoulder_l, hand_l], [shoulder_r, hand_r]]:
		c.draw_line(arm[0], arm[1], OUTLINE, 6.0)
		c.draw_line(arm[0], arm[1], shirt.darkened(0.1), 4.0)
		c.draw_circle(arm[1], 2.6, skin)
	if p.get("gun", false):
		c.draw_line(hand_r, hand_r + facing * 11.0, OUTLINE, 5.0)
		c.draw_line(hand_r, hand_r + facing * 10.0, Color(0.2, 0.2, 0.22), 3.0)
	# Tête
	var head := Vector2(lean.x * 1.5, -43 + bob * 0.3)
	c.draw_circle(head, 9.2, OUTLINE)
	c.draw_circle(head, 8.0, skin)
	c.draw_circle(head + Vector2(3, 2), 5.0, skin.darkened(0.08))
	if not zombie:
		if back:
			c.draw_circle(head, 7.6, hair)
		else:
			c.draw_rect(Rect2(head.x - 8, head.y - 8, 16, 5), hair)
	else:
		# Cheveux épars et mâchoire
		c.draw_line(head + Vector2(-6, -6), head + Vector2(-2, -9), hair, 2.0)
		c.draw_line(head + Vector2(2, -9), head + Vector2(6, -5), hair, 2.0)
		c.draw_rect(Rect2(head.x - 3, head.y + 3, 6, 2), Color(0.25, 0.05, 0.05))
	if p.get("bandana", false):
		c.draw_rect(Rect2(head.x - 8, head.y + 1, 16, 5), Color(0.6, 0.1, 0.1))
	# Yeux
	if not back:
		var eye := Color(0.95, 0.15, 0.1) if zombie else Color(0.1, 0.1, 0.12)
		var look := Vector2(facing.x * 2.0, 0)
		c.draw_circle(head + Vector2(-3, -1) + look, 1.5, eye)
		c.draw_circle(head + Vector2(3, -1) + look, 1.5, eye)


static func draw_shoes(c: CanvasItem, bob: float) -> void:
	c.draw_rect(Rect2(-8, -1 + bob, 7, 3), Color(0.12, 0.1, 0.08))
	c.draw_rect(Rect2(1, -1 - bob, 7, 3), Color(0.12, 0.1, 0.08))


static func draw_shadow(c: CanvasItem, radius: float) -> void:
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
	c.draw_circle(Vector2.ZERO, radius, Color(0, 0, 0, 0.32))
	c.draw_circle(Vector2.ZERO, radius * 0.7, Color(0, 0, 0, 0.15))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _rect(c: CanvasItem, r: Rect2, color: Color) -> void:
	c.draw_rect(r.grow(1.0), OUTLINE)
	c.draw_rect(r, color)
