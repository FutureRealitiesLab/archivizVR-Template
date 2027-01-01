## Laufrichtung im einfachen Modus: runder Bogen von der Controllerspitze zum Boden.
## Die Richtung folgt dem Controller, die Neigung bestimmt Weite und damit Tempo: waagrecht
## MAX_WEITE, je weiter nach unten desto kürzer, ab NEIGUNG_NULL steht man.
## Wird von xr_locomotion.gd erzeugt; gezeigt am Controller, dessen Trigger zuletzt gedrückt wurde.
extends MeshInstance3D

const MAX_WEITE := 1.5      ## m waagrecht von der Spitze bis zum Aufsetzpunkt; zugleich m/s
const NEIGUNG_NULL := -75.0 ## Grad; steiler nach unten gezielt = stehen bleiben
const DICKE := 0.003        ## Radius am Controller (m)
const RING := 0.04          ## Radius der Marke am Boden (m)
const TEILE := 24
const FARBE := Color(0.95, 0.55, 0.1)

## Waagrechte Laufrichtung, zuletzt aus der Controllerhaltung bestimmt
var richtung := Vector3.FORWARD
## Waagrechte Weite bis zum Aufsetzpunkt (m), zugleich das Gehtempo in m/s
var weite := 0.0
## Bodenhöhe unter dem Aufsetzpunkt, von xr_locomotion.gd im Physikschritt gesetzt
var boden_y := 0.0
## Je Hand: zeigt sie auf einen Schalter, gibt es für sie keinen Bogen
var am_schalter: Array[bool] = [false, false]

var _hand: XRController3D                  # führende Hand, Pose "aim"
var _haende: Array[XRController3D] = []    # links, rechts
var _netz := ImmediateMesh.new()


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = FARBE
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = mat
	mesh = _netz
	top_level = true                       # Punkte in Weltkoordinaten
	global_transform = Transform3D.IDENTITY
	for tracker: StringName in [&"left_hand", &"right_hand"]:
		var aim := XRController3D.new()
		aim.tracker = tracker
		aim.pose = &"aim"
		get_parent().add_child.call_deferred(aim)
		_haende.append(aim)
	_hand = _haende[1]


## 0 = links, 1 = rechts
func waehle(hand: int) -> void:
	_hand = _haende[hand]
	_bestimme_richtung()


func spitze() -> Vector3:
	return _hand.global_position


## Aufsetzpunkt am Boden
func ziel() -> Vector3:
	var p := spitze() + richtung * weite
	p.y = boden_y
	return p


func _bestimme_richtung() -> void:
	if not _hand.is_inside_tree() or not _hand.get_is_active():
		return
	var vorn := -_hand.global_basis.z
	var oben := _hand.global_basis.y
	var neigung := rad_to_deg(asin(clampf(vorn.y, -1.0, 1.0)))
	weite = MAX_WEITE * clampf(1.0 - neigung / NEIGUNG_NULL, 0.0, 1.0)
	# steil nach unten oder oben gehalten zeigt die Oberseite nach vorn
	var v := Vector3(vorn.x, 0.0, vorn.z) - Vector3(oben.x, 0.0, oben.z) * vorn.y
	if v.length() > 0.05:
		richtung = v.normalized()


func _process(_delta: float) -> void:
	if not _hand.is_inside_tree() or not _hand.get_is_active():
		_hand = _haende[0] if _hand == _haende[1] else _haende[1]
	visible = XRManager.einfach and _hand.is_inside_tree() and _hand.get_is_active() \
			and not am_schalter[_haende.find(_hand)]
	if not visible:
		return
	_bestimme_richtung()
	_zeichne()


## Bezierbogen: erst waagrecht nach vorn, dann rund nach unten.
func _zeichne() -> void:
	var a := spitze()
	var b := ziel()
	var k := Vector3(b.x, a.y, b.z)
	var quer := richtung.cross(Vector3.UP)
	_netz.clear_surfaces()
	_netz.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var vorher: Array[Vector3] = []
	for i in TEILE + 1:
		var t := float(i) / TEILE
		var p := a.lerp(k, t).lerp(k.lerp(b, t), t)
		var tangente := (k - a).lerp(b - k, t).normalized()
		var seite := tangente.cross(quer).normalized()
		var r := DICKE * (1.0 + t)          # nach unten etwas dicker, sonst verschwindet er
		var ecken: Array[Vector3] = [p + quer * r, p + seite * r, p - quer * r, p - seite * r]
		if not vorher.is_empty():
			for j in 4:
				_viereck(vorher[j], vorher[(j + 1) % 4], ecken[(j + 1) % 4], ecken[j])
		vorher = ecken
	for i in TEILE:
		var w0 := TAU * i / TEILE
		var w1 := TAU * (i + 1) / TEILE
		var v0 := Vector3(cos(w0), 0.0, sin(w0))
		var v1 := Vector3(cos(w1), 0.0, sin(w1))
		var hoch := Vector3.UP * 0.01
		_viereck(b + v0 * RING * 0.7 + hoch, b + v0 * RING + hoch, b + v1 * RING + hoch, b + v1 * RING * 0.7 + hoch)
	_netz.surface_end()


func _viereck(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		_netz.surface_add_vertex(p)
