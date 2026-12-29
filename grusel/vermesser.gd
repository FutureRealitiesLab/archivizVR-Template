## Der Vermesser: eine zu große Gestalt aus Zollstöcken mit rotem Laserauge.
## Ganz im Code gebaut (kein Modell nötig). Ursprung zwischen den Füßen, Gesicht nach +Z.
extends Node3D

const AUGE_HOEHE := 2.16
const HOLZ := Color(0.82, 0.62, 0.2)
const DUNKEL := Color(0.09, 0.08, 0.07)

var _holz := SurfaceTool.new()
var _dunkel := SurfaceTool.new()


func _ready() -> void:
	_holz.begin(Mesh.PRIMITIVE_TRIANGLES)
	_dunkel.begin(Mesh.PRIMITIVE_TRIANGLES)

	var huefte := Vector3(0.0, 1.12, -0.02)
	var brust := Vector3(-0.05, 1.76, 0.02)
	var hals := Vector3(0.02, 1.99, 0.09)
	# Beine im Zickzack wie ein halb aufgeklappter Zollstock
	for s: float in [-1.0, 1.0]:
		_kette([Vector3(s * 0.2, 0.0, 0.1), Vector3(s * 0.31, 0.6, 0.15), Vector3(s * 0.1, 1.12, -0.02)])
		_kette([Vector3(s * 0.2, 0.0, 0.1), Vector3(s * 0.22, 0.02, 0.27)])
	_kette([huefte, Vector3(0.11, 1.44, -0.1), brust, hals])
	_kette([Vector3(-0.27, 1.79, 0.0), brust, Vector3(0.27, 1.73, 0.0)])
	# zu lange Arme, ungleich geknickt
	_arm(-1.0, [Vector3(-0.27, 1.79, 0.0), Vector3(-0.6, 1.3, -0.06), Vector3(-0.38, 0.72, 0.17)])
	_arm(1.0, [Vector3(0.27, 1.73, 0.0), Vector3(0.5, 1.12, -0.04), Vector3(0.44, 0.58, 0.19)])

	# Kopf: ein schief sitzender Laser-Entfernungsmesser
	var kopf := Transform3D(Basis(Vector3.BACK, 0.3), Vector3(0.04, 2.13, 0.11))
	_quader(_dunkel, kopf, Vector3(0.17, 0.29, 0.1))
	_quader(_holz, kopf * Transform3D(Basis.IDENTITY, Vector3(0, -0.07, 0.052)), Vector3(0.11, 0.07, 0.008))

	_flaeche(_holz, HOLZ)
	_flaeche(_dunkel, DUNKEL)

	var auge := MeshInstance3D.new()
	var kugel := SphereMesh.new()
	kugel.radius = 0.026
	kugel.height = 0.052
	var rot := StandardMaterial3D.new()
	rot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rot.albedo_color = Color(1.0, 0.03, 0.0)
	kugel.material = rot
	auge.mesh = kugel
	auge.position = kopf * Vector3(0, 0.06, 0.055)
	auge.set_meta("leuchtet", true)
	add_child(auge)


func _arm(seite: float, punkte: Array) -> void:
	_kette(punkte)
	var hand: Vector3 = punkte[-1]
	for i in 3:        # drei lange Finger
		var spreizung := (i - 1) * 0.07
		var knick := hand + Vector3(seite * 0.02 + spreizung, -0.17, 0.05)
		_stab(hand, knick, 0.022)
		_stab(knick, knick + Vector3(spreizung * 0.4, -0.13, -0.04), 0.018)


func _kette(punkte: Array) -> void:
	for i in punkte.size() - 1:
		_stab(punkte[i], punkte[i + 1])
	for p: Vector3 in punkte:      # Nieten
		_quader(_dunkel, Transform3D(Basis.IDENTITY, p), Vector3(0.03, 0.03, 0.035))


## Ein Glied: flaches Holz mit Teilstrichen auf beiden Seiten.
func _stab(von: Vector3, nach: Vector3, breite := 0.055) -> void:
	var weg := nach - von
	var laenge := weg.length()
	var y := weg / laenge
	var x := y.cross(Vector3.BACK)
	x = Vector3.RIGHT if x.length() < 0.01 else x.normalized()
	var lage := Transform3D(Basis(x, y, x.cross(y)), von)
	_quader(_holz, lage * Transform3D(Basis.IDENTITY, Vector3(0, laenge * 0.5, 0)),
			Vector3(breite, laenge, 0.016))
	var nummer := 0
	var h := 0.03
	while h < laenge - 0.02:
		var strich := breite * (0.75 if nummer % 5 == 0 else 0.42)
		_quader(_dunkel, lage * Transform3D(Basis.IDENTITY, Vector3((breite - strich) * 0.5, h, 0)),
				Vector3(strich, 0.005, 0.018))
		h += 0.028
		nummer += 1


func _quader(ziel: SurfaceTool, lage: Transform3D, groesse: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = groesse
	ziel.append_from(box, 0, lage)


func _flaeche(netz: SurfaceTool, farbe: Color) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = farbe
	var mesh := MeshInstance3D.new()
	mesh.mesh = netz.commit()
	mesh.mesh.surface_set_material(0, material)
	add_child(mesh)
