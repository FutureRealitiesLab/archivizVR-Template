## Maßband: erster Druck setzt Punkt A, die Linie folgt, zweiter Druck setzt Punkt B,
## dritter Druck löscht. Wird von raffstore.gd erzeugt und bedient.
extends Node3D

const FARBE := Color(0.95, 0.55, 0.1)

## Wer gerade misst (Controller), damit nur er die Linie führt
var quelle: Node3D

var _phase := 0        # 0 leer, 1 Punkt A gesetzt, 2 fertig
var _a := Vector3.ZERO
var _linie: MeshInstance3D
var _punkt_a: MeshInstance3D
var _punkt_b: MeshInstance3D
var _text: Label3D


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = FARBE

	var box := BoxMesh.new()
	box.size = Vector3(0.004, 0.004, 1.0)
	box.material = mat
	_linie = _teil(box)

	var kugel := SphereMesh.new()
	kugel.radius = 0.008
	kugel.height = 0.016
	kugel.radial_segments = 12
	kugel.rings = 6
	kugel.material = mat
	_punkt_a = _teil(kugel)
	_punkt_b = _teil(kugel)

	_text = Label3D.new()
	_text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_text.no_depth_test = true        # nie in der Wand versteckt
	_text.font_size = 48
	_text.outline_size = 12
	_text.pixel_size = 0.001
	add_child(_text)
	visible = false


func _teil(mesh: Mesh) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	add_child(m)
	return m


## Schrift wächst mit dem Abstand, damit auch lange Maße lesbar bleiben.
func _process(_delta: float) -> void:
	var kamera := get_viewport().get_camera_3d()
	if visible and kamera:
		_text.pixel_size = 0.0012 * maxf(1.0, kamera.global_position.distance_to(_text.global_position) / 1.5)


func loesche() -> void:
	_phase = 0
	visible = false


func misst() -> bool:
	return _phase == 1


func druecke(punkt: Vector3, wer: Node3D = null) -> void:
	match _phase:
		0:
			_phase = 1
			_a = punkt
			quelle = wer
			visible = true
			_zeige(punkt)
		1:
			_phase = 2
			_zeige(punkt)
		2:
			_phase = 0
			visible = false


## Linie und Maß zum aktuellen Endpunkt nachführen.
func fuehre(punkt: Vector3) -> void:
	if _phase == 1:
		_zeige(punkt)


func _zeige(b: Vector3) -> void:
	var weg := b - _a
	var laenge := weg.length()
	_punkt_a.global_position = _a
	_punkt_b.global_position = b
	_linie.visible = laenge > 0.001
	if _linie.visible:
		var oben := Vector3.UP if absf(weg.normalized().y) < 0.999 else Vector3.RIGHT
		_linie.global_transform = Transform3D(
				Basis.looking_at(weg, oben).scaled_local(Vector3(1, 1, laenge)), _a + weg * 0.5)
	_text.global_position = _a + weg * 0.5 + Vector3.UP * 0.05
	_text.text = ("%.1f cm" % (laenge * 100.0)).replace(".", ",")
