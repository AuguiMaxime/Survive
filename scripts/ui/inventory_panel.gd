class_name InventoryPanel
extends PanelContainer
## Fenêtre d'inventaire en cases.
## - Seule : toucher une case la sélectionne, puis Utiliser/Équiper ou Jeter.
## - Avec un conteneur ouvert : toucher une case la transfère de l'autre côté.

const SLOT_SIZE := Vector2(72, 72)
const MAX_OPEN_DISTANCE := 110.0

var player: Player
## Conteneur ouvert (LootContainer ou coffre) : un Node2D qui a `inventory`.
var container: Node2D = null
var selected := -1

var _title: Label
var _container_box: VBoxContainer
var _container_label: Label
var _container_grid: GridContainer
var _player_grid: GridContainer
var _info: Label
var _use_button: Button
var _drop_button: Button
var _take_all_button: Button


func setup(p: Player) -> void:
	player = p
	player.inventory.changed.connect(_refresh_if_open)
	player.equipment_changed.connect(_refresh_if_open)
	_build()
	hide()


func _build() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.08, 0.94)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	add_theme_stylebox_override("panel", style)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var header := HBoxContainer.new()
	root.add_child(header)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close := Button.new()
	close.text = "  Fermer  "
	close.pressed.connect(close_panel)
	header.add_child(close)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	root.add_child(columns)

	_container_box = VBoxContainer.new()
	columns.add_child(_container_box)
	_container_label = Label.new()
	_container_box.add_child(_container_label)
	_container_grid = GridContainer.new()
	_container_grid.columns = 4
	_container_box.add_child(_container_grid)
	_take_all_button = Button.new()
	_take_all_button.text = "Tout prendre"
	_take_all_button.pressed.connect(_take_all)
	_container_box.add_child(_take_all_button)

	var player_box := VBoxContainer.new()
	columns.add_child(player_box)
	var bag_label := Label.new()
	bag_label.text = "Sac à dos"
	player_box.add_child(bag_label)
	_player_grid = GridContainer.new()
	_player_grid.columns = 5
	player_box.add_child(_player_grid)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	root.add_child(footer)
	_info = Label.new()
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.custom_minimum_size = Vector2(300, 0)
	footer.add_child(_info)
	_use_button = Button.new()
	_use_button.text = "  Utiliser  "
	_use_button.pressed.connect(_on_use)
	footer.add_child(_use_button)
	_drop_button = Button.new()
	_drop_button.text = "  Jeter  "
	_drop_button.pressed.connect(_on_drop)
	footer.add_child(_drop_button)


func open_inventory() -> void:
	_set_container(null)
	selected = -1
	show()
	refresh()


func open_container(c: Node2D) -> void:
	_set_container(c)
	selected = -1
	show()
	refresh()


func close_panel() -> void:
	_set_container(null)
	hide()


func toggle_inventory() -> void:
	if visible:
		close_panel()
	else:
		open_inventory()


func _set_container(c: Node2D) -> void:
	if container != null and is_instance_valid(container) \
			and _cinv().changed.is_connected(_refresh_if_open):
		_cinv().changed.disconnect(_refresh_if_open)
	container = c
	if container != null:
		_cinv().changed.connect(_refresh_if_open)


func _process(_delta: float) -> void:
	if not visible:
		return
	if player.is_dead:
		close_panel()
	elif container != null and (not is_instance_valid(container)
			or container.global_position.distance_to(player.global_position) > MAX_OPEN_DISTANCE):
		close_panel()


func _refresh_if_open() -> void:
	if visible:
		refresh.call_deferred()


func refresh() -> void:
	if not visible:
		return
	var has_container := container != null and is_instance_valid(container)
	_container_box.visible = has_container
	_title.text = ("Fouille" if container is LootContainer else "Stockage") if has_container else "Inventaire"
	if has_container:
		_container_label.text = str(container.call("display_name"))
		_fill_grid(_container_grid, _cinv(), true)
	_fill_grid(_player_grid, player.inventory, false)
	_update_info()


func _fill_grid(grid: GridContainer, inv: Inventory, is_container: bool) -> void:
	for child in grid.get_children():
		child.queue_free()
	for i in inv.size():
		grid.add_child(_make_slot(inv, i, is_container))


func _make_slot(inv: Inventory, index: int, is_container: bool) -> Button:
	var button := Button.new()
	button.custom_minimum_size = SLOT_SIZE
	button.add_theme_font_size_override("font_size", 13)
	button.clip_text = true
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.18, 0.19, 0.18)
	style.set_corner_radius_all(6)
	style.set_border_width_all(2)
	style.border_color = Color(0.3, 0.3, 0.3)
	var slot: Variant = inv.get_slot(index)
	if slot != null:
		var def := ItemDB.get_item(slot["id"])
		style.bg_color = (def["color"] as Color).darkened(0.45)
		var text: String = def["name"]
		if int(slot["count"]) > 1:
			text += "\nx%d" % int(slot["count"])
		if def.has("durability"):
			text += "\n%d%%" % int(100.0 * float(slot["durability"]) / float(def["durability"]))
		button.text = text
	if not is_container:
		if index == player.equipped_index:
			style.border_color = Color(0.95, 0.75, 0.2)
		if index == selected and container == null:
			style.border_color = Color(1, 1, 1)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", style)
	button.add_theme_stylebox_override("pressed", style)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_on_slot_pressed.bind(inv, index, is_container))
	return button


func _on_slot_pressed(inv: Inventory, index: int, is_container: bool) -> void:
	if container != null and is_instance_valid(container):
		if inv.get_slot(index) == null:
			return
		var destination := player.inventory if is_container else _cinv()
		if not is_container and index == player.equipped_index:
			player.equipped_index = -1
		if inv.move_slot_to(index, destination):
			Sfx.play("pickup")
			if is_container and container is LootContainer:
				Progression.add_xp(1)
		else:
			Events.toast.emit("Plus de place")
		return
	selected = index
	refresh()


func _take_all() -> void:
	if container == null or not is_instance_valid(container):
		return
	var inv := _cinv()
	for i in inv.size():
		if inv.get_slot(i) != null and inv.move_slot_to(i, player.inventory) and container is LootContainer:
			Progression.add_xp(1)
		if not is_instance_valid(container):
			break


func _update_info() -> void:
	var slot: Variant = player.inventory.get_slot(selected)
	var show_actions := container == null and slot != null
	_use_button.visible = show_actions
	_drop_button.visible = show_actions
	if container != null:
		_info.text = "Touchez un objet pour le déplacer."
		return
	if slot == null:
		_info.text = "Arme : %s" % player.get_weapon()["name"]
		return
	var def := ItemDB.get_item(slot["id"])
	match def.get("kind"):
		"weapon":
			_use_button.text = "  Ranger  " if selected == player.equipped_index else "  Équiper  "
			_info.text = "%s — dégâts %d" % [def["name"], int(def["damage"])]
		"consumable":
			_use_button.text = "  Utiliser  "
			_info.text = def["name"]
		_:
			_use_button.text = "  Utiliser  "
			_info.text = "%s (matériau)" % def["name"]


func _on_use() -> void:
	player.use_slot(selected)
	if player.inventory.get_slot(selected) == null:
		selected = -1
	refresh()


func _on_drop() -> void:
	player.drop_slot(selected)
	selected = -1
	refresh()


func _cinv() -> Inventory:
	return container.get("inventory") as Inventory
