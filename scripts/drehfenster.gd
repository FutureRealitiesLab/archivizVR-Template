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
## weg), aber nie in eine Wand.
##
## Haustür: "_HT_..Door.." ist ein einziges Mesh. Beim Start wird es in Zarge (größtes Teil,
## bleibt stehen) und Blatt mit Griffen und Bändern (dreht) zerlegt. Sie geht nach innen und außen
## auf. Die Bandseite liegt gegenüber vom Griff, ein gespiegelter Einbau wird also erkannt.
extends Node

const MAUS_LAYER: int = 16       # nur für die Maus, der VR-Zielstrahl sieht ihn nicht

@export var modell: NodePath = ^"../Modell"
@export var oeffnung: float = 90.0     # Türen, Grad
@export var fensteroeffnung: float = 180.0   # Fensterflügel, Grad nach innen
@export var tempo: float = 70.0        # Grad pro Sekunde
@export var reichweite: float = 0.25   # Abstand Hand - Fenstergriff zum Zupacken (m)

var _fluegel: Array[Dictionary] = []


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
	for mesh: MeshInstance3D in wurzel.find_children("_HT_*Door*", "MeshInstance3D", true, false):
		_erfasse_haustuer(mesh)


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
	}
	_fluegel.append(fluegel)
	_bediene_per_maus(mesh, box)


func _bediene_per_maus(mesh: MeshInstance3D, box: AABB) -> void:
	var area := Area3D.new()
	area.collision_layer = MAUS_LAYER
	area.collision_mask = 0
	area.set_meta("maus", schalte.bind(_fluegel.size() - 1))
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


func _erfasse_haustuer(mesh: MeshInstance3D) -> void:
	var daten := mesh.mesh.surface_get_arrays(0)
	var teile := _zusammenhaengend(daten)
	if teile.size() < 2:
		push_warning("Drehfenster: Haustür ist nicht in Teile zerlegbar.")
		return
	# Zarge = größte Ansicht, Blatt = zweitgrößte
	var ansicht := func(b: AABB) -> float: return b.size.y * maxf(b.size.x, b.size.z)
	teile.sort_custom(func(a, b): return ansicht.call(a.box) > ansicht.call(b.box))
	var zarge: AABB = teile[0].box
	var blatt: AABB = teile[1].box
	# Achsen im Mesh: quer = Türbreite, tief = durch die Wand
	var quer := 2 if zarge.size.z >= zarge.size.x else 0
	var tief := 2 - quer
	# Griffe ragen deutlich über das Blatt hinaus; an ihrem Ende sitzt das Schloss
	var griff := AABB()
	for t in teile.slice(2):
		var b: AABB = t.box
		if b.end[tief] > blatt.end[tief] + 0.03 or b.position[tief] < blatt.position[tief] - 0.03:
			griff = b if griff.size == Vector3.ZERO else griff.merge(b)
	if griff.size == Vector3.ZERO:
		push_warning("Drehfenster: Haustür ohne erkennbaren Griff.")
		return
	var band_bei_min := griff.get_center()[quer] > blatt.get_center()[quer]
	# Drehachse mitten im Blatt, so schwenkt es nach beiden Seiten gleich sauber aus der Zarge
	var band := Vector3.ZERO
	band[tief] = blatt.get_center()[tief]
	band[quer] = blatt.position[quer] if band_bei_min else blatt.end[quer]

	var fluegelmesh := MeshInstance3D.new()
	fluegelmesh.name = "Haustuer_Blatt"
	var dreiecke := PackedInt32Array()
	for t in teile.slice(1):
		dreiecke.append_array(t.dreiecke)
	fluegelmesh.mesh = _teilmesh(mesh, daten, dreiecke, band)
	mesh.mesh = _teilmesh(mesh, daten, teile[0].dreiecke, Vector3.ZERO)
	mesh.add_child(fluegelmesh)
	fluegelmesh.position = band

	var arm := Vector3.ZERO
	arm[quer] = blatt.size[quer] if band_bei_min else -blatt.size[quer]
	var grenze := deg_to_rad(oeffnung)
	_fluegel.append({
		"mesh": fluegelmesh, "fenster": "Haustuer", "feld": 0, "links": true, "arm": arm,
		"zu": 0.0, "stand": 0.0, "ziel": 0.0, "griff": true,
		"griffpunkt": griff.get_center() - band, "partner": -1, "tuer": true,
		"bereich": [-grenze, grenze],
	})
	_bediene_per_maus(fluegelmesh, fluegelmesh.mesh.get_aabb())


## Zerlegt eine Fläche in ihre nicht verbundenen Teile: [{box, dreiecke}].
func _zusammenhaengend(daten: Array) -> Array:
	var punkte: PackedVector3Array = daten[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = daten[Mesh.ARRAY_INDEX]
	var eltern := range(punkte.size())
	var wurzel_von := func(i: int) -> int:
		while eltern[i] != i:
			eltern[i] = eltern[eltern[i]]
			i = eltern[i]
		return i
	# Doppelte Ecken (Kanten, UV-Nähte) zählen als verbunden
	var am_ort := {}
	for i in punkte.size():
		var ort := punkte[i].snappedf(0.0005)
		if am_ort.has(ort):
			eltern[wurzel_von.call(i)] = wurzel_von.call(am_ort[ort])
		else:
			am_ort[ort] = i
	for t in range(0, index.size(), 3):
		eltern[wurzel_von.call(index[t + 1])] = wurzel_von.call(index[t])
		eltern[wurzel_von.call(index[t + 2])] = wurzel_von.call(index[t])
	var teile := {}
	for t in range(0, index.size(), 3):
		var w: int = wurzel_von.call(index[t])
		if not teile.has(w):
			teile[w] = {"box": AABB(punkte[index[t]], Vector3.ZERO), "dreiecke": PackedInt32Array()}
		for k in 3:
			teile[w].box = teile[w].box.expand(punkte[index[t + k]])
			teile[w].dreiecke.append(index[t + k])
	return teile.values()


## Neues Mesh aus den angegebenen Dreiecken, um "ursprung" verschoben.
func _teilmesh(quelle: MeshInstance3D, daten: Array, dreiecke: PackedInt32Array, ursprung: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normalen: PackedVector3Array = daten[Mesh.ARRAY_NORMAL]
	var uv = daten[Mesh.ARRAY_TEX_UV]
	for i in dreiecke:
		st.set_normal(normalen[i])
		if uv:
			st.set_uv(uv[i])
		st.add_vertex((daten[Mesh.ARRAY_VERTEX][i] as Vector3) - ursprung)
	st.index()
	if uv:
		st.generate_tangents()
	var neu := st.commit()
	neu.surface_set_material(0, quelle.mesh.surface_get_material(0))
	return neu


## Freie Aufschlagseiten einer Tür als [kleinster, größter] Winkel. Erst bei der ersten
## Bedienung geprüft, dann steht die Kollision sicher.
func _bereich(f: Dictionary) -> Array:
	if not f.has("bereich"):
		var grenze := deg_to_rad(oeffnung)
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
				func(t): return t.collider is StaticBody3D):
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
	var auf: bool = absf(f.ziel) < 0.02
	if f.tuer:
		f.ziel = _tuerwinkel(f) if auf else 0.0
	else:
		_setze(f, auf)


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
	if naechster < 0:
		return {}
	var f := _fluegel[naechster]
	return {"index": naechster, "winkel": _handwinkel(f, hand), "weg": 0.0, "stand": f.stand}


## Wo die Hand diesen Flügel fassen kann (Weltkoordinaten), INF = gerade nicht.
func _greifpunkt(f: Dictionary, hand: Vector3) -> Vector3:
	var mesh: MeshInstance3D = f.mesh
	if f.griff:
		return mesh.to_global(f.griffpunkt)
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
	var f := _fluegel[griff.index]
	var grenze := 0.0 if f.tuer else _anschlag(f) * (1.0 if f.links else -1.0)
	var bereich: Array = _bereich(f) if f.tuer else [minf(0.0, grenze), maxf(0.0, grenze)]
	# Schrittweise aufsummieren: bei 180 Grad würde der Winkel seit dem Zupacken umspringen
	var winkel := _handwinkel(f, hand)
	griff.weg += angle_difference(griff.winkel, winkel)
	griff.winkel = winkel
	var stand: float = clampf(griff.stand + griff.weg, bereich[0], bereich[1])
	_stelle(f, stand)


func _handwinkel(f: Dictionary, hand: Vector3) -> float:
	var mesh: MeshInstance3D = f.mesh
	var lokal: Vector3 = (mesh.get_parent() as Node3D).to_local(hand) - mesh.position
	return atan2(-lokal.z, lokal.x)


func _stelle(f: Dictionary, stand: float) -> void:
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
		f.stand = move_toward(f.stand, f.ziel, deg_to_rad(tempo) * delta)
		f.mesh.rotation.y = f.zu + f.stand
