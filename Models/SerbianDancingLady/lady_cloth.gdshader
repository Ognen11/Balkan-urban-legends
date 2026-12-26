shader_type spatial;
render_mode cull_disabled;
// Her raised arms and running legs fold some of the cloth inside out, and Godot then lights it from
// behind. This lights whichever side is seen.
uniform sampler2D cloth : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D weave : hint_normal, filter_linear_mipmap_anisotropic;

void fragment() {
	ALBEDO = texture(cloth, UV).rgb;
	NORMAL = dot(NORMAL, VIEW) < 0.0 ? -NORMAL : NORMAL;
	NORMAL_MAP = texture(weave, UV).rgb;
	// At full strength the weave smears into streaks in the roof throw's close-up.
	NORMAL_MAP_DEPTH = 0.35;
	ROUGHNESS = 0.88;
}
