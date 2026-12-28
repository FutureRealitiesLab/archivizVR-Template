## Erzeugt aus a24 das kleine Modell für den Handy-Viewer: viewer/haus.dat (gzip).
## Nach jedem neuen Bake vor dem APK-Export laufen lassen:
##   godot --headless --path . -s tools/viewer_modell.gd
##
## Inhalt: u32 Länge des JSON-Kopfs, JSON (Bilder, Teile), dann die Binärdaten.
## Flächen gleichen Materials werden zusammengefasst; Ecke = x, y, z, u, v (float32).
extends SceneTree

const KANTE := 512

var _daten := PackedByteArray()
var _bilder: Array = []
var _bild_nr := {}


func _init() -> void:
	var szene: Node3D = load("res://scenes/environment/a24_foto.tscn").instantiate()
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
			_sammle(gruppen, mesh.mesh.surface_get_arrays(i), mesh.get_active_material(i), lage)

	var teile: Array = []
	for g: Dictionary in gruppen.values():
		var ecken: PackedFloat32Array = g.ecken
		var index: PackedInt32Array = g.index
		teile.append({
			"bild": g.bild, "farbe": g.farbe,
			"ecken": [_daten.size(), ecken.size() / 5],
			"index": [_daten.size() + ecken.size() * 4, index.size()],
		})
		_daten.append_array(ecken.to_byte_array())
		_daten.append_array(index.to_byte_array())

	var kopf := JSON.stringify({"bilder": _bilder, "teile": teile}).to_utf8_buffer()
	while (4 + kopf.size()) % 4 != 0:
		kopf.append(32)
	var alles := PackedByteArray()
	alles.resize(4)
	alles.encode_u32(0, kopf.size())
	alles.append_array(kopf)
	alles.append_array(_daten)
	var datei := FileAccess.open("res://viewer/haus.dat", FileAccess.WRITE)
	datei.store_buffer(alles.compress(FileAccess.COMPRESSION_GZIP))
	datei.close()
	print("Viewer-Modell: %d Teile, %d Bilder, %.1f MB entpackt, %.1f MB gepackt" % [teile.size(),
			_bilder.size(), alles.size() / 1e6, FileAccess.get_file_as_bytes("res://viewer/haus.dat").size() / 1e6])
	quit()


func _sammle(gruppen: Dictionary, a: Array, material: Material, lage: Transform3D) -> void:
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

	var schluessel := "%d %s" % [bild, farbe]
	if not gruppen.has(schluessel):
		gruppen[schluessel] = {"bild": bild, "farbe": farbe, "ecken": PackedFloat32Array(), "index": PackedInt32Array()}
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
