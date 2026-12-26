// Gebackenes Bild auf dem zweiten UV-Satz (siehe scripts/bake_uv2.gd).
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	ALBEDO = texture(atlas, UV2).rgb;
}
