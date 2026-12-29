## Zombie-Modus. Autoload "Zombies", Regeln und Bedienung: zombie/README.md
##
## Start: nur im einfachen Modus die Pistole im Büro nehmen (Hand hin, Grip). Die Waffenhand
## schießt mit Trigger, mit dem Trigger der anderen Hand geht man.
## Ende: A eine Sekunde halten (Moduswechsel), von den Zombies erwischt werden oder am Desktop
## die Rücktaste. Danach ist alles wie vorher und die Pistole liegt wieder da.
##
## Die Zombies laufen auf einem Navigationsnetz, das beim Start aus den Kollisionskörpern
## berechnet wird. Keine Szenendatei wird geändert.
extends Node

const Nacht := preload("res://grusel/nacht.gd")
const Waffe := preload("res://zombie/waffe.gd")
const Zombie := preload("res://zombie/zombie.gd")
const Munition := preload("res://zombie/munition.gd")
const Anzeige := preload("res://zombie/anzeige.gd")
const TOENE := "res://zombie/sounds/%s.wav"
const KNARREN := "res://grusel/sounds/knarren.wav"
const HAENDE := ["LeftController", "RightController"]
const KUERZEL := "zo"             ## Schalter im Handy-Viewer

const SCHUSS_START := 6
const SCHUSS_MAX := 12
const PACKUNGEN := 4             ## so viele liegen gleichzeitig im Haus
const NACHSCHUB := 25.0          ## Sekunden, bis eine genommene anderswo ersetzt wird
const LEBEN := 3
const ERHOLUNG := 20.0           ## Sekunden ohne Schlag für ein Leben zurück
const HELL := 0.28               ## Restlicht
const NETZ_HOEHE := 0.08         ## so weit liegt das Navigationsnetz über dem Boden

enum Stand { AUS, SPIEL, ERWISCHT }

var stand := Stand.AUS

var _welt: Node
var _waffe: Node3D
var _tisch := Transform3D()
var _nacht := Nacht.new()
var _anzeige: Node3D
var _aim: Array[XRController3D] = []   # links, rechts, Pose "aim"
var _hand := -1                        # Waffenhand, -1 = Desktop

var _zombies: Array[Node3D] = []
var _packungen: Array[Node3D] = []
var _punkte := PackedVector3Array()    # mögliche Orte im Haus
var _karte := RID()
var _region := RID()
var _laser: MeshInstance3D

var _uhr := 0.0
var _aufbau := 0                       # 1 Netz bauen, 2 Haus bevölkern, 0 fertig
var _schuss := 0
var _leben := LEBEN
var _welle := 0
var _offen := 0                        # Zombies dieser Welle, die noch kommen
var _erledigt := 0
var _pause := 0.0
var _naechster := 0.0
var _erholung := 0.0
var _nachschub: Array[float] = []
var _abgedrueckt := true
var _klick := false
var _wieder_ab := 0.0
var _muendungsfeuer := 0.0
var _takt := 0.0
var _ende_in := 0.0
var _tueren_vorher: Array = []


func _ready() -> void:
	add_to_group("spielmodus")
	SceneManager.scene_loaded.connect(_neue_welt)


func laeuft() -> bool:
	return stand != Stand.AUS


func _anderer_laeuft() -> bool:
	return get_tree().get_nodes_in_group("spielmodus").any(func(m): return m != self and m.laeuft())


## Für den Handy-Viewer: 0 aus, 2 läuft.
func fern_stand() -> int:
	return 2 if laeuft() else 0


## Schalter im Handy-Viewer: Die Pistole landet direkt in der (rechten) Hand.
func fern(an: bool) -> void:
	if not an:
		if laeuft():
			beende()
		return
	if not is_instance_valid(_waffe) or _kamera() == null:
		return
	var rechts := XRManager.get_player().get_node_or_null(HAENDE[1]) as Node3D
	_starte(rechts.global_position if rechts else _kamera().global_position)


func _neue_welt(_pfad: String) -> void:
	if laeuft():
		beende()
	if is_instance_valid(_waffe):
		_waffe.queue_free()
	_waffe = null
	_welt = get_tree().current_scene.get_node_or_null("World")
	if _welt == null or _welt.get_node_or_null("Modell") == null or _welt.get_node_or_null("Kollision") == null:
		return
	_tisch = _finde_tisch()
	_waffe = Waffe.new()
	_welt.add_child(_waffe)
	_waffe.global_transform = _tisch
	_waffe.genommen.connect(_starte)


## Auf dem Schreibtisch neben dem Bildschirm; der liegt im Modell unter seinem Namen.
func _finde_tisch() -> Transform3D:
	var sonde := _welt.get_node_or_null("Reflexionen/OG_Arbeiten") as Node3D
	var bildschirme := _welt.get_node("Modell").find_children("*Screen*", "MeshInstance3D", true, false)
	var lage := Basis(Vector3.UP, 0.5) * Basis(Vector3.BACK, PI * 0.5)    # liegt auf der Seite
	if not bildschirme.is_empty() and sonde:
		var mesh: MeshInstance3D = bildschirme[0]
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		var c := box.get_center()
		var zur_mitte := sonde.global_position - c
		return Transform3D(lage, Vector3(c.x + signf(zur_mitte.x) * 0.55,
				box.position.y + 0.018, c.z + signf(zur_mitte.z) * 0.3))
	push_warning("Zombies: Schreibtisch nicht gefunden, Pistole schwebt im Büro.")
	return Transform3D(lage, sonde.global_position + Vector3.DOWN * 0.4 if sonde else Vector3(23.0, 4.0, -6.0))


# ---------------------------------------------------------------------------
# Start und Ende
# ---------------------------------------------------------------------------

func _starte(hand_ort: Vector3) -> void:
	if laeuft() or not XRManager.einfach or _anderer_laeuft() or not _waffe.liegt:
		return
	stand = Stand.SPIEL
	_nimm_in_die_hand(hand_ort)
	_schuss = SCHUSS_START
	_leben = LEBEN
	_welle = 0
	_offen = 0
	_erledigt = 0
	_pause = 6.0
	_nachschub.clear()
	_abgedrueckt = true
	_klick = false
	_takt = 0.0
	var tueren := _welt.get_node_or_null("Drehfenster")
	_tueren_vorher = tueren.zustand() if tueren else []
	_ton("laden")
	_zeige().blende(Color(0, 0, 0, 1), 5.0)    # die Vorbereitung ruckelt, also im Dunkeln
	_aufbau = 1
	_naechster = _uhr + 0.4


func _nimm_in_die_hand(hand_ort: Vector3) -> void:
	_waffe.halte(true)
	_hand = -1
	if XRManager.is_vr_active() and not _aim.is_empty():
		_hand = 0 if _aim[0].get_is_active() and (not _aim[1].get_is_active()
				or _aim[0].global_position.distance_to(hand_ort) < _aim[1].global_position.distance_to(hand_ort)) else 1
		_waffe.reparent(_aim[_hand], false)
		_waffe.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.02))
		var controller := XRManager.get_player().get_node_or_null(HAENDE[_hand]) as Node3D
		if controller:
			controller.visible = false
			controller.set_meta("waffe", true)    # xr_locomotion.gd: dieser Trigger geht nicht
	else:
		_waffe.reparent(_kamera(), false)
		_waffe.transform = Transform3D(Basis.IDENTITY, Vector3(0.16, -0.13, -0.36))


## Sofort beenden und alles zurücksetzen.
func beende() -> void:
	stand = Stand.AUS
	_aufbau = 0
	for knoten in get_children():
		knoten.queue_free()
	_zombies.clear()
	_packungen.clear()
	_laser = null
	_nacht.aus()
	if _region.is_valid():
		NavigationServer3D.free_rid(_region)
		NavigationServer3D.free_rid(_karte)
	_region = RID()
	_karte = RID()
	if is_instance_valid(_anzeige):
		_anzeige.queue_free()
	_anzeige = null
	var spieler := XRManager.get_player()
	for name_hand: String in HAENDE:
		var controller := spieler.get_node_or_null(name_hand) as Node3D if spieler else null
		if controller and controller.has_meta("waffe"):
			controller.remove_meta("waffe")
			controller.visible = true
	if not is_instance_valid(_welt) or _welt.is_queued_for_deletion():
		return
	if is_instance_valid(_waffe):
		_waffe.halte(false)
		_waffe.reparent(_welt, false)
		_waffe.global_transform = _tisch
	var tueren := _welt.get_node_or_null("Drehfenster")
	if tueren:
		tueren.stelle_zurueck(_tueren_vorher)


func _erwischt() -> void:
	stand = Stand.ERWISCHT
	_ende_in = 6.0
	_zeige().blende(Color(0, 0, 0, 1), 1.5)
	_zeige().schreibe("Erwischt.\nWelle %d  ·  %d Zombies erledigt" % [_welle, _erledigt], 6.0)
	_ton("welle", null, -6.0)


# ---------------------------------------------------------------------------
# Jeder Physikschritt
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Desktop: linke Maustaste schießt und setzt dabei keinen Maßband-Punkt
	if stand == Stand.SPIEL and not XRManager.is_vr_active() and event is InputEventMouseButton \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_klick = true
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if laeuft() and event.pressed and (event as InputEventKey).keycode == KEY_BACKSPACE:
		beende()


func _physics_process(delta: float) -> void:
	_uhr += delta
	if XRManager.is_vr_active() and _aim.is_empty() and XRManager.get_player():
		for tracker: StringName in [&"left_hand", &"right_hand"]:
			var aim := XRController3D.new()
			aim.tracker = tracker
			aim.pose = &"aim"
			XRManager.get_player().add_child(aim)
			_aim.append(aim)
	if is_instance_valid(_waffe) and not laeuft():
		_waffe.visible = XRManager.einfach and not _anderer_laeuft()
	if not laeuft():
		return
	if not XRManager.einfach or _kamera() == null:
		beende()
		return
	if _aufbau > 0:
		_baue_auf()
		return
	if stand == Stand.ERWISCHT:
		_ende_in -= delta
		if _ende_in <= 0.0:
			beende()
		return
	# umgefallene Zombies räumen sich selbst weg
	_zombies.assign(_zombies.filter(func(z): return is_instance_valid(z) and not z.is_queued_for_deletion()))
	_bediene_waffe(delta)
	_fuehre_zombies(delta)
	_fuehre_wellen(delta)
	_fuehre_munition()
	if stand == Stand.SPIEL:
		_licht(delta)


func _baue_auf() -> void:
	if _uhr < _naechster:
		return
	if _aufbau == 1:
		_nacht.ein(_welt)
		_baue_karte()
		_aufbau = 2
		_naechster = _uhr + 0.3
	elif NavigationServer3D.map_get_iteration_id(_karte) > 0:
		_sammle_punkte()
		for i in PACKUNGEN:
			_lege_munition(i == 0)
		_aufbau = 0
		_zeige().blende(Color(0, 0, 0, 0), 1.0)
		_zeige().schreibe("Wenig Munition.\nÜberlebe.", 4.0)


# ---------------------------------------------------------------------------
# Haus
# ---------------------------------------------------------------------------

func _baue_karte() -> void:
	var netz := NavigationMesh.new()
	netz.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	netz.cell_size = 0.1
	netz.cell_height = 0.05
	netz.agent_radius = 0.2
	netz.agent_height = 1.6
	netz.agent_max_climb = 0.35
	netz.agent_max_slope = 75.0      # wie der FPV-Player: Treppenrampen sind in Wendungen steil
	var quelle := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(netz, quelle, _welt.get_node("Kollision"))
	NavigationServer3D.bake_from_source_geometry_data(netz, quelle)
	_karte = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(_karte, netz.cell_size)
	NavigationServer3D.map_set_cell_height(_karte, netz.cell_height)
	NavigationServer3D.map_set_active(_karte, true)
	_region = NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(_region, _karte)
	NavigationServer3D.region_set_navigation_mesh(_region, netz)


## Ein Raster in jedem Raum (die Raumsonden sind je ein Kasten um einen Raum).
func _sammle_punkte() -> void:
	_punkte = PackedVector3Array()
	var sonden := _welt.get_node_or_null("Reflexionen")
	if sonden == null:
		return
	for sonde: ReflectionProbe in sonden.get_children():
		var mitte := sonde.global_position
		var halb := sonde.size * 0.5
		var boden := mitte.y - halb.y
		var x := mitte.x - halb.x + 0.5
		while x < mitte.x + halb.x - 0.4:
			var z := mitte.z - halb.z + 0.5
			while z < mitte.z + halb.z - 0.4:
				var p := NavigationServer3D.map_get_closest_point(_karte, Vector3(x, boden + 0.1, z))
				if Vector2(p.x - x, p.z - z).length() < 0.15 and absf(p.y - boden) < 0.5:
					_punkte.append(p)
				z += 0.7
			x += 0.7


## Weglänge, INF = nicht erreichbar.
func _laenge(von: Vector3, nach: Vector3) -> float:
	var weg := NavigationServer3D.map_get_path(_karte, von, nach, true)
	if weg.is_empty() or weg[-1].distance_to(NavigationServer3D.map_get_closest_point(_karte, nach)) > 0.4:
		return INF
	var summe := 0.0
	for i in weg.size() - 1:
		summe += weg[i].distance_to(weg[i + 1])
	return summe


func _frei(von: Vector3, nach: Vector3) -> bool:
	return _strahl(von, nach, 1).is_empty()


func _strahl(von: Vector3, nach: Vector3, maske: int) -> Dictionary:
	return _kamera().get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(von, nach, maske))


func _kamera() -> Camera3D:
	return XRManager.get_camera()


func _fuesse() -> Vector3:
	var kopf := _kamera().global_position
	return Vector3(kopf.x, XRManager.get_player().global_position.y, kopf.z)


# ---------------------------------------------------------------------------
# Waffe
# ---------------------------------------------------------------------------

## [Ursprung, Richtung]: aus dem Lauf, am Desktop aus der Bildmitte.
func _ziellinie() -> Array:
	if _hand >= 0:
		return [_waffe.to_global(Waffe.MUENDUNG), -_waffe.global_basis.z.normalized()]
	return [_kamera().global_position, -_kamera().global_basis.z]


func _bediene_waffe(delta: float) -> void:
	var druck := 0.0
	if _hand >= 0:
		druck = _aim[_hand].get_float("trigger")
	elif _klick:
		druck = 1.0
		_abgedrueckt = false
	_klick = false
	_wieder_ab -= delta
	if druck > 0.6 and not _abgedrueckt and _wieder_ab <= 0.0:
		_abgedrueckt = true
		_wieder_ab = 0.35
		_schiesse()
	elif druck < 0.3:
		_abgedrueckt = false
	_waffe.schild.text = "Schuss %d   Leben %d" % [_schuss, _leben]

	if _laser == null:
		var kugel := SphereMesh.new()
		kugel.radius = 0.012
		kugel.height = 0.024
		var rot := StandardMaterial3D.new()
		rot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rot.albedo_color = Color(1, 0.05, 0.02)
		kugel.material = rot
		_laser = MeshInstance3D.new()
		_laser.mesh = kugel
		add_child(_laser)
	var linie := _ziellinie()
	var treffer := _strahl(linie[0], linie[0] + linie[1] * 15.0, 1)
	var zombie := _getroffen(linie[0], linie[0] + linie[1] * 15.0 if treffer.is_empty() else treffer.position)
	_laser.visible = not zombie.is_empty() or not treffer.is_empty()
	if _laser.visible:
		_laser.global_position = (treffer.position if zombie.is_empty() else zombie.ort)


## Vorderster Zombie auf der Strecke: {zombie, ort, kopf} oder leer.
func _getroffen(von: Vector3, bis: Vector3) -> Dictionary:
	var bester := {}
	var naechster := INF
	for z in _zombies:
		if z.tot:
			continue
		var p := Geometry3D.get_closest_points_between_segments(von, bis,
				z.global_position + Vector3.UP * 0.15, z.global_position + Vector3.UP * 1.68)
		var hoehe := p[1].y - z.global_position.y
		var abstand := p[0].distance_to(p[1])
		var weit := von.distance_to(p[0])
		if abstand < (0.2 if hoehe > Zombie.KOPF_UNTEN else 0.27) and weit < naechster:
			naechster = weit
			bester = {"zombie": z, "ort": p[0], "kopf": hoehe > Zombie.KOPF_UNTEN}
	return bester


func _schiesse() -> void:
	if _schuss <= 0:
		_ton("leer")
		_vibriere(0.2, 0.04, _hand)
		return
	_schuss -= 1
	_waffe.feuer()
	_muendungsfeuer = 0.07
	_ton("schuss", null, 2.0)
	_vibriere(1.0, 0.12, _hand)
	var linie := _ziellinie()
	var bis: Vector3 = linie[0] + linie[1] * 25.0
	var wand := _strahl(linie[0], bis, 1)
	var treffer := _getroffen(linie[0], bis if wand.is_empty() else wand.position)
	if treffer.is_empty():
		return
	var zombie: Node3D = treffer.zombie
	if zombie.triff(2 if treffer.kopf else 1):
		_erledigt += 1
		_ton("sterben", zombie.global_position + Vector3.UP, 4.0)
	else:
		_ton("treffer", treffer.ort, 4.0)


# ---------------------------------------------------------------------------
# Zombies
# ---------------------------------------------------------------------------

func _lebende() -> int:
	return _zombies.filter(func(z): return not z.tot).size()


func _fuehre_wellen(delta: float) -> void:
	if _offen == 0 and _lebende() == 0:
		_pause -= delta
		if _pause <= 0.0:
			_welle += 1
			_offen = 2 + _welle
			_pause = 8.0
			_naechster = _uhr + 1.5
			_ton("welle")
			_zeige().schreibe("Welle %d" % _welle, 2.5)
	elif _offen > 0 and _uhr >= _naechster and _lebende() < mini(2 + _welle, 6):
		if _wecke():
			_offen -= 1
		_naechster = _uhr + 3.0
	if _leben < LEBEN:
		_erholung -= delta
		if _erholung <= 0.0:
			_leben += 1
			_erholung = ERHOLUNG


## Neuer Zombie irgendwo im Haus, möglichst außer Sicht und ein Stück zu laufen.
func _wecke() -> bool:
	if _punkte.is_empty():
		return false
	var fuss := _fuesse()
	var kopf := _kamera().global_position
	var vorn := -_kamera().global_basis.z
	for versuch in 60:
		var p := _punkte[randi() % _punkte.size()]
		var streng := versuch < 40
		if p.distance_to(fuss) < (4.0 if streng else 2.5):
			continue
		var weit := _laenge(p, fuss)
		if weit == INF or (streng and (weit < 4.0 or weit > 14.0)):
			continue
		var augen := p + Vector3.UP * 1.5
		if streng and vorn.dot((augen - kopf).normalized()) > 0.4 and _frei(kopf, augen):
			continue
		var z := Zombie.new()
		z.tempo = minf(0.55 + 0.08 * (_welle - 1), 1.0) * randf_range(0.85, 1.15)
		add_child(z)
		z.global_position = p - Vector3.UP * NETZ_HOEHE
		_nacht.ersetze(z)
		_zombies.append(z)
		return true
	return false


func _fuehre_zombies(delta: float) -> void:
	_takt -= delta
	var neu := _takt <= 0.0
	if neu:
		_takt = 0.4
	var fuss := _fuesse()
	for z in _zombies:
		if z.tot:
			continue
		var ort: Vector3 = z.global_position
		var nah := Vector2(fuss.x - ort.x, fuss.z - ort.z).length() < 0.75 and absf(fuss.y - ort.y) < 1.2 \
				and _frei(ort + Vector3.UP, fuss + Vector3.UP)
		if neu:
			var weg := NavigationServer3D.map_get_path(_karte, ort, fuss, true)
			if weg.size() > 1:
				weg.remove_at(0)
			for i in weg.size():
				weg[i].y -= NETZ_HOEHE
			z.weg = weg
			_oeffne_tuer(ort)
		z.gehe(delta, nah, Vector3(fuss.x, ort.y, fuss.z))
		# nicht ineinander stehen
		for anderer in _zombies:
			if anderer != z and not anderer.tot:
				var weg_von: Vector3 = z.global_position - anderer.global_position
				weg_von.y = 0.0
				if weg_von.length() < 0.45 and weg_von.length() > 0.01:
					z.global_position += weg_von.normalized() * delta * 0.5
		# auf dem Boden bleiben, auch auf den Treppen
		var boden := _strahl(z.global_position + Vector3.UP * 0.6, z.global_position + Vector3.DOWN * 0.6, 2)
		if boden:
			z.global_position.y = move_toward(z.global_position.y, boden.position.y, delta * 3.0)

		z.stoehnt_in -= delta
		if z.stoehnt_in <= 0.0:
			z.stoehnt_in = randf_range(3.0, 7.0)
			_ton("stoehnen%d" % randi_range(1, 3), z.global_position + Vector3.UP * 1.6, 2.0)
		if nah:
			z.angriff_in -= delta
			if z.angriff_in <= 0.0:
				z.angriff_in = 1.5
				_verletze()
				if stand != Stand.SPIEL:
					return
		else:
			z.angriff_in = maxf(z.angriff_in, 0.6)


## Zimmertüren sind nicht in der Kollision: Zombies drücken sie auf.
func _oeffne_tuer(ort: Vector3) -> void:
	var tueren := _welt.get_node_or_null("Drehfenster")
	if tueren == null:
		return
	for tuer: Dictionary in tueren.tueren():
		if tuer.zu and absf(tuer.mitte.y - ort.y) < 1.2 \
				and Vector2(tuer.mitte.x - ort.x, tuer.mitte.z - ort.z).length() < 1.1:
			tueren.fahre_tuer(tuer.index, true, 120.0)
			_ton(KNARREN, tuer.mitte + Vector3.UP, 2.0)


func _verletze() -> void:
	_leben -= 1
	_erholung = ERHOLUNG
	_zeige().blitz(Color(0.55, 0.0, 0.0, 0.6))
	_ton("schaden")
	_vibriere(1.0, 0.3)
	if _leben <= 0:
		_erwischt()


# ---------------------------------------------------------------------------
# Munition
# ---------------------------------------------------------------------------

## nah = in Laufweite der Person, damit man am Anfang eine findet.
func _lege_munition(nah: bool) -> bool:
	if _punkte.is_empty():
		return false
	var fuss := _fuesse()
	for versuch in 80:
		var p := _punkte[randi() % _punkte.size()]
		if p.distance_to(fuss) < 2.5 or _packungen.any(func(m): return m.global_position.distance_to(p) < 3.0):
			continue
		var weit := _laenge(fuss, p)
		if weit == INF or (nah and versuch < 60 and weit > 9.0):
			continue
		var m := Munition.new()
		add_child(m)
		m.global_position = p - Vector3.UP * NETZ_HOEHE
		_packungen.append(m)
		return true
	return false


## Einsammeln im Vorbeigehen oder mit der Hand.
func _fuehre_munition() -> void:
	var kopf := _kamera().global_position
	for m in _packungen.duplicate():
		var ort: Vector3 = m.mitte()
		var nimm := Vector2(ort.x - kopf.x, ort.z - kopf.z).length() < 0.55 and absf(ort.y - kopf.y) < 1.4
		for aim in _aim:
			nimm = nimm or (aim.get_is_active() and aim.global_position.distance_to(ort) < 0.25)
		if nimm and _schuss < SCHUSS_MAX:
			_schuss = mini(_schuss + Munition.SCHUSS, SCHUSS_MAX)
			_packungen.erase(m)
			m.queue_free()
			_nachschub.append(_uhr + NACHSCHUB)
			_ton("laden")
			_vibriere(0.4, 0.08, _hand)
	if not _nachschub.is_empty() and _uhr >= _nachschub[0]:
		if _lege_munition(false):
			_nachschub.remove_at(0)
		else:
			_nachschub[0] = _uhr + 5.0


# ---------------------------------------------------------------------------
# Licht, Anzeige, Vibration, Ton
# ---------------------------------------------------------------------------

## Dämmerung; die Lampe sitzt an der Waffe, ein Schuss erhellt kurz den Raum.
func _licht(delta: float) -> void:
	_muendungsfeuer -= delta
	var quelle: Node3D = _waffe if _hand >= 0 else _kamera()
	_nacht.setze(HELL + (0.7 if _muendungsfeuer > 0.0 else 0.0), 1.0,
			quelle.global_position, -quelle.global_basis.z.normalized())


func _zeige() -> Node3D:
	if not is_instance_valid(_anzeige):
		_anzeige = Anzeige.new()
		_kamera().add_child(_anzeige)
	return _anzeige


## hand = -1: beide
func _vibriere(staerke: float, dauer: float, hand := -1) -> void:
	for i in 2:
		var controller := XRManager.get_player().get_node_or_null(HAENDE[i]) as XRController3D
		if controller and (hand < 0 or hand == i):
			controller.trigger_haptic_pulse("haptic", 0.0, staerke, dauer, 0.0)


## Spielt einen Ton, räumlich wenn ein Ort angegeben ist. Räumt sich selbst weg.
func _ton(datei: String, ort: Variant = null, db := 0.0) -> void:
	var player: Node
	if ort == null:
		player = AudioStreamPlayer.new()
	else:
		player = AudioStreamPlayer3D.new()
		player.unit_size = 4.0
		player.max_db = 6.0
	player.stream = load(datei if datei.begins_with("res://") else TOENE % datei)
	player.volume_db = db
	add_child(player)
	if ort != null:
		player.global_position = ort
	player.finished.connect(player.queue_free)
	player.play()
