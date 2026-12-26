## Gebackene Flächen auf den richtigen UV-Satz legen.
##
## Meshes, die im Bake zusätzlich ein PBR-Material führen, behalten beide UV-Sätze; das gebackene
## Bild gehört dann zu TEXCOORD_1. Godots glTF-Import beachtet das nicht und liest TEXCOORD_0,
## was ein Flickenmuster ergibt. Betroffen ist genau: Material "Baked_*" auf einer Fläche mit UV2.
extends Node3D

const SHADER := preload("res://assets/materials/bake_uv2.gdshader")


func _ready() -> void:
	var materialien := {}
	for knoten: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var mesh := knoten.mesh as ArrayMesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var alt := mesh.surface_get_material(i) as BaseMaterial3D
			if alt == null or not alt.resource_name.begins_with("Baked_"):
				continue
			if not mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TEX_UV2:
				continue
			if not materialien.has(alt):
				var neu := ShaderMaterial.new()
				neu.shader = SHADER
				neu.set_shader_parameter("atlas", alt.albedo_texture)
				materialien[alt] = neu
			knoten.set_surface_override_material(i, materialien[alt])
