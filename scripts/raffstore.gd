## Fahrbare Raffstores.
##
## Liest die Maße aus raffstores.json (kommt aus dem Blender-Export) und erzeugt je Fenster
## die Lamellen, die Endschiene und innen einen Schalter. Kasten und Führungsschienen
## stecken im exportierten Modell (dort immer 0 % = offen).
##
## Bedienung: VR: mit dem rechten Controller auf den Schalter zielen, Trigger = fahren/stoppen,
## Grip = Lamellenneigung. Desktop: Blick auf den Schalter, linke / rechte Maustaste.
extends Node3D

const SCHALTER_LAYER: int = 8        # eigener Layer, damit Schalter nie das Gehen blockieren
const NEIGUNGEN: Array[float] = [30.0, 60.0, 0.0]

@export_file("*.json") var daten: String = "res://assets/Exportordner/raffstores.json"
## Nur diese Fenster (Namen aus der JSON). Leer = alle.
@export var nur: PackedStringArray = []
## Prozent pro Sekunde
@export var tempo: float = 20.0

var _stores: Array[Dictionary] = []
var _aim: XRController3D
var _strahl: MeshInstance3D
var _trigger_alt := false
var _grip_alt := false
var _zielpunkt: CanvasLayer
var _klick := 0                      # Mausklick, wird im Physik-Schritt ausgewertet
var _lamellen_material: ShaderMaterial


func _ready() -> void:
	_lamellen_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded;
uniform vec3 farbe : source_color = vec3(0.22, 0.24, 0.26);
uniform float breite = 0.08;
varying float v;
void vertex() { v = VERTEX.z / breite + 0.5; }
void fragment() { ALBEDO = farbe * mix(0.7, 1.35, v); }
"""
	_lamellen_material.shader = shader

	var json := load(daten) as JSON
	if json == null:
		push_warning("Raffstores: %s nicht gefunden." % daten)
		return
	for eintrag: Dictionary in json.data:
		if nur.is_empty() or nur.has(eintrag.name):
			_baue(eintrag)
	# Schalter erst setzen, wenn die Kollisionskörper im Physikraum sind
	await get_tree().physics_frame
	await get_tree().physics_frame
	for store in _stores:
		_setze_schalter(store)


func _baue(e: Dictionary) -> void:
	var wurzel := Node3D.new()
	wurzel.name = String(e.name).validate_node_name()
	add_child(wurzel)
	wurzel.position = Vector3(e.position[0], e.position[1], e.position[2])
	wurzel.rotation_degrees.y = e.yaw

	var pitch: float = e.slat_w * 0.9
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var lamelle := BoxMesh.new()
	lamelle.size = Vector3(e.width - 0.06, 0.0015, e.slat_w)
	lamelle.material = _lamellen_material
	mm.mesh = lamelle
	mm.instance_count = int((e.height - 0.04) / pitch) + 1
	var lamellen := MultiMeshInstance3D.new()
	lamellen.multimesh = mm
	wurzel.add_child(lamellen)

	var schiene := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(e.width - 0.06, 0.025, 0.04)
	box.material = _lamellen_material
	schiene.mesh = box
	wurzel.add_child(schiene)

	var store := {
		"e": e, "wurzel": wurzel, "mm": mm, "schiene": schiene,
		# Abstand der Lamellenebene von der Fensterebene (+Z = außen)
		"z": e.depth - e.slat_w * 0.5 - 0.041,
		"stand": 0.0, "ziel": 0.0, "faehrt": false, "neigung": 0,
		"winkel": float(e.slat_tilt),
	}
	_stores.append(store)
	_stelle(store)


## Lamellen und Endschiene auf den aktuellen Stand bringen.
func _stelle(s: Dictionary) -> void:
	var e: Dictionary = s.e
	var hoehe: float = e.height
	var pitch: float = e.slat_w * 0.9
	var start := hoehe + 0.03                       # bei 0 % ganz im Kasten
	var ende: float = start - (start - 0.04) * s.stand / 100.0
	var mm: MultiMesh = s.mm
	var anzahl := clampi(int((hoehe - ende) / pitch), 0, mm.instance_count)
	var basis := Basis(Vector3.RIGHT, deg_to_rad(s.winkel))
	for k in anzahl:
		mm.set_instance_transform(k, Transform3D(basis,
				Vector3(e.width * 0.5, hoehe - pitch * (k + 0.5), s.z)))
	mm.visible_instance_count = anzahl
	s.schiene.position = Vector3(e.width * 0.5, ende - 0.0125, s.z)


## Schalter innen neben das Fenster an die Wand setzen.
func _setze_schalter(s: Dictionary) -> void:
	var e: Dictionary = s.e
	var wurzel: Node3D = s.wurzel
	var raum := get_world_3d().direct_space_state
	var lokal := Vector3.INF
	# Erst rechts, dann links vom Fenster nach der Innenwand suchen (-Z = innen)
	for x: float in [e.width + 0.15, -0.15]:
		var von := wurzel.to_global(Vector3(x, 1.2, -1.2))
		var nach := wurzel.to_global(Vector3(x, 1.2, 0.3))
		var treffer := raum.intersect_ray(PhysicsRayQueryParameters3D.create(von, nach, 1))
		if treffer:
			lokal = wurzel.to_local(treffer.position) + Vector3(0, 0, -0.012)
			break
	if lokal == Vector3.INF:
		lokal = Vector3(e.width + 0.15, 1.2, -0.3)
	# Höhe über dem Fußboden, nicht über der Fensterunterkante
	var oben := wurzel.to_global(Vector3(lokal.x, 1.5, lokal.z - 0.3))
	var boden := raum.intersect_ray(PhysicsRayQueryParameters3D.create(oben, oben + Vector3.DOWN * 4.0, 1))
	if boden:
		lokal.y = wurzel.to_local(boden.position).y + 1.15

	var schalter := Area3D.new()
	schalter.collision_layer = SCHALTER_LAYER
	schalter.collision_mask = 0
	schalter.set_meta("store", s)
	wurzel.add_child(schalter)
	schalter.position = lokal

	var form := CollisionShape3D.new()
	var quader := BoxShape3D.new()
	quader.size = Vector3(0.14, 0.18, 0.04)
	form.shape = quader
	schalter.add_child(form)

	_platte(schalter, Vector3(0.09, 0.13, 0.012), Vector3.ZERO, Color(0.95, 0.95, 0.93))
	_platte(schalter, Vector3(0.06, 0.045, 0.006), Vector3(0, 0.028, -0.009), Color(0.95, 0.55, 0.1))
	_platte(schalter, Vector3(0.06, 0.045, 0.006), Vector3(0, -0.028, -0.009), Color(0.95, 0.55, 0.1))


func _platte(eltern: Node3D, groesse: Vector3, pos: Vector3, farbe: Color) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = groesse
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = farbe
	box.material = mat
	m.mesh = box
	m.position = pos
	eltern.add_child(m)


func _process(delta: float) -> void:
	for s in _stores:
		if not s.faehrt:
			continue
		s.stand = move_toward(s.stand, s.ziel, tempo * delta)
		s.faehrt = not is_equal_approx(s.stand, s.ziel)
		_stelle(s)


# ---------------------------------------------------------------------------
# Bedienung
# ---------------------------------------------------------------------------

## Fahren, beim zweiten Druck stoppen, beim nächsten zurück.
func schalte(s: Dictionary) -> void:
	if s.faehrt:
		s.faehrt = false
		return
	# Richtung wechselt bei jedem Start; an den Endlagen immer zur anderen Seite
	var runter: bool = s.ziel < 50.0
	if s.stand <= 0.0:
		runter = true
	elif s.stand >= 100.0:
		runter = false
	s.ziel = 100.0 if runter else 0.0
	s.faehrt = true


func neige(s: Dictionary) -> void:
	s.neigung = (s.neigung + 1) % NEIGUNGEN.size()
	s.winkel = NEIGUNGEN[s.neigung]
	_stelle(s)


## Trifft ein Strahl einen Schalter? Wände dazwischen verdecken ihn.
func _ziel_unter(von: Vector3, richtung: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(von, von + richtung * 5.0, SCHALTER_LAYER | 1)
	q.collide_with_areas = true
	var treffer := get_world_3d().direct_space_state.intersect_ray(q)
	if treffer and treffer.collider is Area3D and treffer.collider.has_meta("store"):
		return treffer
	return {}


func _physics_process(_delta: float) -> void:
	if not XRManager.is_vr_active():
		_desktop_klick()
		return
	if not is_instance_valid(_aim):
		_erzeuge_zielstrahl()
		return
	var von := _aim.global_position
	var treffer := _ziel_unter(von, -_aim.global_basis.z)
	_strahl.visible = not treffer.is_empty()
	if _strahl.visible:
		var laenge := von.distance_to(treffer.position)
		_strahl.scale.z = laenge
		_strahl.position = Vector3(0, 0, -laenge * 0.5)
	var trigger := _aim.is_button_pressed("trigger_click")
	var grip := _aim.is_button_pressed("grip_click")
	if treffer:
		if trigger and not _trigger_alt:
			schalte(treffer.collider.get_meta("store"))
		if grip and not _grip_alt:
			neige(treffer.collider.get_meta("store"))
	_trigger_alt = trigger
	_grip_alt = grip


## Zweiter Knoten für die rechte Hand mit "aim"-Pose (zeigt nach vorn, anders als "grip").
func _erzeuge_zielstrahl() -> void:
	var kamera := XRManager.get_camera()
	if kamera == null:
		return
	_aim = XRController3D.new()
	_aim.tracker = &"right_hand"
	_aim.pose = &"aim"
	kamera.get_parent().add_child(_aim)
	_strahl = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.003, 0.003, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.55, 0.1)
	box.material = mat
	_strahl.mesh = box
	_strahl.visible = false
	_aim.add_child(_strahl)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_klick = event.button_index


func _desktop_klick() -> void:
	if _zielpunkt == null:
		_zielpunkt = CanvasLayer.new()
		var punkt := ColorRect.new()
		punkt.color = Color(1, 1, 1, 0.8)
		punkt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_zielpunkt.add_child(punkt)
		punkt.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		punkt.offset_left = -2
		punkt.offset_top = -2
		punkt.offset_right = 2
		punkt.offset_bottom = 2
		add_child(_zielpunkt)
	var taste := _klick
	_klick = 0
	if taste != MOUSE_BUTTON_LEFT and taste != MOUSE_BUTTON_RIGHT:
		return
	var kamera := get_viewport().get_camera_3d()
	if kamera == null:
		return
	var treffer := _ziel_unter(kamera.global_position, -kamera.global_basis.z)
	if treffer.is_empty():
		return
	if taste == MOUSE_BUTTON_LEFT:
		schalte(treffer.collider.get_meta("store"))
	else:
		neige(treffer.collider.get_meta("store"))


func _exit_tree() -> void:
	if is_instance_valid(_aim):
		_aim.queue_free()
