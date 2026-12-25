@tool
extends VBoxContainer

const SceneList := preload("res://scripts/scene_list.gd")
const LIST_PATH := "res://scenes/scene_list.tres"

var _list: Resource
var _tree: Tree
var _folder: Label


func _ready() -> void:
	_list = load(LIST_PATH) if ResourceLoader.exists(LIST_PATH) else SceneList.new()

	var header := HBoxContainer.new()
	add_child(header)
	_folder = Label.new()
	_folder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_folder.clip_text = true
	_folder.mouse_filter = Control.MOUSE_FILTER_PASS
	header.add_child(_folder)
	_add_button(header, "Ordner…", _choose_folder)
	_add_button(header, "Neu einlesen", _reload)

	_tree = Tree.new()
	_tree.hide_root = true
	_tree.custom_minimum_size = Vector2(0, 320)
	_tree.set_drag_forwarding(_drag, _can_drop, _drop)
	_tree.item_edited.connect(_on_item_edited)
	add_child(_tree)

	var hint := Label.new()
	hint.text = "Ziehen = Reihenfolge, Haken = aktiv.\nDie oberste aktive Szene ist die Startszene."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)

	_reload()


func _add_button(parent: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)


func _reload() -> void:
	var scenes: PackedStringArray = _list.scenes
	var disabled: PackedStringArray = _list.disabled
	_list.sync_with_folder()
	if scenes != _list.scenes or disabled != _list.disabled:
		_save()
	_refresh()


func _refresh() -> void:
	_folder.text = _list.folder
	_folder.tooltip_text = _list.folder
	_tree.clear()
	var root := _tree.create_item()
	var start: String = _list.first()
	for path: String in _list.scenes:
		var item := _tree.create_item(root)
		item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		item.set_editable(0, true)
		item.set_checked(0, not _list.disabled.has(path))
		item.set_text(0, path.get_file().get_basename() + ("   ▶ Start" if path == start else ""))
		item.set_tooltip_text(0, path)
		item.set_metadata(0, path)


func _on_item_edited() -> void:
	var item := _tree.get_edited()
	set_enabled(item.get_metadata(0), item.is_checked(0))


func set_enabled(path: String, enabled: bool) -> void:
	var off: PackedStringArray = _list.disabled.duplicate()
	if enabled:
		if off.has(path):
			off.remove_at(off.find(path))
	elif not off.has(path):
		off.append(path)
	_list.disabled = off
	_save()
	_refresh.call_deferred()


func _drag(at: Vector2) -> Variant:
	var item := _tree.get_item_at_position(at)
	if item == null:
		return null
	var preview := Label.new()
	preview.text = item.get_text(0)
	_tree.set_drag_preview(preview)
	return {"scene_list_path": item.get_metadata(0)}


func _can_drop(at: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.has("scene_list_path")):
		return false
	_tree.drop_mode_flags = Tree.DROP_MODE_INBETWEEN
	return _tree.get_item_at_position(at) != null


func _drop(at: Vector2, data: Variant) -> void:
	var target := _tree.get_item_at_position(at)
	move(data["scene_list_path"], target.get_metadata(0), _tree.get_drop_section_at_position(at) > 0)


## Verschiebt `path` vor (oder hinter) `target`.
func move(path: String, target: String, after: bool) -> void:
	if path == target:
		return
	var order: PackedStringArray = _list.scenes.duplicate()
	order.remove_at(order.find(path))
	order.insert(order.find(target) + (1 if after else 0), path)
	_list.scenes = order
	_save()
	_refresh.call_deferred()


func _choose_folder() -> void:
	var dialog := EditorFileDialog.new()
	dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
	dialog.access = EditorFileDialog.ACCESS_RESOURCES
	dialog.dir_selected.connect(func(dir: String) -> void:
		_list.folder = dir
		_save()
		_reload())
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_file_dialog()


func _save() -> void:
	var error := ResourceSaver.save(_list, LIST_PATH)
	if error != OK:
		push_error("Szenenliste konnte nicht gespeichert werden: %s" % error_string(error))
