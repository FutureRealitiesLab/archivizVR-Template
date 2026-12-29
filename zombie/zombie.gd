## Ein Zombie: Figur im Code gebaut (Ursprung zwischen den Füßen, Gesicht nach +Z), schlurft
## entlang eines Wegs aus Punkten.
extends Node3D

const KOPF_UNTEN := 1.38       ## ab dieser Höhe zählt ein Treffer als Kopftreffer
const GROESSE := 1.72
const HEMDEN := [Color(0.36, 0.28, 0.24), Color(0.2, 0.27, 0.38), Color(0.42, 0.4, 0.36), Color(0.33, 0.13, 0.11)]

static var _netze := {}        # einmal gebaut, von allen geteilt

var leben := 2
var tot := false
var weg := PackedVector3Array()
var tempo := 0.5
var angriff_in := 0.6          ## Sekunden bis zum nächsten Schlag, sobald er nah genug ist
var stoehnt_in := randf_range(0.3, 2.5)

var _teile := {}
var _phase := randf() * TAU
var _wanken := 0.0             ## nach einem Treffer


func _ready() -> void:
	var hemd := randi() % HEMDEN.size()
	var haut := Color(0.45, 0.55, 0.36)
	var hose := Color(0.14, 0.15, 0.18)
	_teile["rumpf"] = _teil("rumpf%d" % hemd, Vector3(0, 0.92, 0), [
		[Vector3(0.4, 0.55, 0.22), Vector3(0, 0.28, 0), HEMDEN[hemd]],
		[Vector3(0.34, 0.14, 0.2), Vector3(0, -0.02, 0), hose],
		[Vector3(0.1, 0.1, 0.1), Vector3(0, 0.59, 0.02), haut],
		[Vector3(0.23, 0.26, 0.23), Vector3(0.02, 0.74, 0.05), haut],
		[Vector3(0.24, 0.07, 0.24), Vector3(0.02, 0.88, 0.04), Color(0.12, 0.09, 0.07)],
		[Vector3(0.11, 0.035, 0.02), Vector3(0.02, 0.66, 0.17), Color(0.18, 0.03, 0.03)],
		[Vector3(0.12, 0.16, 0.012), Vector3(-0.09, 0.3, 0.111), Color(0.25, 0.02, 0.02)]])
	for s: float in [-1.0, 1.0]:
		_teile["arm%d" % int(s)] = _teil("arm%d" % hemd, Vector3(s * 0.26, 1.42, 0), [
			[Vector3(0.11, 0.3, 0.11), Vector3(0, -0.13, 0), HEMDEN[hemd]],
			[Vector3(0.085, 0.32, 0.085), Vector3(0, -0.42, 0), haut],
			[Vector3(0.09, 0.12, 0.05), Vector3(0, -0.63, 0), haut]])
		_teile["bein%d" % int(s)] = _teil("bein", Vector3(s * 0.11, 0.9, 0), [
			[Vector3(0.15, 0.82, 0.16), Vector3(0, -0.41, 0), hose],
			[Vector3(0.14, 0.09, 0.25), Vector3(0, -0.855, 0.04), Color(0.08, 0.06, 0.05)]])
	for s: float in [-1.0, 1.0]:    # fahle Augen, auch im Dunkeln zu sehen
		var auge := _teil("auge", Vector3(0.02 + s * 0.055, 0.77, 0.17), [
			[Vector3(0.035, 0.022, 0.01), Vector3.ZERO, Color(0.95, 0.9, 0.45)]], _teile["rumpf"])
		auge.set_meta("leuchtet", true)


func _teil(schluessel: String, ort: Vector3, quader: Array, eltern: Node3D = null) -> MeshInstance3D:
	if not _netze.has(schluessel):
		var netz := ArrayMesh.new()
		for q: Array in quader:
			var box := BoxMesh.new()
			box.size = q[0]
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.append_from(box, 0, Transform3D(Basis.IDENTITY, q[1]))
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = q[2]
			st.set_material(material)
			st.commit(netz)
		_netze[schluessel] = netz
	var teil := MeshInstance3D.new()
	teil.mesh = _netze[schluessel]
	teil.position = ort
	(eltern if eltern else self).add_child(teil)
	return teil


## Ein Schritt entlang des Wegs; stehen = nah genug zum Zuschlagen.
func gehe(delta: float, stehen: bool, blick_auf: Vector3) -> void:
	if tot:
		return
	_wanken = maxf(_wanken - delta, 0.0)
	var ziel := blick_auf
	if not stehen and _wanken <= 0.0:
		var rest := tempo * delta
		while rest > 0.0 and not weg.is_empty():
			var hin := weg[0] - global_position
			# nur waagrecht messen: die Höhe bestimmt der Boden (zombies.gd), sonst hängt er fest
			var d := Vector2(hin.x, hin.z).length()
			if d <= rest:
				global_position.x = weg[0].x
				global_position.z = weg[0].z
				weg.remove_at(0)
				rest -= d
			else:
				global_position += hin * (rest / d)
				rest = 0.0
		if not weg.is_empty():
			ziel = weg[0]
		_phase += delta * tempo * 6.5
	var zu := ziel - global_position
	if Vector2(zu.x, zu.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(zu.x, zu.z), minf(delta * 5.0, 1.0))

	var schritt := sin(_phase)
	_teile["bein-1"].rotation.x = schritt * 0.45
	_teile["bein1"].rotation.x = -schritt * 0.3      # ein Bein zieht er nach
	var heben := -1.35 if not stehen else -1.35 - 0.5 * maxf(sin(_phase * 3.0), 0.0)
	_teile["arm-1"].rotation.x = heben + schritt * 0.12
	_teile["arm1"].rotation.x = heben + 0.25 - schritt * 0.18
	var rumpf: Node3D = _teile["rumpf"]
	rumpf.rotation = Vector3(0.2 - _wanken * 1.2, 0, sin(_phase * 0.5) * 0.09)
	if stehen:
		_phase += delta * 2.0


## true = daran gestorben
func triff(schaden: int) -> bool:
	leben -= schaden
	_wanken = 0.45
	if leben > 0:
		return false
	tot = true
	var tween := create_tween()
	tween.tween_property(self, "rotation:x", -PI * 0.5, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_interval(1.2)
	tween.tween_property(self, "position:y", position.y - 0.45, 1.2)
	tween.tween_callback(queue_free)
	return true
