@tool
extends EditorPlugin

var _inspector: EditorInspectorPlugin


func _enter_tree() -> void:
	_inspector = preload("inspector.gd").new()
	add_inspector_plugin(_inspector)


func _exit_tree() -> void:
	remove_inspector_plugin(_inspector)
