## Grusel-Edition (Easter Egg). Autoload "Grusel", Ablauf und Bedienung: grusel/README.md
##
## Start: nur im einfachen Modus, Knopf auf der Wärmepumpe mit Grip drücken.
## Nach dem Knopf bleibt alles normal. Erst nach VORLAUF Sekunden im Haus geht es los, vom
## Handy aus sofort. Beides beginnt unmerklich: Es dämmert über UEBERGANG Sekunden.
## Ende: nach dem Finale von selbst. Vorher: A eine Sekunde halten (Moduswechsel), den Knopf
## noch einmal drücken oder am Desktop die Rücktaste. Danach ist alles wie vorher.
##
## Hängt sich nur an die geladene Szene an und ändert keine Szenendatei.
extends Node

const Nacht := preload("res://grusel/nacht.gd")
const Vermesser := preload("res://grusel/vermesser.gd")
const Schalter := preload("res://grusel/schalter.gd")
const TOENE := "res://grusel/sounds/%s.wav"
const SICHTWINKEL := 50.0        # Grad zur Blickrichtung, innerhalb gilt die Figur als gesehen
const VORLAUF := 15.0            # Sekunden im Haus, bevor nach dem Knopf etwas passiert
const KUERZEL := "sc"            # Schalter im Handy-Viewer
const UEBERGANG := 30.0          # Sekunden vom Tageslicht zur Dämmerung

enum Akt { AUS, WARTEN, STROM, UNRUHE, HAUS, BEGEGNUNG, JAGD, FINALE }

var akt := Akt.AUS

var _welt: Node
var _schalter: Node3D
var _nacht := Nacht.new()
var _figur: Node3D
var _uhr := 0.0                  # seit dem Start
var _seit := 0.0                 # seit Beginn des Akts
var _im_haus := 0.0              # beim Warten: Sekunden im Haus
var _termine: Array = []         # [Zeitpunkt in _uhr, Callable]
var _daten := {}                 # Zustand des laufenden Akts
var _tueren_vorher: Array = []
var _stores_vorher: Array = []
var _weg: Array = []             # ausgeblendete Möbel (leeres Haus)

var _hell := 1.0
var _hell_ziel := 1.0
var _hell_tempo := 0.15          # Änderung der Helligkeit je Sekunde
var _lampe := 0.0
var _lampe_ziel := 0.0
var _lampe_am_kopf := false      # im Finale leuchtet der Blick
var _flackern_bis := 0.0

var _blende: MeshInstance3D      # Schwarzblende vor der Kamera
var _deckung := 0.0
var _deckung_ziel := 0.0
var _deckung_tempo := 4.0

var _hand_licht: XRController3D  # rechte Hand, Pose "aim"
var _lampen_modell: MeshInstance3D
var _schleifen := {}             # Name -> Player


func _ready() -> void:
	add_to_group("spielmodus")
	SceneManager.scene_loaded.connect(_neue_welt)


## Beim Warten gilt der Modus als nicht laufend: Es soll noch nichts anders aussehen (die
## Pistole bleibt liegen). Startet dann der Zombie-Modus, verfällt das Warten.
func laeuft() -> bool:
	return akt > Akt.WARTEN


## Für den Handy-Viewer: 0 aus, 1 wartet, 2 läuft.
func fern_stand() -> int:
	return 0 if akt == Akt.AUS else 1 if akt == Akt.WARTEN else 2


## Schalter im Handy-Viewer: beginnt sofort, ohne Warten auf die Zeit im Haus.
func fern(an: bool) -> void:
	if not an:
		if akt != Akt.AUS:
			abbrechen()
	elif akt == Akt.AUS and XRManager.einfach and not _anderer_laeuft() and is_instance_valid(_schalter):
		_starte()


## Läuft gerade der Zombie-Modus?
func _anderer_laeuft() -> bool:
	return get_tree().get_nodes_in_group("spielmodus").any(func(m): return m != self and m.laeuft())


func _neue_welt(_pfad: String) -> void:
	if akt != Akt.AUS:
		abbrechen()
	_schalter = null
	_welt = get_tree().current_scene.get_node_or_null("World")
	var modell := _welt.get_node_or_null("Modell") if _welt else null
	if modell == null:
		return
	# Die Wärmepumpe heißt in Blender "WP.002"
	var pumpen := modell.find_children("WP_*", "MeshInstance3D", true, false)
	if pumpen.is_empty():
		push_warning("Grusel: Wärmepumpe (WP_*) nicht gefunden, kein Schalter.")
		return
	var pumpe: MeshInstance3D = pumpen[0]
	var box: AABB = pumpe.global_transform * pumpe.get_aabb()
	_schalter = Schalter.new()
	_welt.add_child(_schalter)
	# oben, nahe der Hausseite (-X), damit man vom Weg aus herankommt
	_schalter.global_position = Vector3(box.position.x + 0.14, box.end.y, box.get_center().z)
	_schalter.visible = XRManager.einfach
	_schalter.gedrueckt.connect(_auf_schalter)


func _auf_schalter() -> void:
	if akt == Akt.AUS:
		_scharf()
	elif _uhr > 3.0:             # beide Hände zugleich sollen nicht sofort wieder ausschalten
		abbrechen()


func _unhandled_key_input(event: InputEvent) -> void:
	if akt != Akt.AUS and event.pressed and (event as InputEventKey).keycode == KEY_BACKSPACE:
		abbrechen()


func _physics_process(delta: float) -> void:
	if is_instance_valid(_schalter):
		_schalter.visible = XRManager.einfach and not _anderer_laeuft()
	_zeige_blende(delta)
	if akt == Akt.AUS:
		return
	if akt == Akt.WARTEN:
		_warte(delta)
		return
	if not XRManager.einfach or _kamera() == null:
		abbrechen()
		return
	_uhr += delta
	_seit += delta
	_fuehre_termine()
	match akt:
		Akt.UNRUHE:
			if (_seit > 38.0 and _drinnen()) or _seit > 75.0:
				_wechsle(Akt.HAUS)
		Akt.BEGEGNUNG:
			_begegnung()
		Akt.JAGD:
			_jagd(delta)
	if akt != Akt.AUS:
		_licht(delta)


# ---------------------------------------------------------------------------
# Ablauf
# ---------------------------------------------------------------------------

## Knopf gedrückt: nur merken, sichtbar ändert sich nichts.
func _scharf() -> void:
	akt = Akt.WARTEN
	_uhr = 0.0
	_im_haus = 0.0
	_ton("schalter", _schalter.global_position)


func _warte(delta: float) -> void:
	if not XRManager.einfach or _anderer_laeuft() or _kamera() == null:
		akt = Akt.AUS
		return
	_uhr += delta
	if _drinnen():
		_im_haus += delta
		if _im_haus >= VORLAUF:
			_starte()


func _starte() -> void:
	akt = Akt.STROM
	_uhr = 0.0
	_seit = 0.0
	_termine.clear()
	var tueren := _welt.get_node_or_null("Drehfenster")
	var stores := _welt.get_node_or_null("Raffstores")
	_tueren_vorher = tueren.zustand() if tueren else []
	_stores_vorher = stores.zustand() if stores else []
	_hell = 1.0
	_hell_ziel = 1.0
	_hell_tempo = 0.15
	_lampe = 0.0
	_lampe_ziel = 0.0
	_lampe_am_kopf = false
	_flackern_bis = 0.0

	_plane(0.1, func():          # bei hell = 1 ist der Materialtausch nicht zu sehen
		_nacht.ein(_welt, false)
		_hell_ziel = 0.35
		_hell_tempo = 0.65 / UEBERGANG
		_schleife("drohne", null, -50.0)    # schleicht sich mit ein
		var drohne: Node = _schleifen["drohne"]
		drohne.create_tween().tween_property(drohne, "volume_db", -14.0, UEBERGANG))
	_plane(10.0, func(): _ton("klopfen", _unter_mir(), 0.0))    # leise, noch in der Dämmerung
	_plane(UEBERGANG, func(): _wechsle(Akt.UNRUHE))


func _wechsle(neu: Akt) -> void:
	akt = neu
	_seit = 0.0
	_termine.clear()
	_daten = {}
	_hell_tempo = 0.15
	match neu:
		Akt.UNRUHE:
			_plane(3.0, func(): _ton("klopfen", _unter_mir(), 2.0))
			_plane(11.0, _schritte_oben)
			_plane(19.0, func(): _ton("klopfen", _unter_mir(), 6.0))
			_plane(27.0, _geistertuer)
			_plane(34.0, _schritte_oben)
		Akt.HAUS:
			_hell_ziel = 0.09
			_flackere(1.4)
			_lautstaerke("drohne", -10.0)
			_plane(1.4, _raffstores_zu)
			_plane(3.5, func():
				_ton("schalter")
				_lampe_ziel = 1.0)
			_plane(10.0, _tueren_knallen)
			_plane(15.0, func(): _ton("fluestern", _hinter_mir(0.7), 0.0))
			_plane(20.0, func():
				_flackere(1.2)
				_ton("klopfen", _kopf() + Vector3.UP * 2.5, 6.0))
			_plane(25.0, func(): _wechsle(Akt.BEGEGNUNG))
		Akt.BEGEGNUNG:
			_beginne_begegnung()
		Akt.JAGD:
			_hell_ziel = 0.05
			_daten = {"pause": 0.0, "schlag": 0.0, "schritte": 0, "gesehen": 0.0}
			_flackere(1.2)
			_plane(0.6, _raeume_leer)
			var ziel := _verstecktes_ziel(6.0)
			if ziel.is_finite():
				_stelle_figur(ziel)
		Akt.FINALE:
			_finale()


func _schritte_oben() -> void:
	var quer := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 3.0
	var player := _ton("schritte", _kopf() + Vector3.UP * 2.8 - quer, 6.0)
	create_tween().tween_property(player, "global_position", _kopf() + Vector3.UP * 2.8 + quer, 3.5)


## Eine Tür in der Nähe geht langsam von selbst auf; sonst knarrt es aus dem Haus.
func _geistertuer() -> void:
	var tuer := _tuer(1.5, 9.0)
	if tuer.is_empty():
		_ton("knarren", _richtung_haus(5.0), 4.0)
		return
	_welt.get_node("Drehfenster").fahre_tuer(tuer.index, true, 14.0)
	_ton("knarren", tuer.mitte + Vector3.UP, 4.0)


func _raffstores_zu() -> void:
	var stores := _welt.get_node_or_null("Raffstores")
	if stores == null:
		return
	stores.fahre_alle(100.0)
	var orte: Array = stores.orte()
	var kopf := _kopf()
	orte.sort_custom(func(a, b): return kopf.distance_squared_to(a) < kopf.distance_squared_to(b))
	for ort: Vector3 in orte.slice(0, 3):
		_ton("rollladen", ort, -2.0)


func _tueren_knallen() -> void:
	var tueren := _welt.get_node_or_null("Drehfenster")
	var naechste := _richtung_haus(4.0)
	var abstand := INF
	if tueren:
		for tuer: Dictionary in tueren.tueren():
			if not tuer.zu:
				tueren.fahre_tuer(tuer.index, false, 420.0)
				var d: float = _kopf().distance_to(tuer.mitte)
				if d < abstand:
					abstand = d
					naechste = tuer.mitte + Vector3.UP
	_ton("knall", naechste, 8.0)
	_vibriere(0.5, 0.15)


## Liminal: Im Flackern verschwinden die Möbel.
func _raeume_leer() -> void:
	for moebel: Node3D in _welt.get_node("Modell").find_children("*Möbel*", "Node3D", false, false):
		if moebel.visible:
			moebel.visible = false
			_weg.append(moebel)


# --- Akt 3: hinter einer Tür ------------------------------------------------

func _beginne_begegnung() -> void:
	var tuer := _tuer(1.5, 14.0)
	if tuer.is_empty():
		_beginne_erscheinung()
		return
	# Figur auf die abgewandte Seite der Tür
	var normale: Vector3 = tuer.arm.cross(Vector3.UP).normalized()
	if normale.dot(_kopf() - tuer.mitte) > 0.0:
		normale = -normale
	var mitte: Vector3 = tuer.mitte
	var tiefe := 0.75 if _frei(mitte + Vector3.UP, mitte + normale * 1.0 + Vector3.UP) else 0.45
	_daten = {"tuer": tuer, "offen": false}
	_stelle_figur(mitte + normale * tiefe, mitte)
	_figur.scale = Vector3.ONE * 0.9      # sonst hängt der Kopf hinter dem Türsturz
	_schleife("atmen", mitte + normale * 0.2 + Vector3.UP * 1.6, 4.0)


## Ohne passende Tür: Er steht außerhalb des Blickfelds und verschwindet, sobald man ihn ansieht.
func _beginne_erscheinung() -> void:
	_daten = {"tuer": {}, "gesehen": 0.0, "weg": false}
	var ziel := _verstecktes_ziel(5.0)
	if ziel.is_finite():
		_stelle_figur(ziel)
		_schleife("atmen", ziel + Vector3.UP * 1.8, 4.0)


func _begegnung() -> void:
	var tuer: Dictionary = _daten.get("tuer", {})
	if not tuer.is_empty():
		if _daten.offen:
			return
		var abstand := Vector2(_kopf().x - tuer.mitte.x, _kopf().z - tuer.mitte.z).length()
		# erst das Atmen wirken lassen, auch wenn man schon davorsteht
		if _seit > 2.5 and abstand < 2.3 and absf(tuer.mitte.y - _fuesse()) < 1.2:
			_daten.offen = true
			_welt.get_node("Drehfenster").fahre_tuer(tuer.index, true, 380.0)
			_ton("schrei", tuer.mitte + Vector3.UP * 1.8, 2.0)
			_lampe_am_kopf = true
			_vibriere(1.0, 0.4)
			_plane(1.0, func():
				_blende_auf(1.0, 30.0)
				_stoppe("atmen"))
			_plane(1.25, func():
				_entferne_figur()
				_lampe_am_kopf = false
				_welt.get_node("Drehfenster").fahre_tuer(tuer.index, false, 500.0)
				_blende_auf(0.0, 6.0))
			_plane(1.55, func(): _ton("knall", tuer.mitte + Vector3.UP, 6.0))
			_plane(6.0, func(): _wechsle(Akt.JAGD))
		elif _seit > 30.0:        # niemand kommt zur Tür
			_stoppe("atmen")
			_entferne_figur()
			_seit = 0.0
			_beginne_erscheinung()
		return
	if _daten.weg:
		return
	if _figur and _sieht_figur():
		_daten.gesehen += get_physics_process_delta_time()
	if _daten.gesehen > 0.7 or _seit > 25.0:
		_daten.weg = true
		_flackere(0.8)
		_ton("klacken", _figur.global_position if _figur else null, 6.0)
		_stoppe("atmen")
		_plane(0.5, _entferne_figur)
		_plane(4.0, func(): _wechsle(Akt.JAGD))


# --- Akt 4: er kommt näher ---------------------------------------------------

func _jagd(delta: float) -> void:
	if _figur == null:
		var ziel := _verstecktes_ziel(5.0)
		if ziel.is_finite():
			_stelle_figur(ziel)
		elif _seit > 8.0:
			_wechsle(Akt.FINALE)
		return
	var abstand := Vector2(_kopf().x - _figur.global_position.x,
			_kopf().z - _figur.global_position.z).length()
	var gesehen := _sieht_figur()
	_daten.pause -= delta
	if gesehen:
		_daten.gesehen += delta
	elif _daten.pause <= 0.0:
		# Näher heran, wenn niemand hinsieht; auch nachsetzen, wenn man weggelaufen ist
		var ziel := _verstecktes_ziel(clampf(abstand - 1.3, 1.3, 6.0))
		if ziel.is_finite():
			_stelle_figur(ziel)
			_ton("klacken", ziel + Vector3.UP * 1.5, 4.0)
			_daten.schritte += 1
			_daten.gesehen = 0.0
		_daten.pause = randf_range(1.8, 3.0)

	_daten.schlag -= delta
	if _daten.schlag <= 0.0:
		_daten.schlag = remap(clampf(abstand, 1.3, 6.0), 1.3, 6.0, 0.42, 1.15)
		_ton("herz", null, remap(clampf(abstand, 1.3, 6.0), 1.3, 6.0, 4.0, -8.0))
		_vibriere(remap(clampf(abstand, 1.3, 6.0), 1.3, 6.0, 0.8, 0.25), 0.07)
	if abstand < 2.5 and randf() < delta * 0.4:
		_flackere(0.7)

	var ganz_nah: bool = abstand < 1.8 and _daten.schritte >= 3 and _daten.gesehen > 0.8
	if ganz_nah or _seit > 45.0:
		_wechsle(Akt.FINALE)


# --- Akt 5 ---------------------------------------------------------------------

func _finale() -> void:
	for datei: String in _schleifen.keys():
		_stoppe(datei)
	_entferne_figur()
	_hell = 0.0
	_hell_ziel = 0.0
	_lampe = 0.0
	_lampe_ziel = 0.0
	_flackern_bis = 0.0
	# Im Dunkeln sieht man nur das rote Auge, erst weit weg, dann näher
	_plane(1.0, func(): _vor_mich(5.0))
	_plane(1.9, func():
		_vor_mich(2.2)
		_ton("klacken", _figur.global_position + Vector3.UP * 2.0, 4.0))
	_plane(2.8, func():
		_vor_mich(0.75)
		_ton("schrei", null, 4.0)
		_vibriere(1.0, 0.8))
	_plane(3.05, func():
		_lampe_am_kopf = true
		_lampe = 1.0
		_lampe_ziel = 1.0)
	_plane(3.9, func():
		_blende_auf(1.0, 100.0))
	_plane(4.3, _aufraeumen)
	_plane(6.5, func():
		akt = Akt.AUS
		_termine.clear()
		_blende_auf(0.0, 0.8)
		_ton("vogel", null, -6.0))


## Figur in Blickrichtung, höchstens so weit, wie keine Wand dazwischen ist. Das Auge steht
## auf Augenhöhe, egal wie groß man ist oder ob man sitzt.
func _vor_mich(weite: float) -> void:
	var vorn := -_kamera().global_basis.z
	vorn.y = 0.0
	vorn = vorn.normalized()
	var kopf := _kopf()
	while weite > 0.75 and not _frei(kopf, kopf + vorn * (weite + 0.2)):
		weite = maxf(weite - 0.5, 0.75)
	_stelle_figur(kopf + vorn * weite + Vector3.DOWN * Vermesser.AUGE_HOEHE, kopf)


## Sofort beenden und alles zurücksetzen.
func abbrechen() -> void:
	if akt == Akt.WARTEN:        # noch nichts verändert, also nichts zurückzusetzen
		akt = Akt.AUS
		return
	_termine.clear()
	_aufraeumen()
	_deckung = 0.0
	_deckung_ziel = 0.0
	_zeige_blende(0.0)
	akt = Akt.AUS


func _aufraeumen() -> void:
	for kind in get_children():
		if kind is AudioStreamPlayer or kind is AudioStreamPlayer3D:
			kind.queue_free()
	_schleifen.clear()
	_entferne_figur()
	_nacht.aus()
	for moebel in _weg:
		if is_instance_valid(moebel):
			moebel.visible = true
	_weg.clear()
	_lampe_am_kopf = false
	_lampe = 0.0
	_lampe_ziel = 0.0             # sonst holt _licht() sie nach dem Finale wieder hervor
	if is_instance_valid(_lampen_modell):
		_lampen_modell.visible = false
	if is_instance_valid(_welt):
		var tueren := _welt.get_node_or_null("Drehfenster")
		if tueren:
			tueren.stelle_zurueck(_tueren_vorher)
		var stores := _welt.get_node_or_null("Raffstores")
		if stores:
			stores.stelle_zurueck(_stores_vorher)


func _plane(in_sekunden: float, was: Callable) -> void:
	_termine.append([_uhr + in_sekunden, was])


func _fuehre_termine() -> void:
	var faellig := _termine.filter(func(t): return t[0] <= _uhr)
	_termine = _termine.filter(func(t): return t[0] > _uhr)
	for termin in faellig:
		termin[1].call()


# ---------------------------------------------------------------------------
# Figur
# ---------------------------------------------------------------------------

func _stelle_figur(ort: Vector3, blick_auf: Vector3 = Vector3.INF) -> void:
	if _figur == null:
		_figur = Vermesser.new()
		add_child(_figur)
		_nacht.ersetze(_figur)
	_figur.global_position = ort
	var zu := (blick_auf if blick_auf.is_finite() else _kopf()) - ort
	_figur.rotation = Vector3(0.0, atan2(zu.x, zu.z), 0.0)


func _entferne_figur() -> void:
	if is_instance_valid(_figur):
		_figur.queue_free()
	_figur = null


func _sieht_figur() -> bool:
	var punkt := _figur.global_position + Vector3.UP * 1.6
	var richtung := (punkt - _kopf()).normalized()
	return richtung.dot(-_kamera().global_basis.z) > cos(deg_to_rad(SICHTWINKEL)) and _frei(_kopf(), punkt)


## Freier Platz hinter der Person, den man beim Umdrehen sieht. INF = keiner.
func _verstecktes_ziel(abstand: float) -> Vector3:
	var vorn := -_kamera().global_basis.z
	var hinten := atan2(-vorn.x, -vorn.z)
	for weite: float in [abstand, abstand * 0.75, abstand * 0.55]:
		if weite < 1.2:
			break
		for versuch in 14:
			var winkel := hinten + randf_range(-1.7, 1.7)
			var ort := _kopf() + Vector3(sin(winkel), 0, cos(winkel)) * weite
			var boden := _boden(ort)
			if is_nan(boden) or absf(boden - _fuesse()) > 0.9:
				continue
			ort.y = boden
			if _frei(_kopf(), ort + Vector3.UP * 1.6):
				return ort
	return Vector3.INF


# ---------------------------------------------------------------------------
# Raum und Person
# ---------------------------------------------------------------------------

func _kamera() -> Camera3D:
	return XRManager.get_camera()


func _kopf() -> Vector3:
	return _kamera().global_position


func _fuesse() -> float:
	return XRManager.get_player().global_position.y


func _frei(von: Vector3, nach: Vector3) -> bool:
	var frage := PhysicsRayQueryParameters3D.create(von, nach, 1)
	return _kamera().get_world_3d().direct_space_state.intersect_ray(frage).is_empty()


func _boden(ort: Vector3) -> float:
	var von := Vector3(ort.x, _fuesse() + 1.0, ort.z)
	var frage := PhysicsRayQueryParameters3D.create(von, von + Vector3.DOWN * 2.2, 1 | 2)
	var treffer := _kamera().get_world_3d().direct_space_state.intersect_ray(frage)
	return treffer.position.y if treffer else NAN


## Die Raumsonden sind je ein Kasten um einen Raum.
func _raeume() -> Array:
	var sonden := _welt.get_node_or_null("Reflexionen")
	return sonden.get_children() if sonden else []


func _drinnen() -> bool:
	for sonde: ReflectionProbe in _raeume():
		if AABB(sonde.global_position - sonde.size * 0.5, sonde.size).has_point(_kopf()):
			return true
	return false


func _richtung_haus(weite: float) -> Vector3:
	var mitte := Vector3.ZERO
	var raeume := _raeume()
	for sonde: Node3D in raeume:
		mitte += sonde.global_position / raeume.size()
	var weg := mitte - _kopf()
	weg.y = 0.0
	if raeume.is_empty() or weg.length() < 0.5:
		weg = -_kamera().global_basis.z
	return _kopf() + weg.normalized() * weite


func _unter_mir() -> Vector3:
	var ort := _richtung_haus(1.5)
	ort.y = _fuesse() - 2.0
	return ort


func _hinter_mir(weite: float) -> Vector3:
	return _kopf() + _kamera().global_basis.z * weite


## Nächste geschlossene Zimmertür im selben Geschoss im Abstand [von, bis], {} = keine.
func _tuer(von: float, bis: float) -> Dictionary:
	var tueren := _welt.get_node_or_null("Drehfenster")
	var beste := {}
	if tueren == null:
		return beste
	for tuer: Dictionary in tueren.tueren():
		var d := Vector2(_kopf().x - tuer.mitte.x, _kopf().z - tuer.mitte.z).length()
		if tuer.zu and absf(tuer.mitte.y - _fuesse()) < 1.2 and d >= von and d <= bis:
			beste = tuer
			bis = d
	return beste


# ---------------------------------------------------------------------------
# Licht, Blende, Vibration, Ton
# ---------------------------------------------------------------------------

func _flackere(sekunden: float) -> void:
	_flackern_bis = _uhr + sekunden
	_ton("flackern", null, -8.0)


func _licht(delta: float) -> void:
	_hell = move_toward(_hell, _hell_ziel, delta * _hell_tempo)
	_nacht.himmel(clampf((_hell - 0.35) / 0.65, 0.0, 1.0))
	_lampe = move_toward(_lampe, _lampe_ziel, delta * 6.0)
	# höchstens drei Einbrüche pro Sekunde, schnelleres Blitzen kann Anfälle auslösen
	var faktor := 0.2 if _uhr < _flackern_bis and sin(_uhr * TAU * 3.0) > 0.2 else 1.0

	var quelle: Node3D = _kamera()
	if XRManager.is_vr_active():
		_erzeuge_hand()
		if _hand_licht.get_is_active() and not _lampe_am_kopf:
			quelle = _hand_licht
		_lampen_modell.visible = _lampe > 0.0
	_nacht.setze(_hell * faktor, _lampe * faktor, quelle.global_position, -quelle.global_basis.z)


func _erzeuge_hand() -> void:
	if is_instance_valid(_hand_licht):
		return
	_hand_licht = XRController3D.new()
	_hand_licht.tracker = &"right_hand"
	_hand_licht.pose = &"aim"
	XRManager.get_player().add_child(_hand_licht)
	var rohr := CylinderMesh.new()
	rohr.top_radius = 0.022
	rohr.bottom_radius = 0.016
	rohr.height = 0.12
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.12, 0.12, 0.13)
	rohr.material = material
	_lampen_modell = MeshInstance3D.new()
	_lampen_modell.mesh = rohr
	_lampen_modell.rotation.x = -PI * 0.5
	_hand_licht.add_child(_lampen_modell)


func _blende_auf(deckung: float, tempo: float) -> void:
	_deckung_ziel = deckung
	_deckung_tempo = tempo


func _zeige_blende(delta: float) -> void:
	_deckung = move_toward(_deckung, _deckung_ziel, _deckung_tempo * delta)
	var kamera := _kamera()
	if kamera == null:
		return
	if not is_instance_valid(_blende):
		if _deckung <= 0.0:
			return
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, blend_mix;
uniform float deckung = 0.0;
void fragment() { ALBEDO = vec3(0.0); ALPHA = deckung; }
"""
		var material := ShaderMaterial.new()
		material.shader = shader
		material.render_priority = 127
		var flaeche := QuadMesh.new()
		flaeche.size = Vector2(4, 4)
		flaeche.material = material
		_blende = MeshInstance3D.new()
		_blende.mesh = flaeche
		_blende.position.z = -0.3
		kamera.add_child(_blende)
	_blende.visible = _deckung > 0.0
	(_blende.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("deckung", _deckung)


func _vibriere(staerke: float, dauer: float) -> void:
	for seite in ["LeftController", "RightController"]:
		var hand := XRManager.get_player().get_node_or_null(seite) as XRController3D
		if hand:
			hand.trigger_haptic_pulse("haptic", 0.0, staerke, dauer, 0.0)


## Spielt einen Ton, räumlich wenn ein Ort angegeben ist. Räumt sich selbst weg.
func _ton(datei: String, ort: Variant = null, db := 0.0) -> Node:
	var player: Node
	if ort == null:
		player = AudioStreamPlayer.new()
	else:
		player = AudioStreamPlayer3D.new()
		player.unit_size = 4.0
		player.max_db = 6.0
	player.stream = load(TOENE % datei)
	player.volume_db = db
	add_child(player)
	if ort != null:
		player.global_position = ort
	player.finished.connect(player.queue_free)
	player.play()
	return player


func _schleife(datei: String, ort: Variant, db: float) -> void:
	_stoppe(datei)
	var player := _ton(datei, ort, db)
	var ton: AudioStreamWAV = player.stream.duplicate()
	ton.loop_mode = AudioStreamWAV.LOOP_FORWARD
	ton.loop_end = int(ton.get_length() * ton.mix_rate)
	player.stream = ton
	player.play()
	_schleifen[datei] = player


func _lautstaerke(datei: String, db: float) -> void:
	if _schleifen.has(datei):
		_schleifen[datei].volume_db = db


func _stoppe(datei: String) -> void:
	if _schleifen.has(datei):
		_schleifen[datei].queue_free()
		_schleifen.erase(datei)
