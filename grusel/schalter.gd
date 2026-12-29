## Der versteckte Schalter auf der Wärmepumpe: startet (und beendet) die Grusel-Edition.
## VR: im einfachen Modus die Hand an den Knopf halten und Grip drücken. Er hängt wie Fenster
## und Türen in der Gruppe "greifbar", raffstore.gd ruft greife() auf.
## Desktop (zum Testen): Knopf anschauen, rechte Maustaste.
extends Node3D

signal gedrueckt

const MAUS_LAYER: int = 16
const REICHWEITE := 0.22

var _knopf: MeshInstance3D


func _ready() -> void:
	add_to_group("greifbar")
	_teil(BoxMesh.new(), Vector3(0.11, 0.04, 0.11), Vector3(0, 0.02, 0), Color(0.18, 0.18, 0.19))
	var pilz := CylinderMesh.new()
	pilz.top_radius = 0.028
	pilz.bottom_radius = 0.033
	pilz.height = 0.03
	_knopf = _teil(pilz, Vector3.ZERO, Vector3(0, 0.055, 0), Color(0.75, 0.05, 0.04))

	var area := Area3D.new()
	area.collision_layer = MAUS_LAYER
	area.collision_mask = 0
	area.set_meta("maus", druecke)
	add_child(area)
	var form := CollisionShape3D.new()
	var quader := BoxShape3D.new()
	quader.size = Vector3(0.16, 0.14, 0.16)
	form.shape = quader
	form.position.y = 0.05
	area.add_child(form)


func _teil(mesh: PrimitiveMesh, groesse: Vector3, pos: Vector3, farbe: Color) -> MeshInstance3D:
	if mesh is BoxMesh:
		mesh.size = groesse
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = farbe
	mesh.material = material
	var teil := MeshInstance3D.new()
	teil.mesh = mesh
	teil.position = pos
	teil.set_meta("leuchtet", true)     # bleibt auch in der Nacht sichtbar
	add_child(teil)
	return teil


## Schnittstelle der Gruppe "greifbar".
func greife(hand: Vector3) -> Dictionary:
	if not visible or hand.distance_to(global_position + Vector3.UP * 0.06) > REICHWEITE:
		return {}
	druecke()
	return {"grusel": true}


func ziehe(_griff: Dictionary, _hand: Vector3) -> void:
	pass


func druecke() -> void:
	if not visible:
		return
	var tween := create_tween()
	tween.tween_property(_knopf, "position:y", 0.043, 0.06)
	tween.tween_property(_knopf, "position:y", 0.055, 0.2)
	gedrueckt.emit()
