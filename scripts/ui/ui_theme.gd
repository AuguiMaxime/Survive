class_name UiTheme
## Thème commun de l'interface (menus, inventaire, pause).


static func make(font_size: int = 20) -> Theme:
	var theme := Theme.new()
	theme.default_font_size = font_size
	theme.set_stylebox("normal", "Button", _box(Color(0.22, 0.26, 0.20)))
	theme.set_stylebox("hover", "Button", _box(Color(0.28, 0.33, 0.25)))
	theme.set_stylebox("pressed", "Button", _box(Color(0.36, 0.44, 0.30)))
	theme.set_stylebox("disabled", "Button", _box(Color(0.14, 0.15, 0.14)))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.3))
	return theme


static func _box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(8)
	box.set_content_margin_all(8)
	return box
