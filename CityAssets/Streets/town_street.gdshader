shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// UV: metres across the road (0 is the centre line) and along it. UV2.x: metres to the kerb.
// COLOR: r lane dashes, g zebra crossing, b offset that keeps two roads from matching.
uniform sampler2D surface : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // a: roughness
uniform sampler2D surface_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable; // 32 by 32 blotches
uniform float tile = 8.0;
uniform float brightness = 2.1;
varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float field(vec2 p) {
	return texture(noise, p / 32.0).r;
}

float band(float distance_to_middle, float half_width) {
	float soft = fwidth(distance_to_middle) + 0.004;
	return 1.0 - smoothstep(half_width - soft, half_width + soft, abs(distance_to_middle));
}

void fragment() {
	vec2 p = UV + vec2(COLOR.b * 37.0, COLOR.b * 91.0);
	vec4 road = texture(surface, p / tile);
	float cloud = field(ground * 0.21);
	float speck = texture(grain, p * 0.58).g;
	float lum = dot(road.rgb, vec3(0.33));
	// Pale crack filler reads as paving joints at night, so bright spots are held back.
	vec3 asphalt = mix(vec3(lum), road.rgb, 0.6) * (1.5 / (1.0 + lum * 12.0)) * brightness * mix(0.72, 1.25, cloud) * mix(0.72, 1.3, speck);

	// Paint survives where tyres and frost have not lifted it.
	float dash = band(UV.x, 0.075) * band((fract(UV.y / 5.0) - 0.5) * 5.0, 1.1);
	float zebra = band((fract(UV.x) - 0.5), 0.25);
	float worn = field(ground * 3.1) * 0.5 + field(ground * 11.0) * 0.3 + speck * 0.6;
	float paint = max(dash * COLOR.r, zebra * COLOR.g);
	paint *= smoothstep(0.23, 0.43, worn + (cloud - 0.5) * 0.35);
	asphalt = mix(asphalt, vec3(0.34, 0.33, 0.30) * mix(0.6, 1.1, speck), paint * 0.85);

	// Silt and grit wash up against the kerb.
	float silt = 1.0 - smoothstep(0.1, 0.95, UV2.x + (field(ground * 1.7) - 0.5) * 0.9);
	asphalt = mix(asphalt, vec3(0.085, 0.072, 0.055) * mix(0.5, 1.5, speck), silt * 0.75);

	// Rain stays in the wide low spots.
	float wet = smoothstep(0.7, 0.84, field(ground * vec2(0.33, 0.17) + 19.0) + (field(ground * 1.9) - 0.5) * 0.22);
	ALBEDO = asphalt * mix(1.0, 0.45, wet);
	ROUGHNESS = mix(clamp(road.a * 1.05, 0.55, 1.0), 0.24, wet);
	SPECULAR = mix(0.35, 0.42, wet);
	NORMAL_MAP = mix(texture(surface_normal, p / tile).rgb, vec3(0.5, 0.5, 1.0), wet);
	NORMAL_MAP_DEPTH = 1.2;
}
