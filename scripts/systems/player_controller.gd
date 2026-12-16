class_name PlayerController
extends Node
## Traduit les entrées locales (joystick, boutons, clavier) en ordres pour le
## Player. En coop, un contrôleur réseau prendra cette place pour les autres joueurs.

var player: Player
var joystick: TouchJoystick


func setup(p: Player, stick: TouchJoystick) -> void:
	player = p
	joystick = stick


func _physics_process(_delta: float) -> void:
	if player == null:
		return
	var move: Vector2 = joystick.output if joystick != null else Vector2.ZERO
	if move.length() < 0.05:
		move = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	player.move_input = move
	if Input.is_action_pressed(&"attack"):
		player.try_attack()
