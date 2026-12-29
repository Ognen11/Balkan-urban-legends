// Drekavac blood running along a carved channel (altar grooves, circle rings, spokes).
// Same palette as the palace vial (drekavac_blood.gdshader): deep crimson, glossy, never neon.
// UV.x runs from the source (0) to the end of the channel (1); `fill` is how far the blood has run.
// `glow` adds a faint dull-red inner light for the binding; `pulse_pos` moves a brighter wave along it.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 deep_color : source_color = vec4(0.23, 0.012, 0.014, 1.0);
uniform vec4 edge_color : source_color = vec4(0.46, 0.035, 0.032, 1.0);
uniform vec4 glow_color : source_color = vec4(0.55, 0.04, 0.02, 1.0);
uniform float fill : hint_range(0.0, 1.0) = 0.0;
uniform float glow : hint_range(0.0, 8.0) = 0.0;
uniform float pulse_pos = -1.0;
uniform float pulse_width = 0.12;
uniform float flow_speed = 0.35;
uniform float dried : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	float front = fill + (vnoise(vec2(UV.y * 3.0, TIME * 0.7)) - 0.5) * 0.03;
	if (UV.x > front) {
		discard;
	}
	float across = abs(UV.y - 0.5) * 2.0;
	// a meniscus at the leading edge and thinning at the groove walls
	float lead = smoothstep(front - 0.015, front, UV.x);
	float wall = smoothstep(0.65, 1.0, across);
	float ripple = vnoise(vec2(UV.x * 90.0 - TIME * flow_speed * 20.0, UV.y * 6.0));
	vec3 col = mix(deep_color.rgb, edge_color.rgb, max(wall, lead) * 0.6 + ripple * 0.08);
	col = mix(col, vec3(0.05, 0.012, 0.012), dried);
	ALBEDO = col;
	ROUGHNESS = mix(0.08 + ripple * 0.06, 0.65, dried);
	SPECULAR = 0.6;
	NORMAL_MAP = normalize(vec3((ripple - 0.5) * 0.25, (vnoise(vec2(UV.x * 70.0, TIME)) - 0.5) * 0.25, 1.0)) * 0.5 + 0.5;
	float pulse = pulse_pos < -0.5 ? 0.0 : exp(-pow((UV.x - pulse_pos) / pulse_width, 2.0));
	EMISSION = glow_color.rgb * (glow * (0.6 + 0.4 * ripple) + pulse * 3.0) * (1.0 - dried) * (1.0 - wall * 0.5);
}
