extends Node
## Déclare les actions d'entrée. Les touches clavier servent à tester sur PC
## (ZQSD sur AZERTY = WASD physiques). Sur mobile, le joystick virtuel et les
## boutons tactiles déclenchent les mêmes actions.


func _ready() -> void:
	_add_keys(&"move_up", [KEY_W, KEY_UP])
	_add_keys(&"move_down", [KEY_S, KEY_DOWN])
	_add_keys(&"move_left", [KEY_A, KEY_LEFT])
	_add_keys(&"move_right", [KEY_D, KEY_RIGHT])
	_add_keys(&"attack", [KEY_SPACE])
	_add_keys(&"inventory", [KEY_I, KEY_TAB])
	_add_keys(&"craft", [KEY_C])
	_add_keys(&"place", [KEY_E, KEY_ENTER])


func _add_keys(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key: int in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
