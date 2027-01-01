## Fahrbare Raffstores.
##
## Liest die Maße aus raffstores.json (kommt aus dem Blender-Export) und erzeugt je Fenster
## die Lamellen, die Endschiene und innen einen Schalter. Kasten und Führungsschienen
## stecken im exportierten Modell (dort immer 0 % = offen).
##
## Bedienung: VR: mit einem der beiden Controller auf den Schalter zielen, Trigger = fahren/stoppen,
## Grip = Lamellenneigung. Im einfachen Modus (Trigger = gehen) übernimmt der Controller die
## Schalterfunktion, sobald er auf einen nahen Schalter zeigt; so lange geht man mit ihm nicht.
## Wer schon mit gedrücktem Trigger geht, läuft beim Überstreichen eines Schalters weiter. Desktop: Blick auf den Schalter, linke / rechte Maustaste.
## Trigger bzw. Linksklick ohne Schalter im Ziel: Maßband (massband.gd).
## VR: Das Maßband misst an der roten Kugel an der Controllerspitze. Grip (ohne etwas zu fassen)
## plus Thumbstick vor/zurück verschiebt sie; solange ist die Fortbewegung gesperrt.
##
## Die Bedienung gilt für jede Area3D auf SCHALTER_LAYER mit meta "trigger" (und optional "grip").
## Die Drehflügel aus drehfenster.gd liegen auf MAUS_LAYER (meta "maus"): nur rechte Maustaste.
## Knoten der Gruppe "greifbar" (greife/ziehe) haben beim Grip Vorrang vor dem Zielstrahl.
extends Node3D

const SCHALTER_LAYER: int = 8        # eigener Layer, damit Schalter nie das Gehen blockieren
const MAUS_LAYER: int = 16           # Drehflügel, nur am Desktop anklickbar
const NEIGUNGEN: Array[float] = [30.0, 60.0, 0.0]
const Massband := preload("res://scripts/massband.gd")
const KUGEL_MAX := 5.0               # größter Abstand der Messkugel (m)
const NAH := 2.5                     # einfacher Modus: Schalter nur aus der Nähe, sonst stört er beim Gehen

@export_file("*.json") var daten: String = "res://assets/Exportfoto/raffstores.json"
## Nur diese Fenster (Namen aus der JSON). Leer = alle.
@export var nur: PackedStringArray = []
## Prozent pro Sekunde
@export var tempo: float = 20.0

var _stores: Array[Dictionary] = []
var _haende: Array[Dictionary] = []   # je Controller: aim, strahl, kugel, abstand, stellt, trigger, grip, gefasst
var _zielpunkt: CanvasLayer
var _klick := 0                      # Mausklick, wird im Physik-Schritt ausgewertet
var _lamellen_material: ShaderMaterial
var _massband: Node3D


func _ready() -> void:
	add_to_group("viewer_raffstore")
	_massband = Massband.new()
	add_child(_massband)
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
	schalter.set_meta("trigger", schalte.bind(s))
	schalter.set_meta("grip", neige.bind(s))
	wurzel.add_child(schalter)
	schalter.position = lokal

	var form := CollisionShape3D.new()
	var quader := BoxShape3D.new()
	quader.size = Vector3(0.28, 0.36, 0.08)      # doppelt so groß wie die Platte braucht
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
func _ziel_unter(von: Vector3, richtung: Vector3, layer: int = SCHALTER_LAYER, weite: float = 5.0) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(von, von + richtung * weite, layer | 1)
	q.collide_with_areas = true
	var treffer := get_world_3d().direct_space_state.intersect_ray(q)
	if treffer and treffer.collider is Area3D:
		return treffer
	return {}


func _physics_process(delta: float) -> void:
	if not XRManager.is_vr_active():
		_desktop_klick()
		return
	if _haende.is_empty():
		_erzeuge_zielstrahlen()
		return
	if XRManager.einfach:
		_ruhe()
		return
	var sperre := false
	for hand in _haende:
		_bediene(hand)
		sperre = _stelle_kugel(hand, delta) or sperre
	var origin: Node = _haende[0].aim.get_parent()
	origin.set("gesperrt", sperre)


## Einfacher Modus: mit Grip fassen und ziehen, Schalter nur, wenn man darauf zeigt.
## Kein Maßband, keine Messkugel.
func _ruhe() -> void:
	var origin: Node = _haende[0].aim.get_parent()
	var belegt: Array[bool] = [false, false]
	for i in _haende.size():
		var hand := _haende[i]
		var aim: XRController3D = hand.aim
		hand.kugel.visible = false
		hand.stellt = false
		var trigger: bool = aim.is_button_pressed("trigger_click")
		var grip: bool = aim.is_button_pressed("grip_click")
		var fasst := _halte(hand, grip)
		if not fasst and grip and not hand.grip:
			fasst = _fasse(hand)

		# Hand mit Waffe (Zombie-Modus) schaltet nicht
		var geht := origin.get_node_or_null("LeftController" if i == 0 else "RightController")
		var treffer := {}
		if not fasst and not (geht and geht.has_meta("waffe")):
			treffer = _ziel_unter(aim.global_position, -aim.global_basis.z, SCHALTER_LAYER, NAH)
		# gleiche Schwelle wie beim Gehen (xr_locomotion.gd)
		var gedrueckt: bool = aim.get_float("trigger") > 0.3
		hand.am_schalter = (not treffer.is_empty() and (hand.am_schalter or not hand.gedrueckt)) \
				or (hand.am_schalter and gedrueckt)
		hand.gedrueckt = gedrueckt
		belegt[i] = hand.am_schalter

		_zeige_strahl(hand, treffer if hand.am_schalter else {})
		if hand.am_schalter and treffer:
			if trigger and not hand.trigger and treffer.collider.has_meta("trigger"):
				treffer.collider.get_meta("trigger").call()
				aim.trigger_haptic_pulse("haptic", 0.0, 0.4, 0.03, 0.0)
			if grip and not hand.grip and treffer.collider.has_meta("grip"):
				treffer.collider.get_meta("grip").call()
		# gedrückte Tasten merken, damit beim Umschalten nichts ausgelöst wird
		hand.trigger = trigger
		hand.grip = grip
	_massband.loesche()
	origin.set("gesperrt", false)
	origin.set("am_schalter", belegt)


## Strahl bis zum Treffer, ohne Treffer aus.
func _zeige_strahl(hand: Dictionary, treffer: Dictionary) -> void:
	var strahl: MeshInstance3D = hand.strahl
	strahl.visible = not treffer.is_empty()
	if strahl.visible:
		var laenge: float = (hand.aim as Node3D).global_position.distance_to(treffer.position)
		strahl.scale.z = laenge
		strahl.position = Vector3(0, 0, -laenge * 0.5)


## Grip ins Leere plus Thumbstick verschiebt die Messkugel. true = Fortbewegung sperren.
func _stelle_kugel(hand: Dictionary, delta: float) -> bool:
	var aim: XRController3D = hand.aim
	var stick: float = aim.get_vector2("primary").y
	var frei: bool = aim.is_button_pressed("grip_click") and hand.gefasst.is_empty()
	if frei:
		hand.stellt = true
		if absf(stick) > 0.15:
			# nah am Controller fein, weiter weg schneller
			hand.abstand = clampf(hand.abstand + stick * delta * (0.05 + hand.abstand * 0.8), 0.0, KUGEL_MAX)
	elif absf(stick) <= 0.15:
		hand.stellt = false   # erst nach dem Loslassen des Sticks, sonst läuft man sofort los
	var kugel: Node3D = hand.kugel
	kugel.visible = true
	kugel.position = Vector3(0, 0, -hand.abstand)
	if _massband.quelle == kugel:
		_massband.fuehre(kugel.global_position)
	return hand.stellt


func _bediene(hand: Dictionary) -> void:
	var aim: XRController3D = hand.aim
	var strahl: MeshInstance3D = hand.strahl
	var von := aim.global_position
	var trigger := aim.is_button_pressed("trigger_click")
	var grip := aim.is_button_pressed("grip_click")

	if _halte(hand, grip):
		strahl.visible = false
		hand.trigger = trigger
		return
	if grip and not hand.grip and _fasse(hand):
		return

	var treffer := _ziel_unter(von, -aim.global_basis.z)
	_zeige_strahl(hand, treffer)
	if trigger and not hand.trigger:
		if treffer and treffer.collider.has_meta("trigger"):
			treffer.collider.get_meta("trigger").call()
		else:
			_massband.druecke(hand.kugel.global_position, hand.kugel)
	if grip and not hand.grip and treffer and treffer.collider.has_meta("grip"):
		treffer.collider.get_meta("grip").call()
	hand.trigger = trigger
	hand.grip = grip


## Ein gefasster Griff folgt der Hand, bis Grip losgelassen wird. true = hält noch.
func _halte(hand: Dictionary, grip: bool) -> bool:
	if hand.gefasst.is_empty() or not grip:
		hand.gefasst = {}
		return false
	hand.gefasst.knoten.ziehe(hand.gefasst, hand.aim.global_position)
	return true


## Fenster, Tür oder Schiebetür in Reichweite der Hand fassen.
func _fasse(hand: Dictionary) -> bool:
	for knoten in get_tree().get_nodes_in_group("greifbar"):
		var gefasst: Dictionary = knoten.greife(hand.aim.global_position)
		if not gefasst.is_empty():
			gefasst.knoten = knoten
			hand.gefasst = gefasst
			hand.grip = true
			hand.aim.trigger_haptic_pulse("haptic", 0.0, 0.6, 0.05, 0.0)
			return true
	return false


## Je Hand ein zweiter Knoten mit "aim"-Pose (zeigt nach vorn, anders als "grip").
func _erzeuge_zielstrahlen() -> void:
	var kamera := XRManager.get_camera()
	if kamera == null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.55, 0.1)
	var box := BoxMesh.new()
	box.size = Vector3(0.003, 0.003, 1.0)
	box.material = mat
	var rot := StandardMaterial3D.new()
	rot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rot.albedo_color = Color(1, 0, 0)
	var punkt := SphereMesh.new()      # 2 cm
	punkt.radius = 0.01
	punkt.height = 0.02
	punkt.radial_segments = 16
	punkt.rings = 8
	punkt.material = rot
	for tracker: StringName in [&"left_hand", &"right_hand"]:
		var aim := XRController3D.new()
		aim.tracker = tracker
		aim.pose = &"aim"
		kamera.get_parent().add_child(aim)
		var strahl := MeshInstance3D.new()
		strahl.mesh = box
		strahl.visible = false
		aim.add_child(strahl)
		var kugel := MeshInstance3D.new()
		kugel.mesh = punkt
		aim.add_child(kugel)
		_haende.append({"aim": aim, "strahl": strahl, "kugel": kugel, "abstand": 0.0, "stellt": false,
				"trigger": false, "grip": false, "gefasst": {},
				"am_schalter": false, "gedrueckt": false})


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
	var kamera := get_viewport().get_camera_3d()
	if kamera == null:
		return
	# Maßband am Desktop: der anvisierte Punkt auf Wand oder Boden
	var messpunkt := Vector3.INF
	if _massband.misst() or taste == MOUSE_BUTTON_LEFT:
		var strahl := PhysicsRayQueryParameters3D.create(kamera.global_position,
				kamera.global_position - kamera.global_basis.z * 20.0, 1)
		messpunkt = get_world_3d().direct_space_state.intersect_ray(strahl).get("position", Vector3.INF)
		if messpunkt.is_finite():
			_massband.fuehre(messpunkt)
	if taste != MOUSE_BUTTON_LEFT and taste != MOUSE_BUTTON_RIGHT:
		return
	var treffer := _ziel_unter(kamera.global_position, -kamera.global_basis.z, SCHALTER_LAYER | MAUS_LAYER)
	if taste == MOUSE_BUTTON_LEFT and not (treffer and treffer.collider.has_meta("trigger")):
		if messpunkt.is_finite():
			_massband.druecke(messpunkt)
		return
	if treffer.is_empty():
		return
	var aktionen := ["trigger"] if taste == MOUSE_BUTTON_LEFT else ["grip", "maus"]
	for aktion in aktionen:
		if treffer.collider.has_meta(aktion):
			treffer.collider.get_meta(aktion).call()


func _exit_tree() -> void:
	for hand in _haende:
		if is_instance_valid(hand.aim):
			hand.aim.queue_free()


# ---------------------------------------------------------------------------
# Fernbedienung (grusel/grusel.gd)
# ---------------------------------------------------------------------------

## Alle Raffstores auf diesen Stand fahren (100 = zu).
func fahre_alle(prozent: float) -> void:
	for s in _stores:
		s.ziel = prozent
		s.faehrt = not is_equal_approx(s.stand, prozent)


## Mitte der Fenster in Weltkoordinaten (für Geräusche).
func orte() -> Array:
	return _stores.map(func(s): return (s.wurzel as Node3D).to_global(
			Vector3(s.e.width * 0.5, s.e.height * 0.5, 0.0)))


## Für den Handy-Viewer: je Raffstore Stand (%) und Lamellenwinkel.
func viewer_stand() -> Array:
	return _stores.map(func(s): return [snappedf(s.stand, 0.1), s.winkel])


func zustand() -> Array:
	return _stores.map(func(s): return [s.stand, s.ziel, s.faehrt])


func stelle_zurueck(staende: Array) -> void:
	for i in mini(staende.size(), _stores.size()):
		var s := _stores[i]
		s.stand = staende[i][0]
		s.ziel = staende[i][1]
		s.faehrt = staende[i][2]
		_stelle(s)
