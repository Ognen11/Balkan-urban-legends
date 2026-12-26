shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
// The project's fir with snow lying on whatever faces up. One material per texture set, no extra pass.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap;
uniform bool has_normal = true;
uniform vec4 tint : source_color = vec4(1.0);
uniform float cutout = 0.0;
uniform float snow_amount = 0.6;
// 1 on the flat far-away tree, whose normals say nothing about its branches.
uniform float flat_card = 0.0;

varying vec3 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 paint = texture(albedo_map, UV);
	if (paint.a < cutout) discard;
	vec3 color = paint.rgb * tint.rgb;
	if (has_normal) {
		NORMAL_MAP = texture(normal_map, UV).rgb;
	}
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float clumps = sin(spot.x * 2.9 + sin(spot.z * 2.3)) * sin(spot.y * 3.7 + spot.z * 1.9) * 0.22;
	float light = dot(paint.rgb, vec3(0.4, 0.5, 0.1));
	float rest = mix(abs(up), 0.26 + light * 4.5, flat_card);
	float snow = smoothstep(0.16, 0.50, rest * 0.85 + light * 1.2 + clumps * (1.0 - flat_card)) * snow_amount;
	ALBEDO = mix(color, vec3(0.74, 0.79, 0.86), snow);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
