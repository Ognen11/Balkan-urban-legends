shader_type spatial;
render_mode cull_disabled;

// Hair cards lit by the skin under them. The standard material turns a card's normal inwards when it is seen from
// behind, which leaves black patches in the coat.

uniform sampler2D strands : source_color, filter_linear_mipmap_anisotropic;

void fragment() {
	vec4 strand = texture(strands, UV);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = strand.rgb * COLOR.rgb;
	AO = mix(0.35, 1.0, 1.0 - UV.y); // darker at the roots
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = 0.7;
	SPECULAR = 0.15;
	ALPHA = strand.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}
