@tool
extends EditorInspectorPlugin


func _can_handle(object: Object) -> bool:
	var script: Script = object.get_script()
	return script != null and script.resource_path == "res://scripts/scene_changer.gd"


func _parse_begin(_object: Object) -> void:
	add_custom_control(preload("list_editor.gd").new())
