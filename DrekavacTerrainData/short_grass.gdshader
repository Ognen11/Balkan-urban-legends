shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert_wrap, specular_disabled;

uniform float draw_distance = 32.0;
uniform sampler2D blade_texture : source_color, filter_linear_mipmap, repeat_disable;
varying vec4 tuft_tint;
varying vec2 blade_uv;

// Bilinear value noise shared by neighbouring tufts, scrolling in world space.
float hash_corner(vec2 p) {
	return fract(sin(mod(dot(p, vec2(127.1, 311.7)), 6.2831853)) * 4375.5453);
}

float wind_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_corner(cell), hash_corner(cell + vec2(1.0, 0.0)), f.x),
			mix(hash_corner(cell + vec2(0.0, 1.0)), hash_corner(cell + vec2(1.0)), f.x), f.y);
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float distance_to_eye = distance(root, CAMERA_POSITION_WORLD);
	float t = UV.y;
	float fade = 1.0 - smoothstep(draw_distance - 5.0, draw_distance, distance_to_eye);
	// Both meshes share the blades that remain visible beyond the near range.
	if (UV2.y > 0.5) {
		fade *= 1.0 - smoothstep(12.0, 17.0, distance_to_eye);
	}
	float gust = wind_noise(root.xz * 0.24 - TIME * vec2(0.53, 0.27));
	VERTEX.xz += vec2(0.043, 0.022) * (gust * 1.6 - 0.55) * t * t;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	float projected_width = dot(normalize(TANGENT), right);
	float side = (UV.x * 2.0 - 1.0) * (projected_width < 0.0 ? -1.0 : 1.0);
	VERTEX += right * side * (1.0 - abs(projected_width)) * (1.0 - t) * 0.0025;
	VERTEX = mix(root, VERTEX, fade);
	NORMAL = normalize(mix(normalize(MODEL_MATRIX[1].xyz), NORMAL, 0.48));
	float variant = step(0.5, UV2.x);
	blade_uv = vec2(variant * 0.5 + mix(0.04, 0.46, UV.x), mix(0.01, 0.99, t));
	tuft_tint = vec4(INSTANCE_CUSTOM.rgb, INSTANCE_CUSTOM.a * mix(0.90, 1.12, UV2.x));
}

void fragment() {
	// Keep two-sided blades softly lit as their faces turn away from the camera.
	if (dot(NORMAL, VIEW_MATRIX[1].xyz) < 0.0) {
		NORMAL = -NORMAL;
	}
	vec3 leaf = texture(blade_texture, blade_uv).rgb;
	float t = UV.y;
	float midrib = 1.0 - smoothstep(0.025, 0.15 + fwidth(UV.x), abs(UV.x - 0.5));
	// The blade texture only supplies light/dark detail; the hue comes from the floor colour in tuft_tint,
	// so the grass matches the ground instead of showing the texture's own green.
	float detail = clamp(0.70 + dot(leaf, vec3(0.299, 0.587, 0.114)) * 1.1, 0.75, 1.30);
	vec3 surface_color = tuft_tint.rgb * tuft_tint.a * detail * (0.95 + 0.50 * t + 0.10 * midrib);
	ALBEDO = mix(tuft_tint.rgb * 0.62, surface_color, smoothstep(0.0, 0.30, t) * 0.90 + 0.10);
	ROUGHNESS = mix(0.92, 0.76, t * midrib);
	// Thin blades let light through: they glow towards the tips when the moon or a lamp is behind them.
	BACKLIGHT = ALBEDO * vec3(0.95, 1.05, 0.55) * smoothstep(0.1, 0.9, t);
}
