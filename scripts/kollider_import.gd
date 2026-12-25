## Import-Skript für assets/kollision/kollider.glb
## Legt alle Kollisionskörper auf Layer 1 (FPV-Player) und Layer 2 (VR-Floor-Snap/Teleport).
@tool
extends EditorScenePostImport


func _post_import(scene: Node) -> Object:
	for body in scene.find_children("*", "StaticBody3D", true, false):
		body.collision_layer = 3
	return scene
