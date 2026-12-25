## Drehflügel öffnen und schließen.
##
## Braucht aus Blender nur den normalen Export: jeder Flügel ist ein eigenes Mesh
## "<Fenster>_Flügel_<Feld>" mit Ursprung am Band. Geschlossen steht er wie der
## "<Fenster>_Rahmen"; die Bandseite ergibt sich aus der Lage des Meshes.
## Dachfenster bleiben außen vor. Bedient wird über den Knoten "Raffstores" (raffstore.gd).
extends Node

const SCHALTER_LAYER: int = 8

@export var modell: NodePath = ^"../Modell"
@export var oeffnung: float = 90.0     # Grad, nach innen
@export var tempo: float = 70.0        # Grad pro Sekunde

var _fluegel: Array[Dictionary] = []


func _ready() -> void:
	var wurzel := get_node_or_null(modell)
	if wurzel == null:
		push_warning("Drehfenster: Modell nicht gefunden.")
		return
	for mesh: MeshInstance3D in wurzel.find_children("*_Flügel_*", "MeshInstance3D", true, false):
		_erfasse(mesh)
	_finde_paare()


func _erfasse(mesh: MeshInstance3D) -> void:
	var teile := String(mesh.name).split("_Flügel_")
	var rahmen: Node3D = null
	for nachbar in mesh.get_parent().get_children():
		if String(nachbar.name).begins_with(teile[0] + "_Rahmen"):
			rahmen = nachbar
	# Dachfenster liegen schräg
	if rahmen == null or mesh.basis.y.normalized().dot(Vector3.UP) < 0.99:
		return

	var box := mesh.mesh.get_aabb()
	var stand := angle_difference(rahmen.rotation.y, mesh.rotation.y)   # evtl. offen exportiert
	var fluegel := {
		"mesh": mesh, "fenster": teile[0], "feld": teile[1].get_slice("_", 0).to_int(),
		"links": box.get_center().x > 0.0, "breite": box.size.x,
		"zu": rahmen.rotation.y, "stand": stand, "ziel": stand,
		"griff": _hat_griff(mesh), "partner": -1,
	}
	_fluegel.append(fluegel)

	var area := Area3D.new()
	area.collision_layer = SCHALTER_LAYER
	area.collision_mask = 0
	area.set_meta("trigger", schalte.bind(_fluegel.size() - 1))
	mesh.add_child(area)
	area.position = box.get_center()
	var form := CollisionShape3D.new()
	var quader := BoxShape3D.new()
	quader.size = Vector3(box.size.x, box.size.y, maxf(box.size.z, 0.08))
	form.shape = quader
	area.add_child(form)


func _hat_griff(mesh: MeshInstance3D) -> bool:
	for i in mesh.mesh.get_surface_count():
		var material := mesh.mesh.surface_get_material(i)
		if material and ("stainless" in material.resource_name or "Edelstahl" in material.resource_name):
			return true
	return false


## Stulp: zwei Flügel ohne Pfosten dazwischen, nur einer hat einen Griff.
func _finde_paare() -> void:
	for i in _fluegel.size():
		for j in _fluegel.size():
			var a := _fluegel[i]
			var b := _fluegel[j]
			if a.fenster != b.fenster or a.mesh.get_parent() != b.mesh.get_parent():
				continue
			if b.feld != a.feld + 1 or not a.links or b.links or a.griff == b.griff:
				continue
			var abstand: float = a.mesh.position.distance_to(b.mesh.position)
			if absf(abstand - a.breite - b.breite) < 0.25:
				a.partner = j
				b.partner = i


func schalte(index: int) -> void:
	var f := _fluegel[index]
	var auf: bool = absf(f.ziel) < 0.02
	_setze(f, auf)
	# Der Stehflügel geht nur mit offenem Gangflügel auf, und vor diesem wieder zu
	if f.partner >= 0 and auf != f.griff:
		_setze(_fluegel[f.partner], auf)


func _setze(f: Dictionary, auf: bool) -> void:
	var richtung := 1.0 if f.links else -1.0
	f.ziel = richtung * deg_to_rad(oeffnung) if auf else 0.0


func _process(delta: float) -> void:
	for f in _fluegel:
		if f.stand == f.ziel:
			continue
		f.stand = move_toward(f.stand, f.ziel, deg_to_rad(tempo) * delta)
		f.mesh.rotation.y = f.zu + f.stand
