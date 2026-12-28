## Zwischenlösung für fehlerhaft gebackene Flächen: gibt den genannten Meshes ein schlichtes
## unbeleuchtetes Weiß. Wieder entfernen: Knoten "Ersatzmaterial" in a24_foto.tscn löschen,
## dann tools/foto_szenen.py laufen lassen (bzw. den Knoten auch in der Variante löschen).
extends Node

@export var modell: NodePath = ^"../Modell"
## Node-Namen wie in Godot (Punkte aus Blender werden zu Unterstrichen)
@export var meshes: PackedStringArray = ["EG_Möbel_white_plastic_01_001"]
@export var farbe := Color(0.8, 0.79, 0.77)


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = farbe
	for bezeichnung in meshes:
		var mesh := get_node(modell).find_child(bezeichnung, true, false) as MeshInstance3D
		if mesh:
			mesh.material_override = mat
		else:
			push_warning("Ersatzmaterial: %s nicht gefunden." % bezeichnung)
