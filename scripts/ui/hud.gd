class_name Hud
extends CanvasLayer
## Interface de jeu : jauges, horloge, niveau, joystick, boutons, messages,
## inventaire et écrans de sommeil / mort.

const BAR_COLORS := {
	"health": Color(0.85, 0.22, 0.22),
	"hunger": Color(0.90, 0.60, 0.20),
	"thirst": Color(0.30, 0.60, 0.95),
	"energy": Color(0.65, 0.50, 0.90),
}
const BAR_NAMES := {"health": "Santé", "hunger": "Faim", "thirst": "Soif", "energy": "Énergie"}

var player: Player
var root: Control
var joystick: TouchJoystick
var inventory_panel: InventoryPanel
var attack_button: HudButton
var bag_button: HudButton
var craft_button: HudButton
var place_button: HudButton
var cancel_build_button: HudButton
var craft_panel: CraftPanel
var build: BuildController

var _bars := {}
var _clock: Label
var _level: Label
var _weapon: Label
var _toast: Label
var _toast_time := 0.0
var _overlay: ColorRect
var _overlay_label: Label
var _wake_button: Button
var _pause_button: Button
var _pause_panel: PanelContainer
var _save_label: Label
var _coop_button: Button
var _coop_label: Label


func setup(p: Player) -> void:
	player = p
	layer = 10
	# L'interface reste active quand le jeu est en pause.
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.make(20)
	add_child(root)

	_build_overlay()
	_build_bars()
	_build_top_labels()

	joystick = TouchJoystick.new()
	joystick.blocker = blocks_point
	root.add_child(joystick)

	attack_button = HudButton.new()
	attack_button.setup(72.0, "Frapper", "attack")
	add_child(attack_button)
	bag_button = HudButton.new()
	bag_button.setup(44.0, "Sac")
	bag_button.pressed.connect(func() -> void:
		craft_panel.hide()
		inventory_panel.toggle_inventory())
	add_child(bag_button)
	craft_button = HudButton.new()
	craft_button.setup(44.0, "Craft")
	craft_button.pressed.connect(toggle_craft)
	add_child(craft_button)
	place_button = HudButton.new()
	place_button.setup(56.0, "Poser")
	place_button.base_color = Color(0.3, 0.9, 0.4, 0.3)
	place_button.pressed.connect(func() -> void: build.confirm())
	add_child(place_button)
	cancel_build_button = HudButton.new()
	cancel_build_button.setup(40.0, "Annuler")
	cancel_build_button.base_color = Color(0.9, 0.3, 0.3, 0.3)
	cancel_build_button.pressed.connect(func() -> void: build.cancel())
	add_child(cancel_build_button)
	place_button.hide()
	cancel_build_button.hide()

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	inventory_panel = InventoryPanel.new()
	inventory_panel.setup(player)
	center.add_child(inventory_panel)
	craft_panel = CraftPanel.new()
	craft_panel.setup(player)
	center.add_child(craft_panel)
	_build_dialog(center)

	_pause_button = Button.new()
	_pause_button.text = "II"
	_pause_button.custom_minimum_size = Vector2(56, 56)
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.pressed.connect(toggle_pause_menu)
	root.add_child(_pause_button)
	_build_pause_menu()

	# Ajouté en dernier pour rester au-dessus de l'inventaire.
	_toast = Label.new()
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	root.add_child(_toast)

	player.stats.changed.connect(_update_bars)
	player.died.connect(_on_player_died)
	player.respawned.connect(_on_player_respawned)
	player.sleep_changed.connect(_on_sleep_changed)
	player.equipment_changed.connect(_update_weapon)
	Events.toast.connect(show_toast)
	Events.container_opened.connect(_on_container_opened)
	Events.dialog_requested.connect(show_dialog)
	Progression.changed.connect(_update_level)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_update_bars()
	_update_level()
	_update_weapon()


func _build_bars() -> void:
	var panel := VBoxContainer.new()
	panel.position = Vector2(16, 12)
	panel.add_theme_constant_override("separation", 4)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	for key: String in BAR_NAMES:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(row)
		var label := Label.new()
		label.text = BAR_NAMES[key]
		label.custom_minimum_size = Vector2(90, 0)
		label.add_theme_font_size_override("font_size", 16)
		row.add_child(label)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(170, 16)
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.5)
		bg.set_corner_radius_all(4)
		var fill := StyleBoxFlat.new()
		fill.bg_color = BAR_COLORS[key]
		fill.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		_bars[key] = bar


func _build_top_labels() -> void:
	_clock = Label.new()
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.add_theme_font_size_override("font_size", 24)
	_clock.add_theme_color_override("font_outline_color", Color.BLACK)
	_clock.add_theme_constant_override("outline_size", 6)
	root.add_child(_clock)
	_level = Label.new()
	_level.add_theme_font_size_override("font_size", 16)
	_level.add_theme_color_override("font_outline_color", Color.BLACK)
	_level.add_theme_constant_override("outline_size", 4)
	root.add_child(_level)
	_weapon = Label.new()
	_weapon.add_theme_font_size_override("font_size", 16)
	_weapon.add_theme_color_override("font_outline_color", Color.BLACK)
	_weapon.add_theme_constant_override("outline_size", 4)
	root.add_child(_weapon)


func _build_overlay() -> void:
	_overlay = ColorRect.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0, 0, 0, 0.6)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.hide()
	root.add_child(_overlay)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_overlay.add_child(box)
	_overlay_label = Label.new()
	_overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_label.add_theme_font_size_override("font_size", 30)
	box.add_child(_overlay_label)
	_wake_button = Button.new()
	_wake_button.text = "  Se réveiller  "
	_wake_button.pressed.connect(func() -> void: player.wake_up())
	box.add_child(_wake_button)


func _build_pause_menu() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_pause_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.08, 0.95)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24)
	_pause_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_pause_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_pause_panel.add_child(box)
	var title := Label.new()
	title.text = "Pause"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	box.add_child(title)
	for entry: Array in [
		["Reprendre", toggle_pause_menu],
		["Sauvegarder", _on_save_pressed],
		["Son : activé", _toggle_sound],
		["Coop : inviter des amis", _on_coop_pressed],
		["Menu principal", SaveManager.go_to_menu],
	]:
		var button := Button.new()
		button.text = entry[0]
		button.custom_minimum_size = Vector2(320, 64)
		button.add_theme_font_size_override("font_size", 24)
		button.pressed.connect(entry[1])
		box.add_child(button)
		if entry[1] == _on_coop_pressed:
			_coop_button = button
	_coop_label = Label.new()
	_coop_label.add_theme_font_size_override("font_size", 16)
	_coop_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coop_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coop_label.custom_minimum_size = Vector2(320, 0)
	box.add_child(_coop_label)
	_save_label = Label.new()
	_save_label.add_theme_font_size_override("font_size", 16)
	_save_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_save_label.add_theme_constant_override("outline_size", 4)
	_save_label.text = "Partie sauvegardée"
	_save_label.modulate.a = 0.0
	root.add_child(_save_label)
	_pause_panel.hide()


func toggle_pause_menu() -> void:
	var opening := not _pause_panel.visible
	if opening:
		inventory_panel.close_panel()
		_update_sound_button()
		craft_panel.hide()
	_pause_panel.visible = opening
	_update_coop()
	# En coop, le monde continue de tourner pendant la pause.
	get_tree().paused = opening and not Net.is_online()


func is_paused() -> bool:
	return _pause_panel.visible


## Ouvre la partie aux joueurs du même Wi-Fi (ils choisissent « Rejoindre »).
func _on_coop_pressed() -> void:
	if not Net.is_online():
		var err := Net.host()
		if err != OK:
			_coop_label.text = "Impossible d'ouvrir la partie (%s)" % error_string(err)
			return
		get_tree().paused = false
	_update_coop()


func _update_coop() -> void:
	if _coop_button == null:
		return
	_coop_button.visible = not Net.is_client()
	_coop_button.disabled = Net.is_host()
	if Net.is_host():
		var addresses := Net.local_addresses()
		_coop_label.text = "Partie ouverte (%d joueur(s)).\nVos amis : « Rejoindre » puis l'adresse %s" % [
			Net.player_count(), addresses[0] if not addresses.is_empty() else "IP de ce téléphone"]
	elif Net.is_client():
		_coop_label.text = "Coop : vous êtes dans la partie d'un ami (%d joueur(s))." % Net.player_count()
	else:
		_coop_label.text = "Les amis sur le même Wi-Fi pourront vous rejoindre."


func _toggle_sound() -> void:
	Sfx.set_muted(not Sfx.muted)
	_update_sound_button()


func _update_sound_button() -> void:
	for child in _pause_panel.get_child(0).get_children():
		if child is Button and child.text.begins_with("Son"):
			child.text = "Son : coupé" if Sfx.muted else "Son : activé"


func _on_save_pressed() -> void:
	if not SaveManager.save_game():
		show_toast("Impossible de sauvegarder maintenant")


func show_save_indicator() -> void:
	_save_label.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(1.5)
	tween.tween_property(_save_label, "modulate:a", 0.0, 0.8)


func _layout() -> void:
	var size := get_viewport().get_visible_rect().size
	_pause_button.position = Vector2(size.x - 72, 12)
	_save_label.position = Vector2(size.x - 330, 60)
	attack_button.position = Vector2(size.x - 130, size.y - 130)
	bag_button.position = Vector2(size.x - 70, size.y - 270)
	craft_button.position = Vector2(size.x - 185, size.y - 255)
	place_button.position = Vector2(size.x - 290, size.y - 100)
	cancel_build_button.position = Vector2(size.x - 300, size.y - 230)
	_clock.position = Vector2(size.x * 0.5 - 260, 10)
	_clock.size = Vector2(520, 30)
	_level.position = Vector2(size.x - 330, 12)
	_weapon.position = Vector2(size.x - 330, 36)
	_toast.position = Vector2(size.x * 0.5 - 300, size.y - 56)
	_toast.size = Vector2(600, 30)
	var box := _overlay.get_child(0) as Control
	box.position = size * 0.5 - Vector2(200, 60)
	box.size = Vector2(400, 120)


## Vrai si un point de l'écran est sur un élément d'interface
## (pour ne pas le traiter comme un tap dans le monde).
func blocks_point(pos: Vector2) -> bool:
	if _overlay.visible or _pause_panel.visible:
		return true
	if _pause_button.get_global_rect().has_point(pos):
		return true
	for button: HudButton in [attack_button, bag_button, craft_button, place_button, cancel_build_button]:
		if button.contains_point(pos):
			return true
	if craft_panel.visible and craft_panel.get_global_rect().has_point(pos):
		return true
	if _dialog.visible and _dialog.get_global_rect().has_point(pos):
		return true
	return inventory_panel.visible and inventory_panel.get_global_rect().has_point(pos)


func _process(delta: float) -> void:
	_clock.text = "%s%s · %s" % [GameTime.clock_text(), "  (nuit)" if GameTime.is_night() else "", Weather.display_name()]
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast.modulate.a = clampf(_toast_time / 0.5, 0.0, 1.0)
	if Input.is_action_just_pressed(&"ui_cancel"):
		toggle_pause_menu()
	if get_tree().paused:
		return
	if Input.is_action_just_pressed(&"place") and build != null and build.is_active():
		build.confirm()
	if Input.is_action_just_pressed(&"craft"):
		toggle_craft()
	if Input.is_action_just_pressed(&"inventory"):
		inventory_panel.toggle_inventory()


func show_toast(text: String) -> void:
	_toast.text = text
	_toast_time = 2.0
	_toast.modulate.a = 1.0


func _update_bars() -> void:
	var s := player.stats
	_bars["health"].value = s.health
	_bars["hunger"].value = s.hunger
	_bars["thirst"].value = s.thirst
	_bars["energy"].value = 100.0 - s.fatigue


func _update_level() -> void:
	var points := ""
	if Progression.unlock_points > 0:
		points = "  (+%d pt)" % Progression.unlock_points
	_level.text = "Niveau %d  —  %d / %d XP%s" % [Progression.level, Progression.xp, Progression.xp_to_next(), points]


func _update_weapon() -> void:
	_weapon.text = "Arme : %s" % player.get_weapon()["name"]


func _on_container_opened(container: Node, who: Node) -> void:
	if who == player:
		craft_panel.hide()
		inventory_panel.open_container(container as Node2D)


func _on_player_died() -> void:
	inventory_panel.close_panel()
	_overlay_label.text = "Vous êtes mort.\nTout ce que vous portiez est perdu."
	_wake_button.hide()
	_overlay.show()


func _on_player_respawned() -> void:
	_overlay.hide()
	_update_weapon()
	show_toast("Vous vous réveillez dans un lit...")


func _on_sleep_changed(sleeping: bool) -> void:
	if sleeping:
		inventory_panel.close_panel()
		craft_panel.hide()
		_overlay_label.text = "Zzz... vous dormez"
		_wake_button.show()
		_overlay.show()
	elif not player.is_dead:
		_overlay.hide()


# --- Fabrication et construction ---------------------------------------------

func set_build_controller(controller: BuildController) -> void:
	build = controller
	build.mode_changed.connect(_on_build_mode_changed)
	craft_panel.build_requested.connect(func(id: String) -> void: build.start(id))
	Events.crafting_requested.connect(func() -> void:
		inventory_panel.close_panel()
		craft_panel.open("item"))


func toggle_craft() -> void:
	if craft_panel.visible:
		craft_panel.hide()
	else:
		inventory_panel.close_panel()
		craft_panel.open()


func _on_build_mode_changed(active: bool) -> void:
	place_button.visible = active
	cancel_build_button.visible = active
	if active:
		show_toast("Touchez le sol pour placer, puis Poser")


# --- Dialogue (PNJ) -----------------------------------------------------------

var _dialog: PanelContainer
var _dialog_label: Label
var _dialog_buttons: HFlowContainer


func _build_dialog(parent: Control) -> void:
	_dialog = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.09, 0.07, 0.96)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(20)
	_dialog.add_theme_stylebox_override("panel", style)
	parent.add_child(_dialog)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_dialog.add_child(box)
	_dialog_label = Label.new()
	_dialog_label.custom_minimum_size = Vector2(520, 0)
	_dialog_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_dialog_label)
	# Plusieurs lignes de boutons si besoin (marchands).
	_dialog_buttons = HFlowContainer.new()
	_dialog_buttons.alignment = FlowContainer.ALIGNMENT_CENTER
	_dialog_buttons.custom_minimum_size = Vector2(520, 0)
	_dialog_buttons.add_theme_constant_override("h_separation", 12)
	_dialog_buttons.add_theme_constant_override("v_separation", 10)
	box.add_child(_dialog_buttons)
	_dialog.hide()


## Affiche un choix : options = [[texte, Callable], ...].
func show_dialog(text: String, options: Array) -> void:
	inventory_panel.close_panel()
	craft_panel.hide()
	_dialog_label.text = text
	for child in _dialog_buttons.get_children():
		child.queue_free()
	for option: Array in options:
		var button := Button.new()
		button.text = "  %s  " % option[0]
		button.custom_minimum_size = Vector2(0, 60)
		var callback: Callable = option[1]
		button.pressed.connect(func() -> void:
			_dialog.hide()
			callback.call())
		_dialog_buttons.add_child(button)
	_dialog.show()
