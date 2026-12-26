shader_type spatial;
render_mode cull_disabled;
// Two paintings of her face: at rest, and stretched by the scream. lady_face.gd fades between them.
uniform sampler2D calm : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D screaming : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic;
instance uniform float scream : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	ALBEDO = mix(texture(calm, UV).rgb, texture(screaming, UV).rgb, scream);
	NORMAL_MAP = texture(bumps, UV).rgb;
	NORMAL_MAP_DEPTH = 0.5;
	ROUGHNESS = 0.52;
	SPECULAR = 0.35;
}
