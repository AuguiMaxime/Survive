extends Control
## Menu principal : Continuer (si une sauvegarde existe), Nouvelle partie, Quitter.

var _continue_button: Button
var _confirm_panel: PanelContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.make(24)

	var background := ColorRect.new()
	background.color = Color(0.07, 0.09, 0.07)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var title := Label.new()
	title.text = "SURVIVE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(0.75, 0.85, 0.6))
	box.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Le monde est tombé. Pas vous."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", Color(0.7, 0.7, 0.65))
	box.add_child(subtitle)
	box.add_child(Control.new())  # espace

	var summary := SaveManager.save_summary()
	_continue_button = _add_button(box, "Continuer", _on_continue)
	if summary.is_empty():
		_continue_button.disabled = true
	else:
		_continue_button.text = "Continuer  (Jour %d · Niveau %d)" % [summary["day"], summary["level"]]
	_add_button(box, "Nouvelle partie", _on_new_game)
	if OS.get_name() != "Web":
		_add_button(box, "Quitter", func() -> void: get_tree().quit())

	var version := Label.new()
	version.text = "v%s" % ProjectSettings.get_setting("application/config/version", "")
	version.add_theme_font_size_override("font_size", 14)
	version.add_theme_color_override("font_color", Color(1, 1, 1, 0.4))
	version.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	version.position = Vector2(12, -28)
	add_child(version)

	_build_confirm()


func _add_button(parent: Control, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(420, 72)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _build_confirm() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_confirm_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.10, 0.10, 0.98)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24)
	_confirm_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_confirm_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_confirm_panel.add_child(box)
	var label := Label.new()
	label.text = "Commencer une nouvelle partie ?\nLa partie en cours sera effacée."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var yes := Button.new()
	yes.text = "  Oui, recommencer  "
	yes.custom_minimum_size = Vector2(0, 60)
	yes.pressed.connect(_start_new_game)
	row.add_child(yes)
	var no := Button.new()
	no.text = "  Annuler  "
	no.custom_minimum_size = Vector2(0, 60)
	no.pressed.connect(_confirm_panel.hide)
	row.add_child(no)
	_confirm_panel.hide()


func _on_continue() -> void:
	if SaveManager.load_game():
		SaveManager.start_game()
	else:
		_continue_button.disabled = true
		_continue_button.text = "Sauvegarde illisible"


func _on_new_game() -> void:
	if SaveManager.has_save():
		_confirm_panel.show()
	else:
		_start_new_game()


func _start_new_game() -> void:
	SaveManager.delete_save()
	SaveManager.new_game()
	SaveManager.start_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _confirm_panel != null and _confirm_panel.visible:
			_confirm_panel.hide()
		else:
			get_tree().quit()
