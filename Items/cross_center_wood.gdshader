shader_type spatial;
render_mode cull_disabled;

uniform sampler2D original_wood : source_color, filter_linear_mipmap;
varying vec3 scan_position;
varying vec3 scan_normal;

void vertex() {
	scan_position = VERTEX;
	scan_normal = NORMAL;
}

void fragment() {
	float x = clamp(scan_position.x, -13.2, 13.2);
	float z = clamp(scan_position.z, -8.4, 17.8);
	bool back = scan_normal.y > 0.0;

	// Project clean patches from the scan at the grain density of the original wood.
	// Each projection joins the UVs of its corresponding cut edge at full weight.
	vec2 lower = vec2(clamp(x, -3.6, 3.6), -8.4 - (z + 8.4) * 0.72);
	vec2 upper = vec2(clamp(x, -3.6, 3.6), 17.8 + min(7.1, (17.8 - z) * 0.65));
	vec2 left_arm = vec2(-13.2 - min(5.8, (x + 13.2) * 0.59), clamp(z, 1.1, 8.55));
	vec2 right_arm = vec2(13.2 + min(5.8, (13.2 - x) * 0.59), clamp(z, 1.1, 8.55));
	vec2 low_uv;
	vec2 high_uv;
	vec2 left_uv;
	vec2 right_uv;
	if (back) {
		low_uv = mat2(vec2(-0.00214, 0.01253), vec2(0.01254, 0.00208)) * lower + vec2(0.82565, 0.86198);
		high_uv = mat2(vec2(-0.00994, 0.00766), vec2(0.00814, 0.00996)) * upper + vec2(0.19343, 0.30677);
		left_uv = mat2(vec2(0.00960, -0.00787), vec2(-0.00837, -0.01000)) * left_arm + vec2(0.36599, 0.51825);
		right_uv = mat2(vec2(-0.01229, 0.00158), vec2(0.00161, 0.01287)) * right_arm + vec2(0.65991, 0.10172);
	} else {
		low_uv = mat2(vec2(0.00422, 0.01202), vec2(-0.01199, 0.00419)) * lower + vec2(0.35038, 0.43356);
		high_uv = mat2(vec2(-0.01148, 0.00570), vec2(-0.00576, -0.01147)) * upper + vec2(0.37885, 0.52139);
		left_uv = mat2(vec2(0.00207, -0.01239), vec2(0.01284, 0.00228)) * left_arm + vec2(0.66672, -0.11603);
		right_uv = mat2(vec2(-0.01199, 0.00402), vec2(-0.00419, -0.01225)) * right_arm + vec2(0.33683, 0.86950);
	}

	vec3 lower_color = texture(original_wood, low_uv).rgb;
	vec3 upper_color = texture(original_wood, high_uv).rgb;
	vec3 left_color = texture(original_wood, left_uv).rgb;
	vec3 right_color = texture(original_wood, right_uv).rgb;
	float upper_weight = smoothstep(9.0, 17.6, z);
	float left_weight = smoothstep(3.8, 7.0, -x);
	float right_weight = smoothstep(3.8, 7.0, x);
	vec3 wood = mix(lower_color, upper_color, upper_weight);
	wood = mix(wood, left_color, left_weight);
	wood = mix(wood, right_color, right_weight);

	ALBEDO = abs(scan_normal.y) > 0.5 ? wood : texture(original_wood, UV).rgb;
	ROUGHNESS = 0.352;
}
