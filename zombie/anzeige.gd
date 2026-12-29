## Hängt an der Kamera: Farbschleier (Schaden, Schwarzbild) und Schrift in der Bildmitte.
extends Node3D

var _schleier: ShaderMaterial
var _flaeche: MeshInstance3D
var _text := Label3D.new()
var _farbe := Color(0, 0, 0, 0)
var _ziel := Color(0, 0, 0, 0)
var _tempo := 2.0
var _text_bis := 0.0
var _uhr := 0.0


func _ready() -> void:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, blend_mix;
uniform vec4 farbe : source_color;
void fragment() { ALBEDO = farbe.rgb; ALPHA = farbe.a; }
"""
	_schleier = ShaderMaterial.new()
	_schleier.shader = shader
	_schleier.render_priority = 100
	var quad := QuadMesh.new()
	quad.size = Vector2(4, 4)
	quad.material = _schleier
	_flaeche = MeshInstance3D.new()
	_flaeche.mesh = quad
	_flaeche.position.z = -0.3
	_flaeche.visible = false
	add_child(_flaeche)

	_text.position = Vector3(0, -0.05, -1.2)
	_text.font_size = 56
	_text.outline_size = 16
	_text.pixel_size = 0.001
	_text.no_depth_test = true
	_text.render_priority = 120
	_text.outline_render_priority = 119
	_text.visible = false
	add_child(_text)


func _process(delta: float) -> void:
	_uhr += delta
	_farbe.r = _ziel.r
	_farbe.g = _ziel.g
	_farbe.b = _ziel.b
	_farbe.a = move_toward(_farbe.a, _ziel.a, _tempo * delta)
	_flaeche.visible = _farbe.a > 0.0
	_schleier.set_shader_parameter("farbe", _farbe)
	if _uhr > _text_bis:
		_text.visible = false


## Kurz aufleuchten und abklingen.
func blitz(farbe: Color) -> void:
	_farbe = farbe
	_ziel = Color(farbe, 0.0)
	_tempo = 1.2


func blende(farbe: Color, tempo: float) -> void:
	_ziel = farbe
	_tempo = tempo


func schreibe(inhalt: String, sekunden: float) -> void:
	_text.text = inhalt
	_text.visible = true
	_text_bis = _uhr + sekunden
