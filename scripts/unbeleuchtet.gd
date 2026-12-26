## Stellt alle Materialien unterhalb dieses Knotens auf unbeleuchtet (für die Personen).
## Zur Laufzeit statt im Import, damit es einen neuen Export aus Blender übersteht.
extends Node3D


func _ready() -> void:
	var kopien := {}
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i) as BaseMaterial3D
			if material == null:
				continue
			if not kopien.has(material):
				var kopie: BaseMaterial3D = material.duplicate()
				kopie.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				kopien[material] = kopie
			mesh.set_surface_override_material(i, kopien[material])
