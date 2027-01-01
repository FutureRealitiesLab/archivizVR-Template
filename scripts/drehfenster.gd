## Drehflügel und Zimmertüren öffnen und schließen.
##
## Braucht aus Blender nur den normalen Export: jeder Flügel ist ein eigenes Mesh
## "<Fenster>_Flügel_<Feld>" mit Ursprung am Band. Geschlossen steht er wie der
## "<Fenster>_Rahmen"; die Bandseite ergibt sich aus der Lage des Meshes.
## Dachfenster bleiben außen vor. Bedient wird über den Knoten "Raffstores" (raffstore.gd):
## In VR nur mit Grip: Fenstergriff anfassen und den Flügel stufenlos ziehen. Jeder Flügel
## bewegt sich für sich. Ein Flügel ohne Griff (Stehflügel) wird an der freien Kante gefasst,
## sobald er oder sein Nachbar offen ist. Desktop: rechte Maustaste öffnet/schließt ganz.
## Fensterflügel stoppen an der Wand (Kollisionsmodell), spätestens bei "fensteroeffnung".
##
## Türen: "<Geschoss>_Tür_<Nr>_Blatt[_A|_B]" mit Ursprung am Band, geschlossen exportiert, der
## Griff "..._Griff[_A|_B]" daneben (wird beim Start ans Blatt gehängt). Eine Aufschlagrichtung
## steht nicht im Modell: Die Tür geht dorthin auf, wohin man zieht (Desktop: von der Person
## weg), aber nie in eine Wand. Ausnahmen mit fester Seite stehen in "nur_nach".
##
## Die Haustür ("EG_Haustuer_Flügel_N") ist für Godot ein Fensterflügel: nur nach innen.
## Griffe lassen sich überall anfassen, auf beiden Seiten des Blatts (innen wie außen).
##
## Im einfachen Modus gehen Türen beim Darauf-zu-Gehen auf (schiebe_auf, aus xr_locomotion.gd).
##
## Falttüren: "<Geschoss>_Falttür_<Nr>_Blatt_A|_B|_Griff", geschlossen exportiert. Blatt A dreht
## um seinen Ursprung an der Zarge, Blatt B um das Band zwischen den Blättern, um denselben
## Winkel in Gegenrichtung; das freie Ende bleibt so in der Laufschiene. Die Faltseite ergibt
## sich aus der Lage von Blatt A: weg von seiner Dicke. Mit Grip am Griff: zur Faltseite oder
## zur Zarge hin bewegen öffnet, zurück schließt.
##
## Schiebetüren: jedes Mesh "Schiebetür*". Mit Grip irgendwo am Blatt fassen und entlang seiner
## Längsachse schieben, vorerst ohne Anschlag.
extends Node

const MAUS_LAYER: int = 16       # nur für die Maus, der VR-Zielstrahl sieht ihn nicht

@export var modell: NodePath = ^"../Modell"
@export var oeffnung: float = 90.0     # Türen, Grad
## Türen mit fester Aufschlagrichtung: Name -> Richtung im Modell, in die das Blatt aufgeht.
## EG_Tür_01 (WC) geht aus dem Raum heraus in den Flur.
@export var nur_nach := {"EG_Tür_01": Vector3(0, 0, 1)}
@export var fensteroeffnung: float = 180.0   # Fensterflügel, Grad nach innen
@export var tempo: float = 70.0        # Grad pro Sekunde
@export var reichweite: float = 0.25   # Abstand Hand - Fenstergriff zum Zupacken (m)
@export var vorlauf: float = 1.0       # einfacher Modus: Türen gehen so weit vor einem auf (m)
@export var schiebe_tempo: float = 180.0   # Grad pro Sekunde, sonst läuft man ins Blatt
@export var faltwinkel: float = 88.0   # Falttüren, Grad je Blatt
@export var faltweg: float = 0.55      # Handweg für ganz auf (m)

var _fluegel: Array[Dictionary] = []
var _schieber: Array[Dictionary] = []   # mesh, start, achse (im Elternraum), stand (m)
var _falt: Array[Dictionary] = []       # a, b, Ausgangslage, seite, griffpunkt, stand, ziel
var _ruhelage := {}                     # Mesh -> Kehrwert der Lage wie exportiert (Handy-Viewer)


func _ready() -> void:
	add_to_group("greifbar")
	var wurzel := get_node_or_null(modell)
	if wurzel == null:
		push_warning("Drehfenster: Modell nicht gefunden.")
		return
	for mesh: MeshInstance3D in wurzel.find_children("*_Flügel_*", "MeshInstance3D", true, false):
		_erfasse(mesh)
	_finde_paare()
	for mesh: MeshInstance3D in wurzel.find_children("*_Tür_*_Blatt*", "MeshInstance3D", true, false):
		_erfasse_tuer(mesh)
	for mesh: MeshInstance3D in wurzel.find_children("*_Falttür_*_Blatt_A*", "MeshInstance3D", true, false):
		_erfasse_falttuer(mesh)
	for mesh: MeshInstance3D in wurzel.find_children("Schiebet*", "MeshInstance3D", true, false):
		var box := mesh.mesh.get_aabb()
		var laengs := Vector3.RIGHT if box.size.x > box.size.z else Vector3.BACK
		_schieber.append({"mesh": mesh, "start": mesh.position,
				"achse": (mesh.basis * laengs).normalized(), "stand": 0.0})
	for f in _fluegel + _schieber:
		_ruhelage[f.mesh] = (f.mesh as Node3D).global_transform.affine_inverse()
	for f in _falt:
		for blatt: Node3D in [f.a, f.b]:
			_ruhelage[blatt] = blatt.global_transform.affine_inverse()
	add_to_group("viewer_teil")


## Für den Handy-Viewer: Name -> Bewegung gegenüber dem Export (Welt) als 12 Zahlen
## (Basis spaltenweise, dann Ursprung). Nur was bewegt ist. Griffe fahren mit ihrem Blatt.
func viewer_stand() -> Dictionary:
	var bewegt := {}
	for mesh: Node3D in _ruhelage:
		var d: Transform3D = mesh.global_transform * (_ruhelage[mesh] as Transform3D)
		if d.is_equal_approx(Transform3D.IDENTITY):
			continue
		var zahlen: Array = []
		for v: Vector3 in [d.basis.x, d.basis.y, d.basis.z, d.origin]:
			zahlen.append_array([snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)])
		bewegt[String(mesh.name)] = zahlen
	return bewegt


func _erfasse(mesh: MeshInstance3D) -> void:
	var teile := String(mesh.name).split("_Flügel_")
	var rahmen: Node3D = null
	for nachbar in mesh.get_parent().get_children():
		if String(nachbar.name).begins_with(teile[0] + "_Rahmen"):
			rahmen = nachbar
	# Dachfenster liegen schräg
	if rahmen == null or mesh.basis.y.normalized().dot(Vector3.UP) < 0.99:
		return

	var box := mesh.mesh.get_aabb()
	var stand := angle_difference(rahmen.rotation.y, mesh.rotation.y)   # evtl. offen exportiert
	var griffpunkt := _finde_griff(mesh)
	var fluegel := {
		"mesh": mesh, "fenster": teile[0], "feld": teile[1].get_slice("_", 0).to_int(),
		"links": box.get_center().x > 0.0, "breite": box.size.x,
		"zu": rahmen.rotation.y, "stand": stand, "ziel": stand,
		"griff": griffpunkt.is_finite(), "griffpunkt": griffpunkt, "partner": -1, "tuer": false,
		"griffe": _griffkaesten(mesh),
	}
	_fluegel.append(fluegel)
	_bediene_per_maus(mesh, box)


func _bediene_per_maus(mesh: MeshInstance3D, box: AABB) -> void:
	_klickbar(mesh, box, schalte.bind(_fluegel.size() - 1))


func _klickbar(mesh: MeshInstance3D, box: AABB, aktion: Callable) -> void:
	var area := Area3D.new()
	area.collision_layer = MAUS_LAYER
	area.collision_mask = 0
	area.set_meta("maus", aktion)
	mesh.add_child(area)
	area.position = box.get_center()
	var form := CollisionShape3D.new()
	var quader := BoxShape3D.new()
	quader.size = Vector3(box.size.x, box.size.y, maxf(box.size.z, 0.08))
	form.shape = quader
	area.add_child(form)


func _erfasse_tuer(mesh: MeshInstance3D) -> void:
	var teile := String(mesh.name).split("_Blatt")
	var flagge := teile[1].left(2) if teile[1].left(2) in ["_A", "_B"] else ""
	var griffpunkt := Vector3.INF
	for nachbar in mesh.get_parent().get_children():
		if nachbar is MeshInstance3D and String(nachbar.name).begins_with(teile[0] + "_Griff" + flagge):
			nachbar.reparent(mesh)
			griffpunkt = nachbar.transform * (nachbar as MeshInstance3D).mesh.get_aabb().get_center()
			break

	# Vom Band zur freien Kante; bei den Blättern je nach Ausrichtung entlang X oder Z
	var box := mesh.mesh.get_aabb()
	var mitte := box.get_center()
	var arm := Vector3(mitte.x * 2.0, 0.0, 0.0) if box.size.x > box.size.z \
			else Vector3(0.0, 0.0, mitte.z * 2.0)
	var index := _fluegel.size()
	_fluegel.append({
		"mesh": mesh, "fenster": teile[0], "feld": 0,
		"links": true, "arm": arm,
		"zu": mesh.rotation.y, "stand": 0.0, "ziel": 0.0,
		"griff": griffpunkt.is_finite(), "griffpunkt": griffpunkt, "partner": -1, "tuer": true,
	})
	_bediene_per_maus(mesh, box)
	for i in index:
		if _fluegel[i].tuer and _fluegel[i].fenster == teile[0]:
			_fluegel[i].partner = index
			_fluegel[index].partner = i


func _erfasse_falttuer(a: MeshInstance3D) -> void:
	var stamm := String(a.name).get_slice("_Blatt_A", 0)
	var b: MeshInstance3D = null
	var griff: MeshInstance3D = null
	for nachbar in a.get_parent().get_children():
		if String(nachbar.name).begins_with(stamm + "_Blatt_B"):
			b = nachbar
		elif String(nachbar.name).begins_with(stamm + "_Griff"):
			griff = nachbar
	if b == null or griff == null:
		push_warning("Drehfenster: Falttür %s unvollständig." % stamm)
		return
	griff.reparent(b)
	var f := {
		"a": a, "b": b, "a_ort": a.position, "a_dreh": a.rotation.y,
		"b_ort": b.position, "b_dreh": b.rotation.y,
		"seite": signf(a.mesh.get_aabb().get_center().z),
		"griffpunkt": griff.transform * griff.mesh.get_aabb().get_center(),
		"stand": 0.0, "ziel": 0.0,
	}
	_falt.append(f)
	for blatt: MeshInstance3D in [a, b]:
		_klickbar(blatt, blatt.mesh.get_aabb(), schalte_falt.bind(_falt.size() - 1))


## stand = Faltwinkel in Bogenmaß, 0 = zu.
func _stelle_falt(f: Dictionary, stand: float) -> void:
	f.stand = stand
	var winkel: float = f.seite * stand
	f.a.rotation.y = f.a_dreh + winkel
	f.b.position = f.a_ort + Basis(Vector3.UP, winkel) * (f.b_ort - f.a_ort)
	f.b.rotation.y = f.b_dreh - winkel


func schalte_falt(index: int) -> void:
	var f := _falt[index]
	f.erase("tempo")
	f.ziel = deg_to_rad(faltwinkel) if f.ziel < 0.02 else 0.0


## Handweg, der öffnet: zur Zarge von Blatt A hin und auf die Faltseite (waagrecht, in m).
func _faltzug(f: Dictionary, hand: Vector3) -> float:
	var lokal: Vector3 = (f.a.get_parent() as Node3D).to_local(hand)
	var zu := Basis(Vector3.UP, f.a_dreh)
	var zur_zarge: Vector3 = -(zu * Vector3.RIGHT)
	var zur_faltseite: Vector3 = zu * Vector3(0.0, 0.0, -f.seite)
	return lokal.dot(zur_zarge + zur_faltseite)


## Freie Aufschlagseiten einer Tür als [kleinster, größter] Winkel. Erst bei der ersten
## Bedienung geprüft, dann steht die Kollision sicher.
func _bereich(f: Dictionary) -> Array:
	if not f.has("bereich"):
		var grenze := deg_to_rad(oeffnung)
		if nur_nach.has(f.fenster):
			var eltern := (f.mesh as Node3D).get_parent() as Node3D
			var offen: Vector3 = eltern.basis * (Basis(Vector3.UP, f.zu + PI * 0.5) * f.arm)
			f["bereich"] = [0.0, grenze] if offen.dot(nur_nach[f.fenster]) > 0.0 else [-grenze, 0.0]
			return f.bereich
		var unten := -grenze if _frei(f, -1.0) else 0.0
		var oben := grenze if _frei(f, 1.0) else 0.0
		# Rundum verbaut: lieber beide Seiten erlauben als gar nicht öffnen
		f["bereich"] = [-grenze, grenze] if unten == oben else [unten, oben]
	return f.bereich


## Passt das Blatt auf dieser Seite an Wänden und Treppen vorbei?
func _frei(f: Dictionary, seite: float) -> bool:
	var mesh: MeshInstance3D = f.mesh
	var box := mesh.mesh.get_aabb()
	var eltern := mesh.get_parent() as Node3D
	# Das bandnahe Stück bleibt außen vor, dort berührt das Blatt immer die Laibung
	var rand := 0.15
	var form := BoxShape3D.new()
	var arm: Vector3 = f.arm
	form.size = Vector3(arm.length() - rand, box.size.y - 0.4, 0.02)
	var mitte := Vector3(rand + form.size.x * 0.5, box.get_center().y, 0.0)
	var achse := atan2(-arm.z, arm.x)
	var abfrage := PhysicsShapeQueryParameters3D.new()
	abfrage.shape = form
	for grad in [30.0, 50.0, 70.0, 90.0]:
		var winkel: float = f.zu + achse + seite * deg_to_rad(minf(grad, oeffnung))
		abfrage.transform = eltern.global_transform * Transform3D(Basis(Vector3.UP, winkel), mesh.position) \
				* Transform3D(Basis.IDENTITY, mitte)
		for treffer in mesh.get_world_3d().direct_space_state.intersect_shape(abfrage):
			if treffer.collider is StaticBody3D:
				return false
	return true


## Größter Winkel, bei dem der Fensterflügel noch an Laibung und Wand vorbeikommt. Erst bei
## der ersten Bedienung abgetastet, dann steht die Kollision sicher.
func _anschlag(f: Dictionary) -> float:
	if f.has("anschlag"):
		return f.anschlag
	var mesh: MeshInstance3D = f.mesh
	var box := mesh.mesh.get_aabb()
	var eltern := mesh.get_parent() as Node3D
	var richtung := 1.0 if f.links else -1.0
	var rand := 0.08     # am Band berührt der Flügel immer den Rahmen
	var form := BoxShape3D.new()
	form.size = Vector3(box.size.x - rand, box.size.y - 0.3, 0.05)
	var mitte := Vector3(richtung * (rand + form.size.x * 0.5), box.get_center().y, box.get_center().z)
	var abfrage := PhysicsShapeQueryParameters3D.new()
	abfrage.shape = form
	var frei := fensteroeffnung
	for grad in range(20, int(fensteroeffnung) + 1, 2):
		abfrage.transform = eltern.global_transform \
				* Transform3D(Basis(Vector3.UP, f.zu + richtung * deg_to_rad(grad)), mesh.position) \
				* Transform3D(Basis.IDENTITY, mitte)
		if mesh.get_world_3d().direct_space_state.intersect_shape(abfrage).any(
				# Die unsichtbare Absturzsicherung vor den OG-Fenstern ist keine Wand
				func(t): return t.collider is StaticBody3D and not String(t.collider.name).begins_with("K_Absturz")):
			frei = grad - 2
			break
	# Schon am Anfang verbaut: Kollisionsmodell ungenau, dann wie früher bis 90 Grad
	f["anschlag"] = deg_to_rad(frei if frei >= 30.0 else 90.0)
	return f.anschlag


## Zielwinkel einer Tür: auf der Seite, die der Person abgewandt ist, sofern dort Platz ist.
func _tuerwinkel(f: Dictionary) -> float:
	var bereich := _bereich(f)
	var seite := 1.0
	var kamera := get_viewport().get_camera_3d()
	if kamera:
		var mesh: MeshInstance3D = f.mesh
		# Positiver Winkel schwenkt die freie Kante Richtung UP x Arm
		var schwenk := Vector3.UP.cross(Basis(Vector3.UP, f.zu) * (f.arm as Vector3))
		var person: Vector3 = (mesh.get_parent() as Node3D).to_local(kamera.global_position) - mesh.position
		seite = -1.0 if person.dot(schwenk) > 0.0 else 1.0
	var wunsch: float = bereich[1] if seite > 0.0 else bereich[0]
	if wunsch == 0.0:
		wunsch = bereich[0] if seite > 0.0 else bereich[1]
	return wunsch


## Mitte des Fenstergriffs im Mesh, INF = Flügel ohne Griff.
func _finde_griff(mesh: MeshInstance3D) -> Vector3:
	for i in mesh.mesh.get_surface_count():
		var material := mesh.mesh.surface_get_material(i)
		if material == null or not _ist_griff(material.resource_name):
			continue
		var punkte: PackedVector3Array = mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		var box := AABB(punkte[0], Vector3.ZERO)
		for punkt in punkte:
			box = box.expand(punkt)
		return box.get_center()
	return Vector3.INF


## Materialname des Griffs; Edelstahl sind die Modelle vor dem Bake vom 26.12.
func _ist_griff(material: String) -> bool:
	return material.begins_with("D29_Griff") or "stainless" in material or "Edelstahl" in material


## Je Seite des Blatts ein Kasten um die Griffteile (im Mesh), damit man Stangengriff und
## Drücker dort fassen kann, wo sie sind.
func _griffkaesten(mesh: MeshInstance3D) -> Array[AABB]:
	var seiten := {}
	var mitte := mesh.mesh.get_aabb().get_center()
	for i in mesh.mesh.get_surface_count():
		var material := mesh.mesh.surface_get_material(i)
		if material and _ist_griff(material.resource_name):
			mitte = _blattmitte(mesh, i)
			for punkt: Vector3 in mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				var seite := punkt.z > mitte.z
				seiten[seite] = (seiten[seite] as AABB).expand(punkt) if seiten.has(seite) \
						else AABB(punkt, Vector3.ZERO)
	var kaesten: Array[AABB] = []
	kaesten.assign(seiten.values())
	return kaesten


## Mitte des Blatts ohne die Griffe.
func _blattmitte(mesh: MeshInstance3D, griff_flaeche: int) -> Vector3:
	for i in mesh.mesh.get_surface_count():
		if i != griff_flaeche:
			var punkte: PackedVector3Array = mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			var box := AABB(punkte[0], Vector3.ZERO)
			for punkt in punkte:
				box = box.expand(punkt)
			return box.get_center()
	return mesh.mesh.get_aabb().get_center()


## Stulp: zwei Flügel ohne Pfosten dazwischen, nur einer hat einen Griff.
func _finde_paare() -> void:
	for i in _fluegel.size():
		for j in _fluegel.size():
			var a := _fluegel[i]
			var b := _fluegel[j]
			if a.fenster != b.fenster or a.mesh.get_parent() != b.mesh.get_parent():
				continue
			if b.feld != a.feld + 1 or not a.links or b.links or a.griff == b.griff:
				continue
			var abstand: float = a.mesh.position.distance_to(b.mesh.position)
			if absf(abstand - a.breite - b.breite) < 0.25:
				a.partner = j
				b.partner = i


func schalte(index: int) -> void:
	var f := _fluegel[index]
	f.erase("tempo")
	var auf: bool = absf(f.ziel) < 0.02
	if f.tuer:
		f.ziel = _tuerwinkel(f) if auf else 0.0
	else:
		_setze(f, auf)


# ---------------------------------------------------------------------------
# Aufschieben (einfacher Modus)
# ---------------------------------------------------------------------------

## Öffnet geschlossene Zimmertüren und die Haustür, die beim Gehen im Weg sind.
## person = Kopfposition, boden = Höhe der Füße, richtung = Gehrichtung.
func schiebe_auf(person: Vector3, boden: float, richtung: Vector3) -> void:
	var vor := Vector2(richtung.x, richtung.z).normalized() * vorlauf
	var quer := vor.orthogonal().normalized() * 0.2     # Schulterbreite
	var hier := Vector2(person.x, person.z)
	for i in _fluegel.size():
		var f := _fluegel[i]
		if not (f.tuer or f.fenster == "EG_Haustuer") or absf(f.ziel) > 0.02:
			continue
		var mesh: MeshInstance3D = f.mesh
		if absf(mesh.global_position.y - boden) > 1.0:
			continue
		# das geschlossene Blatt als Strecke vom Band zur freien Kante
		var arm: Vector3 = f.arm if f.tuer else Vector3(mesh.mesh.get_aabb().get_center().x * 2.0, 0.0, 0.0)
		var ende: Vector3 = mesh.global_position \
				+ (mesh.get_parent() as Node3D).global_basis * (Basis(Vector3.UP, f.zu) * arm)
		var band := Vector2(mesh.global_position.x, mesh.global_position.z)
		for versatz: Vector2 in [Vector2.ZERO, quer, -quer]:
			if Geometry2D.segment_intersects_segment(hier + versatz, hier + versatz + vor,
					band, Vector2(ende.x, ende.z)) != null:
				_schiebe(i)
				if f.partner >= 0:
					_schiebe(f.partner)
				break
	for i in _falt.size():
		var f := _falt[i]
		var a: MeshInstance3D = f.a
		if f.ziel > 0.02 or absf(a.global_position.y - boden) > 1.0:
			continue
		var breite: float = a.mesh.get_aabb().size.x + f.b.mesh.get_aabb().size.x
		var ende: Vector3 = a.global_position + a.global_basis.x.normalized() * breite
		var band := Vector2(a.global_position.x, a.global_position.z)
		for versatz: Vector2 in [Vector2.ZERO, quer, -quer]:
			if Geometry2D.segment_intersects_segment(hier + versatz, hier + versatz + vor,
					band, Vector2(ende.x, ende.z)) != null:
				schalte_falt(i)
				f["tempo"] = schiebe_tempo
				break


func _schiebe(index: int) -> void:
	if absf(_fluegel[index].ziel) < 0.02:
		schalte(index)
		_fluegel[index]["tempo"] = schiebe_tempo


# ---------------------------------------------------------------------------
# Greifen (VR)
# ---------------------------------------------------------------------------

## Griff bzw. freie Kante in Reichweite der Hand? Liefert den Zustand fürs Ziehen, sonst {}.
func greife(hand: Vector3) -> Dictionary:
	var naechster := -1
	var abstand := reichweite
	for i in _fluegel.size():
		var f := _fluegel[i]
		var punkt := _greifpunkt(f, hand)
		if not punkt.is_finite():
			continue
		var d := hand.distance_to(punkt)
		if d < abstand:
			abstand = d
			naechster = i
	# Schiebetüren: Abstand zum Blatt selbst, nicht zu einem einzelnen Punkt
	var schieber := -1
	for i in _schieber.size():
		var mesh: MeshInstance3D = _schieber[i].mesh
		var box := mesh.mesh.get_aabb()
		var d := hand.distance_to(mesh.to_global(mesh.to_local(hand).clamp(box.position, box.end)))
		if d < abstand:
			abstand = d
			schieber = i
	var falt := -1
	for i in _falt.size():
		var d := hand.distance_to((_falt[i].b as Node3D).to_global(_falt[i].griffpunkt))
		if d < abstand:
			abstand = d
			falt = i
	if falt >= 0:
		return {"falt": falt, "weg": _faltzug(_falt[falt], hand), "stand": _falt[falt].stand}
	if schieber >= 0:
		var s := _schieber[schieber]
		return {"schieber": schieber, "weg": _schiebeweg(s, hand), "stand": s.stand}
	if naechster < 0:
		return {}
	var f := _fluegel[naechster]
	return {"index": naechster, "winkel": _handwinkel(f, hand), "weg": 0.0, "stand": f.stand}


## Wo die Hand diesen Flügel fassen kann (Weltkoordinaten), INF = gerade nicht.
func _greifpunkt(f: Dictionary, hand: Vector3) -> Vector3:
	var mesh: MeshInstance3D = f.mesh
	if f.griff:
		# Fenster und Haustür: nächste Stelle am Griff; Zimmertüren: der Griffpunkt
		var bester: Vector3 = mesh.to_global(f.griffpunkt)
		var lokal := mesh.to_local(hand)
		for kasten: AABB in f.get("griffe", []):
			var punkt := mesh.to_global(lokal.clamp(kasten.position, kasten.end))
			if hand.distance_to(punkt) < hand.distance_to(bester):
				bester = punkt
		return bester
	# Ohne Griff: freie Kante über die ganze Höhe. Geschlossen neben einem geschlossenen
	# Nachbarn nicht, sonst käme sie dessen Griff in die Quere.
	if f.partner >= 0 and absf(f.stand) < 0.02 and absf(_fluegel[f.partner].stand) < 0.02:
		return Vector3.INF
	var box := mesh.mesh.get_aabb()
	var punkt := box.get_center()
	if f.tuer:
		var arm: Vector3 = f.arm
		punkt = Vector3(arm.x, punkt.y, arm.z)
	else:
		punkt.x = box.end.x if f.links else box.position.x
	punkt.y = clampf(mesh.to_local(hand).y, box.position.y, box.end.y)
	return mesh.to_global(punkt)


## Flügel folgt der Drehung der Hand um das Band, relativ zum Zupacken (kein Sprung).
func ziehe(griff: Dictionary, hand: Vector3) -> void:
	if griff.has("falt"):
		var t := _falt[griff.falt]
		var grenze_falt := deg_to_rad(faltwinkel)
		_stelle_falt(t, clampf(griff.stand + (_faltzug(t, hand) - griff.weg) / faltweg * grenze_falt,
				0.0, grenze_falt))
		t.ziel = t.stand
		return
	if griff.has("schieber"):
		var s := _schieber[griff.schieber]
		s.stand = griff.stand + _schiebeweg(s, hand) - griff.weg
		s.mesh.position = s.start + s.achse * s.stand
		return
	var f := _fluegel[griff.index]
	var grenze := 0.0 if f.tuer else _anschlag(f) * (1.0 if f.links else -1.0)
	var bereich: Array = _bereich(f) if f.tuer else [minf(0.0, grenze), maxf(0.0, grenze)]
	# Schrittweise aufsummieren: bei 180 Grad würde der Winkel seit dem Zupacken umspringen
	var winkel := _handwinkel(f, hand)
	griff.weg += angle_difference(griff.winkel, winkel)
	griff.winkel = winkel
	var stand: float = clampf(griff.stand + griff.weg, bereich[0], bereich[1])
	_stelle(f, stand)


## Lage der Hand entlang der Schieberichtung.
func _schiebeweg(s: Dictionary, hand: Vector3) -> float:
	return (s.mesh.get_parent() as Node3D).to_local(hand).dot(s.achse)


func _handwinkel(f: Dictionary, hand: Vector3) -> float:
	var mesh: MeshInstance3D = f.mesh
	var lokal: Vector3 = (mesh.get_parent() as Node3D).to_local(hand) - mesh.position
	return atan2(-lokal.z, lokal.x)


func _stelle(f: Dictionary, stand: float) -> void:
	f.erase("tempo")
	f.stand = stand
	f.ziel = stand
	f.mesh.rotation.y = f.zu + stand


func _setze(f: Dictionary, auf: bool) -> void:
	var richtung := 1.0 if f.links else -1.0
	f.ziel = richtung * _anschlag(f) if auf else 0.0


func _process(delta: float) -> void:
	for f in _fluegel:
		if f.stand == f.ziel:
			continue
		f.stand = move_toward(f.stand, f.ziel, deg_to_rad(f.get("tempo", tempo)) * delta)
		f.mesh.rotation.y = f.zu + f.stand
	for f in _falt:
		if f.stand != f.ziel:
			_stelle_falt(f, move_toward(f.stand, f.ziel, deg_to_rad(f.get("tempo", tempo)) * delta))


# ---------------------------------------------------------------------------
# Fernbedienung (grusel/grusel.gd)
# ---------------------------------------------------------------------------

## Zimmertüren: Index, Mitte und Richtung Band -> freie Kante (Welt), geschlossen?
func tueren() -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	for i in _fluegel.size():
		var f := _fluegel[i]
		if not f.tuer:
			continue
		var mesh: MeshInstance3D = f.mesh
		var arm: Vector3 = (mesh.get_parent() as Node3D).global_basis \
				* (Basis(Vector3.UP, f.zu) * (f.arm as Vector3))
		liste.append({"index": i, "mitte": mesh.global_position + arm * 0.5, "arm": arm.normalized(),
				"zu": absf(f.stand) < 0.02 and absf(f.ziel) < 0.02})
	return liste


## Tür öffnen (weg von der Person) oder schließen, mit eigenem Tempo in Grad pro Sekunde.
func fahre_tuer(index: int, auf: bool, grad_pro_sekunde: float) -> void:
	_fluegel[index].ziel = _tuerwinkel(_fluegel[index]) if auf else 0.0
	_fluegel[index]["tempo"] = grad_pro_sekunde


## Stellung aller Flügel merken bzw. wiederherstellen.
func zustand() -> Array:
	return (_fluegel + _falt).map(func(f): return f.stand)


func stelle_zurueck(staende: Array) -> void:
	var alle := _fluegel + _falt
	for i in mini(staende.size(), alle.size()):
		if i < _fluegel.size():
			_stelle(alle[i], staende[i])
		else:
			alle[i].ziel = staende[i]
			_stelle_falt(alle[i], staende[i])
