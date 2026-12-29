## Nacht: ersetzt zur Laufzeit die Materialien durch einen Shader, der die gebackene Textur
## abdunkelt und eine Taschenlampe dazurechnet.
##
## Nötig, weil das Licht in den Texturen steckt und die Materialien unbeleuchtet sind: Lampen
## auszuschalten oder ein SpotLight hätten keine Wirkung. Es braucht keine zweiten Texturen,
## aus() stellt den alten Zustand wieder her.
extends RefCounted

const NACHTHIMMEL := Color(0.006, 0.008, 0.018)

var _ersetzt: Array = []          # [Knoten, Fläche oder -1 für material_override, altes Material]
var _materialien := {}            # Originalmaterial -> ShaderMaterial
var _shader := {}                 # Variante -> Shader
var _env: Environment
var _alt := {}


func ein(welt: Node) -> void:
	for knoten in welt.find_children("*", "WorldEnvironment", true, false):
		_env = (knoten as WorldEnvironment).environment
		if _env:
			_alt = {"modus": _env.background_mode, "farbe": _env.background_color}
			_env.background_mode = Environment.BG_COLOR
			_env.background_color = NACHTHIMMEL
	ersetze(welt)


## Alles unterhalb von wurzel verdunkeln. Knoten mit Meta "leuchtet" bleiben, wie sie sind.
func ersetze(wurzel: Node) -> void:
	for mesh: MeshInstance3D in wurzel.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or mesh.has_meta("leuchtet"):
			continue
		# material_override geht allen Flächenmaterialien vor
		if mesh.material_override:
			_ersetzt.append([mesh, -1, mesh.material_override])
			mesh.material_override = _nacht_material(mesh.material_override)
			continue
		for i in mesh.mesh.get_surface_count():
			var neu := _nacht_material(mesh.get_active_material(i))
			_ersetzt.append([mesh, i, mesh.get_surface_override_material(i)])
			mesh.set_surface_override_material(i, neu)
	# Raffstore-Lamellen
	for viele: MultiMeshInstance3D in wurzel.find_children("*", "MultiMeshInstance3D", true, false):
		var mesh: Mesh = viele.multimesh.mesh
		var alt: Material = viele.material_override
		_ersetzt.append([viele, -1, alt])
		viele.material_override = _nacht_material(alt if alt else mesh.surface_get_material(0))


func aus() -> void:
	for e in _ersetzt:
		if not is_instance_valid(e[0]):
			continue
		if e[1] < 0:
			e[0].material_override = e[2]
		else:
			e[0].set_surface_override_material(e[1], e[2])
	_ersetzt.clear()
	_materialien.clear()
	if _env and not _alt.is_empty():
		_env.background_mode = _alt.modus
		_env.background_color = _alt.farbe
	_env = null
	_alt = {}


## hell = Restlicht (0..1), lampe = Stärke der Taschenlampe.
func setze(hell: float, lampe: float, ort: Vector3, richtung: Vector3) -> void:
	for material: ShaderMaterial in _materialien.values():
		material.set_shader_parameter("hell", hell)
		material.set_shader_parameter("lampe", lampe)
		material.set_shader_parameter("lampe_ort", ort)
		material.set_shader_parameter("lampe_richtung", richtung)


func _nacht_material(alt: Material) -> ShaderMaterial:
	if _materialien.has(alt):
		return _materialien[alt]
	var textur: Texture2D = null
	var farbe := Color(0.5, 0.5, 0.5)
	var uv2 := false
	var durchsichtig := false
	var schnitt := 0.0
	var seiten := BaseMaterial3D.CULL_DISABLED
	var skala := Vector3.ONE
	var versatz := Vector3.ZERO
	var eckfarben := false
	if alt is BaseMaterial3D:
		textur = alt.albedo_texture
		farbe = alt.albedo_color
		skala = alt.uv1_scale
		versatz = alt.uv1_offset
		seiten = alt.cull_mode
		eckfarben = alt.vertex_color_use_as_albedo
		if alt.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR \
				or alt.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
			schnitt = 0.5
		elif alt.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			durchsichtig = true
	elif alt is ShaderMaterial:
		var atlas: Variant = alt.get_shader_parameter("atlas")
		if atlas is Texture2D:           # bake_uv2.gdshader: Bild liegt auf UV2
			textur = atlas
			farbe = Color.WHITE
			uv2 = true
		elif alt.get_shader_parameter("farbe") is Color:
			farbe = alt.get_shader_parameter("farbe")

	var material := ShaderMaterial.new()
	material.shader = _variante(seiten, durchsichtig)
	material.set_shader_parameter("textur", textur)
	material.set_shader_parameter("farbe", farbe)
	material.set_shader_parameter("uv2", uv2)
	material.set_shader_parameter("uv_skala", Vector2(skala.x, skala.y))
	material.set_shader_parameter("uv_versatz", Vector2(versatz.x, versatz.y))
	material.set_shader_parameter("schnitt", schnitt)
	material.set_shader_parameter("eckfarben", eckfarben)
	_materialien[alt] = material
	return material


func _variante(seiten: int, durchsichtig: bool) -> Shader:
	var schluessel := "%d%s" % [seiten, durchsichtig]
	if not _shader.has(schluessel):
		var modus: String = "unshaded, " + ["cull_back", "cull_front", "cull_disabled"][seiten]
		if durchsichtig:
			modus += ", blend_mix, depth_draw_never"
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode %s;

uniform sampler2D textur : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec4 farbe : source_color = vec4(1.0);
uniform bool uv2 = false;
uniform vec2 uv_skala = vec2(1.0);
uniform vec2 uv_versatz = vec2(0.0);
uniform float schnitt = 0.0;
uniform bool eckfarben = false;
uniform float hell = 1.0;
uniform float lampe = 0.0;
uniform vec3 lampe_ort;
uniform vec3 lampe_richtung = vec3(0.0, 0.0, -1.0);

varying vec3 welt;
varying vec3 normale;

void vertex() {
	welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec4 c = texture(textur, uv2 ? UV2 : UV * uv_skala + uv_versatz) * farbe;
	if (eckfarben) c *= COLOR;
	vec3 weg = welt - lampe_ort;
	float abstand = max(length(weg), 0.001);
	vec3 r = weg / abstand;
	// Kegel mit hellem Kern und weichem Rand
	float winkel = dot(r, lampe_richtung);
	float kegel = smoothstep(0.84, 0.93, winkel) * 0.6 + smoothstep(0.93, 0.99, winkel) * 0.4;
	float reichweite = clamp(1.0 - abstand / 11.0, 0.0, 1.0);
	float schraeg = 0.45 + 0.55 * abs(dot(normalize(normale), r));
	float strahl = lampe * kegel * reichweite * schraeg * 1.6;
	ALBEDO = c.rgb * (hell * vec3(0.55, 0.65, 1.0) + strahl * vec3(1.0, 0.93, 0.8));
	%s
}
""" % [modus, "ALPHA = c.a;" if durchsichtig else "if (c.a < schnitt) discard;"]
		_shader[schluessel] = shader
	return _shader[schluessel]
