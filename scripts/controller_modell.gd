## Pico-Controller in der Hand: Modell aus den WebXR Input Profiles (pico-4u, MIT), Tasten und
## Stick bewegen sich mit, Beschriftungen erscheinen, sobald man den Controller ansieht.
## Sitzt als Kind des XRController3D (Pose "grip").
extends Node3D

const SICHT_WINKEL := 25.0   # Grad neben der Blickmitte
const SICHT_ABSTAND := 0.9   # m
const FARBE := Color(0.95, 0.55, 0.1)

## Teil im Modell -> Eingabe. Jedes Teil hat <name>_value, _min und _max.
const TASTEN := {
	"xr_standard_trigger_pressed": "trigger",
	"xr_standard_squeeze_pressed": "grip",
	"xr_standard_thumbstick_pressed": "primary_click",
	"xr_standard_thumbstick_xaxis_pressed": "x",
	"xr_standard_thumbstick_yaxis_pressed": "y",
	"x_button_pressed": "ax_button",
	"y_button_pressed": "by_button",
	"a_button_pressed": "ax_button",
	"b_button_pressed": "by_button",
}

## Beschriftungen von oben nach unten: [Teil, alle Funktionen, einfacher Modus]; "" = keine
const TEXTE_LINKS := [
	["y_button_pressed", "Y: höher fliegen", ""],
	["x_button_pressed", "X: tiefer fliegen", ""],
	["xr_standard_thumbstick_pressed", "Stick: laufen\nKlick: Schwerkraft", ""],
	["xr_standard_trigger_pressed", "Trigger: Maßband / Raffstore", "Trigger: gehen / Schalter\nneigen: Tempo"],
	["xr_standard_squeeze_pressed", "Grip: greifen\nmit Stick: Messpunkt", "Grip: Fenster, Türen"],
]
const TEXTE_RECHTS := [
	["b_button_pressed", "B: vorige Szene", ""],
	["a_button_pressed", "A: nächste Szene\nhalten: einfacher Modus", "A halten: alle Funktionen"],
	["xr_standard_thumbstick_pressed", "Stick: drehen", ""],
	["xr_standard_trigger_pressed", "Trigger: Maßband / Raffstore", "Trigger: gehen / Schalter\nneigen: Tempo"],
	["xr_standard_squeeze_pressed", "Grip: greifen\nmit Stick: Messpunkt", "Grip: Fenster, Türen"],
]

@export var modell: PackedScene
@export var rechts := false

var _teile: Array[Dictionary] = []      # knoten, min, max, eingabe
var _tipps: Array[Dictionary] = []      # taste, text
var _linien := ImmediateMesh.new()
var _linien_knoten := MeshInstance3D.new()
var _folge: Array = []          # welcher Tipp steht an welcher Stelle


func _ready() -> void:
	var wurzel := modell.instantiate() as Node3D
	add_child(wurzel)
	_unbeleuchtet(wurzel)
	for teil: String in TASTEN:
		var knoten := wurzel.find_child(teil + "_value", true, false) as Node3D
		if knoten:
			_teile.append({
				"knoten": knoten, "eingabe": TASTEN[teil],
				"min": (wurzel.find_child(teil + "_min", true, false) as Node3D).transform,
				"max": (wurzel.find_child(teil + "_max", true, false) as Node3D).transform,
			})
	_baue_tipps(wurzel)
	if rechts:
		_klebe_adresse()


## Adresse des Handy-Viewers wie ein Aufkleber außen am Griff, immer sichtbar.
## Lage am Modell ausgemessen (die Griffflanke läuft leicht schräg).
func _klebe_adresse() -> void:
	var viewer := get_node_or_null("/root/ViewerServer")
	if viewer == null or viewer.adresse == "":
		return
	var schild := Label3D.new()
	schild.name = "Adresse"
	schild.text = viewer.adresse.trim_prefix("http://")
	schild.font_size = 32
	schild.outline_size = 0
	schild.pixel_size = 0.0002
	schild.modulate = Color(0.05, 0.05, 0.05)
	schild.double_sided = false
	schild.position = Vector3(0.0328, 0.003, 0.042)
	schild.rotation_degrees = Vector3(10.0, 82.6, 0.0)
	add_child(schild)


## In der Szene gibt es kein Licht: eigene einfache Schattierung aus der Blickrichtung.
func _unbeleuchtet(wurzel: Node) -> void:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded;
uniform sampler2D bild : source_color, filter_linear_mipmap;
void fragment() {
	float n = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = texture(bild, UV).rgb * (0.45 + 0.75 * n) + vec3(0.12 * pow(1.0 - n, 3.0));
}
"""
	for mesh: MeshInstance3D in wurzel.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mesh.mesh.get_surface_count():
			var alt := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if alt == null or alt.albedo_texture == null:
				continue
			var neu := ShaderMaterial.new()
			neu.shader = shader
			neu.set_shader_parameter("bild", alt.albedo_texture)
			mesh.set_surface_override_material(i, neu)


func _baue_tipps(wurzel: Node) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = FARBE
	mat.no_depth_test = true
	_linien_knoten.mesh = _linien
	_linien_knoten.material_override = mat
	_linien_knoten.top_level = true      # Linien direkt in Weltkoordinaten
	add_child(_linien_knoten)
	for eintrag: Array in (TEXTE_RECHTS if rechts else TEXTE_LINKS):
		# das Mesh der Taste hängt unter dem _value-Knoten
		var taste := wurzel.find_child(eintrag[0] + "_value", true, false) as Node3D
		if eintrag[0] == "xr_standard_thumbstick_pressed":
			taste = wurzel.find_child("*_joystick", true, false) as Node3D
		var meshes := taste.find_children("*", "MeshInstance3D", true, false) if taste else []
		if taste is MeshInstance3D:
			meshes = [taste]
		if meshes.is_empty():
			push_warning("Controller: Taste %s nicht gefunden." % eintrag[0])
			continue
		var text := Label3D.new()
		text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		text.no_depth_test = true
		text.top_level = true
		text.font_size = 40
		text.outline_size = 12
		text.pixel_size = 0.0003
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if rechts else HORIZONTAL_ALIGNMENT_RIGHT
		add_child(text)
		_tipps.append({"taste": meshes[0], "text": text, "alle": eintrag[1], "einfach": eintrag[2]})


func _process(_delta: float) -> void:
	var controller := get_parent() as XRController3D
	if controller == null:
		return
	for t in _teile:
		var wert := 0.0
		match t.eingabe:
			"trigger", "grip": wert = controller.get_float(t.eingabe)
			"x": wert = (controller.get_vector2("primary").x + 1.0) * 0.5
			"y": wert = (1.0 - controller.get_vector2("primary").y) * 0.5
			_: wert = 1.0 if controller.is_button_pressed(t.eingabe) else 0.0
		t.knoten.transform = (t.min as Transform3D).interpolate_with(t.max, clampf(wert, 0.0, 1.0))
	_zeige_tipps()


func _angesehen(kamera: Camera3D) -> bool:
	var hin := global_position - kamera.global_position
	return hin.length() < SICHT_ABSTAND \
			and (-kamera.global_basis.z).angle_to(hin) < deg_to_rad(SICHT_WINKEL)


## Die Texte stehen seitlich untereinander, aus Sicht der Kamera. Welcher Text wo steht,
## richtet sich danach, wo die Tasten gerade erscheinen: so kreuzen sich die Linien nicht.
func _zeige_tipps() -> void:
	var kamera := get_viewport().get_camera_3d()
	var sichtbar := kamera != null and visible and _angesehen(kamera)
	_linien.clear_surfaces()
	var gezeigt: Array[Dictionary] = []
	for tipp in _tipps:
		tipp.text.text = tipp.einfach if XRManager.einfach else tipp.alle
		tipp.text.visible = sichtbar and tipp.text.text != ""
		if tipp.text.visible:
			gezeigt.append(tipp)
	if gezeigt.is_empty():
		return
	var seite := kamera.global_basis.x * (1.0 if rechts else -1.0)
	var oben := kamera.global_basis.y
	var tasten: Array[Vector3] = []
	var stellen: Array[Vector3] = []
	for i in gezeigt.size():
		var taste: MeshInstance3D = gezeigt[i].taste
		tasten.append(taste.to_global(taste.mesh.get_aabb().get_center()))
		stellen.append(global_position + seite * 0.085 + oben * (0.06 - i * 0.03))
	_ordne(kamera, tasten, stellen)
	_linien.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in _folge.size():
		var nr: int = _folge[i]
		gezeigt[nr].text.global_position = stellen[i] + seite * 0.004
		_linien.surface_add_vertex(tasten[nr])
		_linien.surface_add_vertex(stellen[i])
	_linien.surface_end()


## Die Zuordnung mit der kleinsten Summe der Linienlängen im Bild ist immer kreuzungsfrei.
func _ordne(kamera: Camera3D, tasten: Array[Vector3], stellen: Array[Vector3]) -> void:
	var von := tasten.map(_im_bild.bind(kamera))
	var nach := stellen.map(_im_bild.bind(kamera))
	var beste := [INF, []]
	_probiere(von, nach, [], 0.0, beste)
	# nur wechseln, wenn es deutlich besser ist, sonst springen die Texte beim Wackeln
	if _folge.size() == von.size() and _laenge(von, nach, _folge) <= beste[0] * 1.03:
		return
	_folge = beste[1]


func _probiere(von: Array, nach: Array, folge: Array, summe: float, beste: Array) -> void:
	if summe >= beste[0]:
		return
	if folge.size() == von.size():
		beste[0] = summe
		beste[1] = folge.duplicate()
		return
	for i in von.size():
		if i in folge:
			continue
		var laenge: float = (von[i] as Vector2).distance_to(nach[folge.size()])
		folge.append(i)
		_probiere(von, nach, folge, summe + laenge, beste)
		folge.pop_back()


func _laenge(von: Array, nach: Array, folge: Array) -> float:
	var summe := 0.0
	for i in folge.size():
		summe += (von[folge[i]] as Vector2).distance_to(nach[i])
	return summe


func _im_bild(punkt: Vector3, kamera: Camera3D) -> Vector2:
	var p := kamera.to_local(punkt)
	return Vector2(p.x, p.y) / maxf(-p.z, 0.05)
