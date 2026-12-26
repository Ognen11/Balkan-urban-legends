shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, specular_disabled;
// One boot print on a flat card. The hollow and the pushed-up rim are worked out here, so a print is two triangles.
// INSTANCE_CUSTOM.r is the weight: 1 for a walker, more for someone who carries the monster. g is 1 for a left foot.

varying float weight;
varying float uneven;
varying float side;

void vertex() {
	weight = INSTANCE_CUSTOM.r;
	side = 1.0 - 2.0 * INSTANCE_CUSTOM.g;
	// Drawn a little nearer to the eye than it is, so the ground's bumps never bury part of it.
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(seen * (1.0 - min(0.2 / length(seen), 0.5)), 1.0);
	uneven = fract(MODEL_MATRIX[3].x * 7.3 + MODEL_MATRIX[3].z * 3.1) * 6.0;
}

// How far outside the sole a point is, in metres. The waist is narrower than the ball and the heel.
float sole(vec2 p) {
	p.x += 0.10 * p.y * p.y;
	float half_width = 0.050 - 0.011 * exp(-pow((p.y - 0.035) / 0.045, 2.0)) + 0.007 * exp(-pow((p.y + 0.07) / 0.05, 2.0));
	float ragged = 0.004 * sin(p.y * 55.0 + uneven) + 0.003 * sin(p.x * 80.0 + p.y * 31.0 + uneven);
	return length(vec2(p.x, max(abs(p.y) - (0.150 - half_width), 0.0))) - half_width + ragged;
}

float height(vec2 p) {
	float d = sole(p);
	float hollow = -0.030 * weight * (1.0 - smoothstep(-0.022, 0.008, d));
	float rim = 0.010 * weight * exp(-pow((d - 0.020) / 0.018, 2.0)) * (0.75 + 0.25 * sin(p.y * 40.0 + uneven));
	float tread = 0.003 * smoothstep(-0.2, 0.2, sin(p.y * 260.0)) * step(d, -0.014);
	return hollow + rim + tread;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(0.30 * side, 0.52);
	float d = sole(p);
	float e = 0.003;
	vec2 slope = vec2(height(p + vec2(e, 0.0)) - height(p - vec2(e, 0.0)), height(p + vec2(0.0, e)) - height(p - vec2(0.0, e))) / (2.0 * e);
	slope.x *= side;
	NORMAL = normalize(NORMAL - TANGENT * slope.x + BINORMAL * slope.y);
	float inside = 1.0 - smoothstep(-0.012, 0.004, d);
	ALBEDO = mix(vec3(0.70, 0.74, 0.80), vec3(0.26, 0.29, 0.35) / max(weight, 1.0), inside);
	ROUGHNESS = 1.0;
	ALPHA = max(inside * 0.80, 0.55 * exp(-pow((d - 0.014) / 0.020, 2.0))) * (1.0 - smoothstep(0.035, 0.06, d));
}
