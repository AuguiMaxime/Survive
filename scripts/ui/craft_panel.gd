class_name CraftPanel
extends PanelContainer
## Fenêtre Fabrication / Construction avec l'arbre de déblocage par XP.
## Chaque plan : débloquer (points), puis fabriquer (objet) ou construire.

signal build_requested(recipe_id: String)

var player: Player
var _tab := "item"
var _header: Label
var _list: VBoxContainer
var _tab_buttons := {}


func setup(p: Player) -> void:
	player = p
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.08, 0.95)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	add_theme_stylebox_override("panel", style)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	_header = Label.new()
	_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_header)
	var close := Button.new()
	close.text = "  Fermer  "
	close.pressed.connect(hide)
	top.add_child(close)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	root.add_child(tabs)
	for entry: Array in [["item", "Objets"], ["structure", "Constructions"]]:
		var button := Button.new()
		button.text = "  %s  " % entry[1]
		button.toggle_mode = true
		button.pressed.connect(_select_tab.bind(entry[0]))
		tabs.add_child(button)
		_tab_buttons[entry[0]] = button

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)

	player.inventory.changed.connect(_refresh_if_open)
	Progression.changed.connect(_refresh_if_open)
	hide()


func open(tab := "") -> void:
	if tab != "":
		_tab = tab
	show()
	refresh()


func _select_tab(tab: String) -> void:
	_tab = tab
	refresh()


func _refresh_if_open() -> void:
	if visible:
		refresh.call_deferred()


func refresh() -> void:
	_header.text = "Fabrication — Niveau %d — %d point(s) à dépenser" % [Progression.level, Progression.unlock_points]
	for key: String in _tab_buttons:
		_tab_buttons[key].button_pressed = key == _tab
	for child in _list.get_children():
		child.queue_free()
	for id: String in Recipes.sorted_ids(_tab):
		_list.add_child(_make_row(id))


func _make_row(id: String) -> Control:
	var recipe := Recipes.get_recipe(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var info := Label.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_font_size_override("font_size", 16)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var station := ""
	if recipe.has("station"):
		station = "  [établi]" if recipe["station"] == "workbench" else "  [feu de camp]"
	info.text = "%s%s\n%s\nCoût (sac + coffres) : %s" % [recipe["name"], station, recipe["desc"], Recipes.cost_text(id, player)]
	row.add_child(info)

	var button := Button.new()
	button.custom_minimum_size = Vector2(190, 64)
	button.add_theme_font_size_override("font_size", 18)
	row.add_child(button)
	if not Progression.is_unlocked(id):
		if Progression.level < int(recipe["level"]):
			button.text = "Niveau %d" % int(recipe["level"])
			button.disabled = true
			info.modulate = Color(1, 1, 1, 0.45)
		else:
			button.text = "Débloquer (%d pt)" % int(recipe["points"])
			button.disabled = not Progression.can_unlock(id)
			button.pressed.connect(_on_unlock.bind(id))
		return row
	var reason := Recipes.blocker(player, id)
	button.text = "Fabriquer" if recipe["kind"] == "item" else "Construire"
	button.disabled = reason != ""
	if reason != "":
		button.tooltip_text = reason
		button.text += "\n" + reason
		button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(_on_action.bind(id))
	return row


func _on_unlock(id: String) -> void:
	if Progression.unlock(id):
		Sfx.play("levelup")
		Events.toast.emit("Plan débloqué : %s" % Recipes.get_recipe(id)["name"])
	refresh()


func _on_action(id: String) -> void:
	var recipe := Recipes.get_recipe(id)
	if Recipes.blocker(player, id) != "":
		return
	if recipe["kind"] == "structure":
		hide()
		build_requested.emit(id)
		return
	Recipes.pay(player, id)
	Sfx.play("craft")
	var left := player.inventory.add_item(recipe["result"], int(recipe["count"]))
	Progression.add_xp(3)
	Events.toast.emit("%s fabriqué(e)%s" % [recipe["name"], " (sac plein, une partie est perdue)" if left > 0 else ""])
	refresh()
