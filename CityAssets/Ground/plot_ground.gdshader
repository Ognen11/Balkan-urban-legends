shader_type spatial;
// Ground of one building plot. COLOR: r path, g pebbles along walls and paths, b dug or trodden earth.
uniform sampler2D cover : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patches : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slab : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable; // 32 by 32 blotches
uniform vec4 cover_tint : source_color = vec4(1.0);
uniform vec4 patch_tint : source_color = vec4(1.0);
uniform vec4 stone_tint : source_color = vec4(1.0);
uniform vec4 path_tint : source_color = vec4(1.0);
uniform vec4 tiles = vec4(0.4, 0.4, 0.6, 0.4); // repeats per metre: cover, patches, stones, earth
uniform float patchiness = 0.5;
uniform int path_kind = 0; // 0 concrete slabs, 1 bricks, 2 trodden earth, 3 stones
varying vec2 ground;

void vertex() { ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }

float field(vec2 p) { return texture(noise, p / 32.0).r; }

// Tiles in rows, every other row shifted. xy: which tile, z: how far from its edge in metres.
vec3 tile(vec2 p, vec2 size) {
	float row = floor(p.y / size.y);
	vec2 q = vec2(p.x + mod(row, 2.0) * size.x * 0.5, p.y);
	vec2 at = fract(q / size);
	vec2 edge = min(at, 1.0 - at) * size;
	return vec3(floor(q.x / size.x), row, min(edge.x, edge.y));
}

void fragment() {
	float cloud = field(ground * 1.3);
	float fine = field(ground * 7.0);
	vec3 grass = texture(cover, ground * tiles.x).rgb * cover_tint.rgb;
	vec3 other = texture(patches, ground * tiles.y).rgb * patch_tint.rgb;
	vec3 stone = texture(stones, ground * tiles.z).rgb * stone_tint.rgb;
	vec3 soil = texture(earth, ground * tiles.w).rgb;
	float rise = dot(stone, vec3(0.33)) / max(dot(stone_tint.rgb, vec3(0.33)), 0.05);

	vec3 colour = mix(grass, other, smoothstep(0.0, 0.10, cloud * 0.8 + fine * 0.2 - 1.0 + patchiness + (dot(other, vec3(0.33)) - 0.2) * 0.3));
	float rough = 0.95;
	colour = mix(colour, soil, smoothstep(0.42, 0.58, COLOR.b + (fine - 0.5) * 0.5));
	// Pebbles thin out one by one instead of fading.
	float pebbles = smoothstep(0.45, 0.55, COLOR.g + (rise - 0.45) * 0.35 + (cloud - 0.5) * 0.35);
	colour = mix(colour, stone, pebbles);
	float bump = pebbles * rise;

	float laid = 0.0;
	if (path_kind < 2) {
		vec2 size = path_kind == 0 ? vec2(0.62, 0.62) : vec2(0.25, 0.125);
		vec3 t = tile(ground, size);
		float near = 1.0 - smoothstep(0.02, 0.12, fwidth(ground.x) + fwidth(ground.y));
		float own = field(t.xy * vec2(3.7, 5.3) + 0.5);
		vec3 face = texture(slab, ground * 0.45 + own).rgb * path_tint.rgb * mix(0.65, 1.3, own);
		float joint = smoothstep(0.004, 0.016, t.z - 0.004);
		// Whole tiles are missing at the edges, and weeds stand in the joints.
		laid = step(0.5, COLOR.r + (own - 0.5) * 0.35);
		vec3 gap = mix(soil * 0.7, grass * 0.8, step(0.5, cloud));
		colour = mix(colour, mix(gap, face, mix(0.85, joint, near)), laid);
		bump = mix(bump, joint * 0.5 * near + own * 0.1, laid);
		rough = mix(rough, 0.82, laid);
	} else {
		laid = smoothstep(0.42, 0.58, COLOR.r + (fine - 0.5) * 0.4);
		vec3 trodden = path_kind == 2 ? soil * path_tint.rgb : stone * path_tint.rgb;
		colour = mix(colour, trodden, laid);
		bump = mix(bump, path_kind == 3 ? rise : fine * 0.2, laid);
	}
	// Rain gathers where the earth is bare.
	float wet = smoothstep(0.66, 0.8, field(ground * 0.9 + 11.0)) * max(COLOR.b, path_kind == 2 ? COLOR.r : 0.0);
	colour *= mix(0.78, 1.15, field(ground * 0.37 + 5.0));
	colour = mix(vec3(dot(colour, vec3(0.3, 0.6, 0.1))), colour, 0.72) * 1.2;
	ALBEDO = colour * mix(1.0, 0.5, wet);
	ROUGHNESS = mix(rough, 0.2, wet);
	SPECULAR = 0.3;
	// The relief comes from the picture itself, as screen-space slopes; it goes flat far away.
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 r1 = cross(py, NORMAL);
	vec3 r2 = cross(NORMAL, px);
	float det = dot(px, r1);
	float depth = 0.02 * (1.0 - wet) * (1.0 - smoothstep(4.0, 14.0, -VERTEX.z));
	vec3 slope = sign(det) * (dFdx(bump) * r1 + dFdy(bump) * r2);
	NORMAL = normalize(abs(det) * NORMAL - depth * slope);
}
