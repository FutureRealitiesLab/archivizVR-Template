## Eine Schachtel Munition: schwebt auf Hüfthöhe und dreht sich. Ursprung am Boden.
extends Node3D

const HOEHE := 0.95
const SCHUSS := 3

var _schachtel := Node3D.new()


func _ready() -> void:
	_schachtel.position.y = HOEHE
	add_child(_schachtel)
	_quader(Vector3(0.09, 0.055, 0.055), Vector3.ZERO, Color(0.25, 0.3, 0.12))
	_quader(Vector3(0.094, 0.02, 0.059), Vector3.ZERO, Color(0.95, 0.75, 0.2))
	for i in SCHUSS:
		_quader(Vector3(0.014, 0.035, 0.014), Vector3((i - 1) * 0.024, 0.045, 0), Color(0.95, 0.75, 0.2))


func _quader(groesse: Vector3, ort: Vector3, farbe: Color) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = farbe
	var box := BoxMesh.new()
	box.size = groesse
	box.material = material
	var teil := MeshInstance3D.new()
	teil.mesh = box
	teil.position = ort
	teil.set_meta("leuchtet", true)
	_schachtel.add_child(teil)


func _process(delta: float) -> void:
	_schachtel.rotate_y(delta * 1.6)


func mitte() -> Vector3:
	return _schachtel.global_position
