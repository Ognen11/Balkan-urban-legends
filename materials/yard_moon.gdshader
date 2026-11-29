shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

void fragment() {
	float radius = length(UV - vec2(0.5));
	float disk = 1.0 - smoothstep(0.12, 0.134, radius);
	float glow = exp(-radius * 12.0) * (1.0 - smoothstep(0.26, 0.48, radius));
	if (radius > 0.48) {
		discard;
	}
	float bands = sin(UV.x * 45.0) * cos(UV.y * 56.0);
	ALBEDO = mix(vec3(0.30, 0.44, 0.61), vec3(1.15, 1.32, 1.56) * (0.95 + bands * 0.05), disk);
	ALPHA = clamp(disk + glow * 0.35, 0.0, 1.0);
}
