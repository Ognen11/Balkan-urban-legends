shader_type spatial;
// Wood for furniture that is too big for one picture. A repeating wood picture keeps the grain
// sharp up close, and a baked picture on the second UV set gives each board its tint, wear, dust
// and shade. Both come from BlenderSource/scripts/propkit.py (tone_range is TONE_RANGE there).

uniform sampler2D wood_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wood_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wood_arm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tone : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform float tone_range = 6.0;
uniform float grain_depth : hint_range(0.0, 2.0) = 1.2;

void fragment() {
	ALBEDO = texture(wood_albedo, UV).rgb * texture(tone, UV2).rgb * tone_range;
	ROUGHNESS = texture(wood_arm, UV).g * 0.9 + 0.08;
	NORMAL_MAP = texture(wood_normal, UV).rgb;
	NORMAL_MAP_DEPTH = grain_depth;
}
