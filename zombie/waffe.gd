## Die Pistole. Liegt auf dem Schreibtisch im Büro (Gruppe "greifbar": Hand hinhalten, Grip)
## und wird dann an die Hand gehängt. Ganz im Code gebaut, Lauf zeigt nach -Z.
extends Node3D

signal genommen(hand: Vector3)

const MAUS_LAYER: int = 16
const REICHWEITE := 0.3
const MUENDUNG := Vector3(0.0, 0.028, -0.13)

var liegt := true                ## auf dem Tisch und nehmbar
var modell := Node3D.new()       ## für den Rückstoß
var schild := Label3D.new()      ## Schuss und Leben, nur in der Hand

var _maus: Area3D
var _blitz: MeshInstance3D


func _ready() -> void:
	add_to_group("greifbar")
	add_child(modell)
	var metall := _material(Color(0.2, 0.21, 0.23))
	var dunkel := _material(Color(0.07, 0.07, 0.08))
	_quader(Vector3(0.028, 0.034, 0.19), Vector3(0, 0.028, -0.03), metall)        # Schlitten
	_quader(Vector3(0.024, 0.018, 0.14), Vector3(0, 0.004, -0.015), dunkel)       # Griffstück
	_quader(Vector3(0.03, 0.1, 0.045), Vector3(0, -0.045, 0.045), dunkel, 0.25)   # Griff
	_quader(Vector3(0.008, 0.008, 0.055), Vector3(0, -0.026, -0.012), dunkel)     # Abzugsbügel
	_quader(Vector3(0.008, 0.026, 0.008), Vector3(0, -0.016, -0.038), dunkel)
	_quader(Vector3(0.006, 0.02, 0.008), Vector3(0, -0.012, -0.005), metall, -0.3) # Abzug
	_quader(Vector3(0.006, 0.01, 0.008), Vector3(0, 0.05, -0.115), dunkel)        # Korn
	_quader(Vector3(0.018, 0.01, 0.008), Vector3(0, 0.05, 0.055), dunkel)         # Kimme

	var flamme := SphereMesh.new()
	flamme.radius = 0.03
	flamme.height = 0.06
	var gelb := _material(Color(1.0, 0.85, 0.4))
	flamme.material = gelb
	_blitz = MeshInstance3D.new()
	_blitz.mesh = flamme
	_blitz.position = MUENDUNG + Vector3(0, 0, -0.03)
	_blitz.scale = Vector3(1, 1, 2)
	_blitz.set_meta("leuchtet", true)
	_blitz.visible = false
	modell.add_child(_blitz)

	schild.position = Vector3(0, 0.085, 0.02)
	schild.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	schild.font_size = 40
	schild.outline_size = 12
	schild.pixel_size = 0.00045
	schild.visible = false
	add_child(schild)

	_maus = Area3D.new()
	_maus.collision_layer = MAUS_LAYER
	_maus.collision_mask = 0
	_maus.set_meta("maus", func(): _nimm(global_position))
	add_child(_maus)
	var form := CollisionShape3D.new()
	var kugel := SphereShape3D.new()
	kugel.radius = 0.12
	form.shape = kugel
	_maus.add_child(form)


func _material(farbe: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = farbe
	return material


func _quader(groesse: Vector3, ort: Vector3, material: Material, neigung := 0.0) -> void:
	var box := BoxMesh.new()
	box.size = groesse
	box.material = material
	var teil := MeshInstance3D.new()
	teil.mesh = box
	teil.position = ort
	teil.rotation.x = -neigung
	modell.add_child(teil)


## Schnittstelle der Gruppe "greifbar".
func greife(hand: Vector3) -> Dictionary:
	if not liegt or not is_visible_in_tree() or hand.distance_to(global_position) > REICHWEITE:
		return {}
	_nimm(hand)
	return {"waffe": true}


func ziehe(_griff: Dictionary, _hand: Vector3) -> void:
	pass


func _nimm(hand: Vector3) -> void:
	if liegt and is_visible_in_tree():
		genommen.emit.call_deferred(hand)


## In die Hand bzw. zurück auf den Tisch.
func halte(ja: bool) -> void:
	liegt = not ja
	schild.visible = ja
	_maus.collision_layer = 0 if ja else MAUS_LAYER


func feuer() -> void:
	_blitz.visible = true
	modell.rotation.x = 0.25
	modell.position.z = 0.02
	var tween := create_tween().set_parallel()
	tween.tween_property(modell, "rotation:x", 0.0, 0.18)
	tween.tween_property(modell, "position:z", 0.0, 0.18)
	get_tree().create_timer(0.06).timeout.connect(func(): _blitz.visible = false)
