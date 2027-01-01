## Erzeugt aus den beiden a24-Szenen die kleinen Modelle für den Handy-Viewer:
## viewer/haus.dat und viewer/haus_variante.dat (gzip).
## Nach jedem neuen Bake vor dem APK-Export laufen lassen:
##   godot --headless --path . -s tools/viewer_modell.gd
##
## Inhalt: u32 Länge des JSON-Kopfs, JSON (Bilder, Teile, Raffstores), dann die Binärdaten.
## Flächen gleichen Materials werden zusammengefasst; Ecke = x, y, z, u, v (float32).
## Bewegliche Teile (Flügel, Türen, Schiebetüren samt Griffen) bleiben unter dem Namen ihres
## Blatts getrennt ("knoten"), passend zu drehfenster.gd, viewer_stand().
extends SceneTree

const KANTE := 512

var _daten := PackedByteArray()
var _bilder: Array = []
var _bild_nr := {}


func _init() -> void:
	_erzeuge("res://scenes/environment/a24_foto.tscn", "haus", "res://assets/Exportfoto/raffstores.json")
	_erzeuge("res://scenes/environment/a24_foto_variante.tscn", "haus_variante",
			"res://assets/Exportfoto_variante/raffstores.json")
	quit()


func _erzeuge(pfad_szene: String, name: String, raffstores: String) -> void:
	_daten = PackedByteArray()
	_bilder = []
	_bild_nr = {}
	var szene: Node3D = load(pfad_szene).instantiate()
	var gruppen := {}
	for mesh: MeshInstance3D in szene.get_node("Modell").find_children("*", "MeshInstance3D", true, false):
		# nicht in den Baum gehängt (sonst laufen die Skripte), Lage selbst aufmultiplizieren
		var lage := mesh.transform
		var sichtbar := mesh.visible
		var eltern := mesh.get_parent()
		while eltern is Node3D:
			lage = (eltern as Node3D).transform * lage
			sichtbar = sichtbar and (eltern as Node3D).visible
			eltern = eltern.get_parent()
		if not sichtbar:
			continue
		for i in mesh.mesh.get_surface_count():
			_sammle(gruppen, mesh.mesh.surface_get_arrays(i), mesh.get_active_material(i), lage, _knoten(mesh))

	var teile: Array = []
	for g: Dictionary in gruppen.values():
		var ecken: PackedFloat32Array = g.ecken
		var index: PackedInt32Array = g.index
		teile.append({
			"bild": g.bild, "farbe": g.farbe, "knoten": g.knoten,
			"ecken": [_daten.size(), ecken.size() / 5],
			"index": [_daten.size() + ecken.size() * 4, index.size()],
		})
		_daten.append_array(ecken.to_byte_array())
		_daten.append_array(index.to_byte_array())

	var kopf := JSON.stringify({"bilder": _bilder, "teile": teile,
			"raffstores": _raffstores(raffstores)}).to_utf8_buffer()
	while (4 + kopf.size()) % 4 != 0:
		kopf.append(32)
	var alles := PackedByteArray()
	alles.resize(4)
	alles.encode_u32(0, kopf.size())
	alles.append_array(kopf)
	alles.append_array(_daten)
	var ziel := "res://viewer/%s.dat" % name
	var datei := FileAccess.open(ziel, FileAccess.WRITE)
	datei.store_buffer(alles.compress(FileAccess.COMPRESSION_GZIP))
	datei.close()
	print("Viewer-Modell %s: %d Teile, %d Bilder, %.1f MB entpackt, %.1f MB gepackt" % [name, teile.size(),
			_bilder.size(), alles.size() / 1e6, FileAccess.get_file_as_bytes(ziel).size() / 1e6])
	szene.free()


## Name des Blatts, mit dem sich dieses Mesh bewegt, "" = steht fest.
func _knoten(mesh: MeshInstance3D) -> String:
	var n := String(mesh.name)
	if "_Flügel_" in n or n.begins_with("Schiebet") or "_Blatt" in n and ("_Tür_" in n or "_Falttür_" in n):
		return n
	if "_Griff" in n and ("_Tür_" in n or "_Falttür_" in n):
		var stamm := n.get_slice("_Griff", 0)
		var flagge := n.get_slice("_Griff", 1).left(2)
		var blatt := stamm + "_Blatt" + (flagge if flagge in ["_A", "_B"] else "")
		if "_Falttür_" in n:
			blatt = stamm + "_Blatt_B"
		for nachbar in mesh.get_parent().get_children():
			if String(nachbar.name).begins_with(blatt):
				return String(nachbar.name)
	return ""


## Lage und Maße der Raffstores, wie raffstore.gd sie baut.
## (raffstore.gd lässt sich mit -s nicht laden, deshalb direkt aus der JSON)
func _raffstores(pfad: String) -> Array:
	var liste: Array = []
	for e: Dictionary in (load(pfad) as JSON).data:
		liste.append({"p": e.position, "yaw": e.yaw, "b": e.width, "h": e.height, "s": e.slat_w,
				"z": e.depth - e.slat_w * 0.5 - 0.041})
	return liste


func _sammle(gruppen: Dictionary, a: Array, material: Material, lage: Transform3D, knoten: String) -> void:
	var bild := -1
	var farbe := [0.8, 0.8, 0.8, 1.0]
	var m := material as BaseMaterial3D
	if m:
		var c := m.albedo_color.linear_to_srgb() if m.albedo_texture == null else m.albedo_color
		var alpha := m.albedo_color.a if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else 1.0
		farbe = [snappedf(c.r, 0.001), snappedf(c.g, 0.001), snappedf(c.b, 0.001), snappedf(alpha, 0.001)]
		var textur := m.albedo_texture if m.albedo_texture else m.emission_texture
		if textur:
			bild = _bild(textur)

	var schluessel := "%s %d %s" % [knoten, bild, farbe]
	if not gruppen.has(schluessel):
		gruppen[schluessel] = {"bild": bild, "farbe": farbe, "knoten": knoten, "ecken": PackedFloat32Array(), "index": PackedInt32Array()}
	var g: Dictionary = gruppen[schluessel]
	var punkte: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv = a[Mesh.ARRAY_TEX_UV]
	var start: int = g.ecken.size() / 5
	for i in punkte.size():
		var p := lage * punkte[i]
		var t: Vector2 = uv[i] if uv else Vector2.ZERO
		g.ecken.append_array([p.x, p.y, p.z, t.x, t.y])
	var index = a[Mesh.ARRAY_INDEX]
	if index:
		for i in index:
			g.index.append(start + i)
	else:
		for i in punkte.size():
			g.index.append(start + i)


func _bild(textur: Texture2D) -> int:
	var pfad := textur.resource_path
	if _bild_nr.has(pfad):
		return _bild_nr[pfad]
	var bild: Image
	if FileAccess.file_exists(pfad) and pfad.get_extension() in ["jpg", "jpeg", "png"]:
		bild = Image.load_from_file(ProjectSettings.globalize_path(pfad))
	else:
		bild = textur.get_image()
		if bild and bild.is_compressed():
			bild.decompress()
	if bild == null:
		_bild_nr[pfad] = -1
		return -1
	var faktor := float(KANTE) / maxi(bild.get_width(), bild.get_height())
	if faktor < 1.0:
		bild.resize(maxi(1, int(bild.get_width() * faktor)), maxi(1, int(bild.get_height() * faktor)),
				Image.INTERPOLATE_LANCZOS)
	var durchsichtig := bild.detect_alpha() != Image.ALPHA_NONE
	var bytes := bild.save_png_to_buffer() if durchsichtig else bild.save_jpg_to_buffer(0.82)
	_bild_nr[pfad] = _bilder.size()
	_bilder.append({"ab": _daten.size(), "laenge": bytes.size(), "typ": "image/png" if durchsichtig else "image/jpeg"})
	_daten.append_array(bytes)
	# die Zahlen dahinter müssen auf 4 Byte liegen
	while _daten.size() % 4 != 0:
		_daten.append(0)
	return _bild_nr[pfad]
