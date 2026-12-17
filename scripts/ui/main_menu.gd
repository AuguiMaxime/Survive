extends Control
## Menu principal : 3 emplacements de sauvegarde (Jouer / Nouvelle / Effacer), Quitter.

var _slots_box: VBoxContainer
var _confirm_panel: PanelContainer
var _confirm_label: Label
var _confirm_action: Callable
var _join_panel: PanelContainer
var _ip_edit: LineEdit
var _join_status: Label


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
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	var title := Label.new()
	title.text = "SURVIVE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.75, 0.85, 0.6))
	box.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Le monde est tombé. Pas vous."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", Color(0.7, 0.7, 0.65))
	box.add_child(subtitle)

	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 10)
	box.add_child(_slots_box)
	_refresh_slots()

	var join := _add_button(box, "Rejoindre un ami (coop)", _open_join)
	join.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	join.custom_minimum_size = Vector2(380, 60)

	if OS.get_name() != "Web":
		var quit := _add_button(box, "Quitter", func() -> void: get_tree().quit())
		quit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		quit.custom_minimum_size = Vector2(260, 60)

	var version := Label.new()
	version.text = "v%s" % ProjectSettings.get_setting("application/config/version", "")
	version.add_theme_font_size_override("font_size", 14)
	version.add_theme_color_override("font_color", Color(1, 1, 1, 0.4))
	version.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	version.position = Vector2(12, -28)
	add_child(version)

	_build_confirm()
	_build_join()
	Net.status_changed.connect(func(text: String) -> void: _join_status.text = text)


## Une ligne par emplacement : résumé + boutons.
func _refresh_slots() -> void:
	for child in _slots_box.get_children():
		child.queue_free()
	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		var path := SaveManager.slot_path(slot)
		var summary := SaveManager.save_summary(path)
		var panel := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.13, 0.16, 0.13, 0.95)
		style.set_corner_radius_all(8)
		style.set_content_margin_all(10)
		panel.add_theme_stylebox_override("panel", style)
		_slots_box.add_child(panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		panel.add_child(row)
		var label := Label.new()
		label.custom_minimum_size = Vector2(380, 0)
		label.add_theme_font_size_override("font_size", 20)
		if summary.is_empty():
			label.text = "Emplacement %d\n— vide —" % slot
			label.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
		else:
			label.text = "Emplacement %d\nJour %d · Niveau %d · %s" % [
				slot, summary["day"], summary["level"], _format_date(str(summary["saved_at"]))]
		row.add_child(label)
		if not summary.is_empty():
			_add_small(row, "Jouer", _on_play.bind(slot))
		_add_small(row, "Nouvelle", _on_new_game.bind(slot, not summary.is_empty()))
		if not summary.is_empty():
			_add_small(row, "Effacer", _on_delete.bind(slot))


func _format_date(iso: String) -> String:
	# "2026-12-16 14:05:33" -> "16/12 14:05"
	if iso.length() < 16:
		return iso
	return "%s/%s %s" % [iso.substr(8, 2), iso.substr(5, 2), iso.substr(11, 5)]


func _add_small(parent: Control, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = "  %s  " % text
	button.custom_minimum_size = Vector2(120, 64)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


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
	_confirm_label = Label.new()
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_confirm_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var yes := Button.new()
	yes.text = "  Oui  "
	yes.custom_minimum_size = Vector2(140, 60)
	yes.pressed.connect(func() -> void:
		_confirm_panel.hide()
		_confirm_action.call())
	row.add_child(yes)
	var no := Button.new()
	no.text = "  Annuler  "
	no.custom_minimum_size = Vector2(0, 60)
	no.pressed.connect(_confirm_panel.hide)
	row.add_child(no)
	_confirm_panel.hide()


func _build_join() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_join_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.12, 0.10, 0.98)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24)
	_join_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_join_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_join_panel.add_child(box)
	var label := Label.new()
	label.text = "Rejoindre la partie d'un ami (même Wi-Fi).\nSur son téléphone : Pause > Coop, puis tapez l'adresse affichée."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	box.add_child(label)
	_ip_edit = LineEdit.new()
	_ip_edit.text = Net.last_ip
	_ip_edit.placeholder_text = "192.168.1.10"
	_ip_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	_ip_edit.custom_minimum_size = Vector2(420, 60)
	_ip_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_ip_edit)
	_join_status = Label.new()
	_join_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_join_status.add_theme_font_size_override("font_size", 16)
	_join_status.add_theme_color_override("font_color", Color(0.9, 0.85, 0.5))
	box.add_child(_join_status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_add_small(row, "Rejoindre", func() -> void:
		var ip := _ip_edit.text.strip_edges()
		if ip.is_empty():
			_join_status.text = "Entrez l'adresse de votre ami."
			return
		var err := Net.join(ip)
		if err != OK:
			_join_status.text = "Erreur : %s" % error_string(err))
	_add_small(row, "Annuler", func() -> void:
		Net.leave()
		_join_panel.hide())
	_join_panel.hide()


func _open_join() -> void:
	_join_status.text = ""
	_join_panel.show()


func _ask(text: String, action: Callable) -> void:
	_confirm_label.text = text
	_confirm_action = action
	_confirm_panel.show()


func _on_play(slot: int) -> void:
	SaveManager.select_slot(slot)
	if SaveManager.load_game():
		SaveManager.start_game()
	else:
		_ask("Sauvegarde illisible.\nL'effacer ?", _delete_slot.bind(slot))


func _on_new_game(slot: int, occupied: bool) -> void:
	if occupied:
		_ask("Nouvelle partie dans l'emplacement %d ?\nLa partie qui s'y trouve sera effacée." % slot,
			_start_new_game.bind(slot))
	else:
		_start_new_game(slot)


func _on_delete(slot: int) -> void:
	_ask("Effacer l'emplacement %d ?\nC'est définitif." % slot, _delete_slot.bind(slot))


func _delete_slot(slot: int) -> void:
	SaveManager.select_slot(slot)
	SaveManager.delete_save()
	_refresh_slots()


func _start_new_game(slot: int) -> void:
	SaveManager.select_slot(slot)
	SaveManager.delete_save()
	SaveManager.new_game()
	SaveManager.start_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _confirm_panel != null and _confirm_panel.visible:
			_confirm_panel.hide()
		elif _join_panel != null and _join_panel.visible:
			Net.leave()
			_join_panel.hide()
		else:
			get_tree().quit()
