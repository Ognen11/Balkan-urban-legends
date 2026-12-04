shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D aggregate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(41.53, 227.7))) * 17857.23);
}

float field(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), t.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), t.x), t.y);
}

float pooled(vec2 p, vec2 origin, vec2 size, float breakup) {
	vec2 distance = (p - origin) / size;
	return 1.0 - smoothstep(0.62, 1.03, length(distance) + breakup);
}

void fragment() {
	vec2 p = world_point.xz;
	float patch = field(p * vec2(0.45, 0.66));
	float breakup = (field(p * 2.6) - 0.5) * 0.42 + (field(p * 6.5) - 0.5) * 0.10;
	float puddle = max(pooled(p, vec2(-48.42, 36.99), vec2(3.30, 0.81), breakup),
		pooled(p, vec2(-42.20, 31.34), vec2(3.70, 0.92), breakup));
	puddle = max(puddle, pooled(p, vec2(-29.10, 36.65), vec2(2.60, 0.72), breakup));
	vec3 grit = texture(aggregate, p * 0.58).rgb;
	vec3 worn = (0.025 + 0.46 * grit) * mix(0.55, 1.12, patch);
	float tar = 1.0 - smoothstep(0.007, 0.025, abs(fract(p.x * 0.31 + field(p * 0.22) * 0.42) - 0.5));
	worn *= 1.0 - tar * 0.25;
	float border = smoothstep(-63.0, -58.0, p.x) * (1.0 - smoothstep(-23.0, -18.0, p.x));
	ALBEDO = mix(vec3(0.018, 0.022, 0.028), mix(worn, worn * 0.36, puddle), border);
	// Keep a trace of cool skylight in the aggregate between pools of lamplight.
	EMISSION = mix(vec3(0.004, 0.006, 0.009), worn * 0.12, 0.34) * border * (1.0 - puddle * 0.58);
	ROUGHNESS = mix(0.68 + 0.23 * patch, 0.23 + 0.12 * patch, puddle * border);
	SPECULAR = mix(0.25, 0.58, puddle * border);
	NORMAL_MAP = texture(grain_normal, p * 0.77).rgb;
	NORMAL_MAP_DEPTH = mix(0.39, 0.04, puddle);
}
