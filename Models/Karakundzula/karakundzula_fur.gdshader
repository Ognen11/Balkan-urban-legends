shader_type spatial;
render_mode cull_disabled;

// Hair cards lit by the skin under them. The standard material turns a card's normal inwards when it is seen from
// behind, which leaves black patches in the coat.

#include "karakundzula_burn.gdshaderinc"

// 1 while it hangs upside down: the hair of its head falls the other way.
instance uniform float hanging = 0.0;
uniform sampler2D strands : source_color, filter_linear_mipmap_anisotropic;

void vertex() {
	float tip = 1.0 - UV.y;
	VERTEX.y -= hanging * tip * tip * 0.75 * smoothstep(1.95, 1.65, VERTEX.y);
	ahead = fire_reach < 0.0 ? 1.0 : fire_distance(VERTEX);
}

void fragment() {
	vec4 strand = texture(strands, UV);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = strand.rgb * COLOR.rgb * smoothstep(-0.01, 0.12, ahead);
	EMISSION = vec3(1.0, 0.24, 0.03) * 5.0 * smoothstep(0.035, 0.0, abs(ahead + 0.015));
	AO = mix(0.35, 1.0, 1.0 - UV.y); // darker at the roots
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = 0.7;
	SPECULAR = 0.15;
	// it burns away from the tips, and a few singed tufts stay
	ALPHA = strand.a * step(-0.05 * UV.y - 0.02, ahead);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}
