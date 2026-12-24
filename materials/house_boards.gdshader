shader_type spatial;
// Floors, ceilings and board walls cut from one wood picture. Every board takes its own piece of
// the picture and its own shade, so nothing repeats. Boards stand upright on walls and run along Z
// on floors and ceilings.

uniform sampler2D wood_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform vec3 top_tint : source_color = vec3(0.6, 0.47, 0.35);
uniform vec3 under_tint : source_color = vec3(0.3, 0.25, 0.2);
uniform vec3 wall_tint : source_color = vec3(0.6);
uniform float board_width = 0.24;
uniform float board_length = 3.1;
uniform float grain_depth : hint_range(0.0, 2.0) = 1.0;
// Rain streaks below this height, on walls only.
uniform float eaves_height = 8.6;
uniform vec2 house_centre = vec2(-34.45, -60.52);
varying vec3 place;
varying vec3 facing;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 face = normalize(facing);
	bool flat_face = abs(face.y) > 0.7;
	vec3 along = flat_face ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec3 across = normalize(cross(along, face));
	vec2 spot = vec2(dot(place, across), dot(place, along));

	float column = floor(spot.x / board_width);
	float start = spot.y / board_length + hash(vec2(column, 3.0));
	float piece = floor(start);
	vec2 id = vec2(column, piece);
	float shade = hash(id + 11.0);
	vec2 uv = spot * vec2(0.62, 0.42) + vec2(hash(id), hash(id + 5.0));
	if (hash(id + 2.0) > 0.5) uv.x = -uv.x;
	vec2 dx = dFdx(spot) * vec2(0.62, 0.42);
	vec2 dy = dFdy(spot) * vec2(0.62, 0.42);

	vec3 wood = textureGrad(wood_albedo, uv, dx, dy).rgb;
	vec3 bump = textureGrad(wood_normal, uv, dx, dy).rgb * 2.0 - 1.0;
	float rough = textureGrad(wood_arm, uv, dx, dy).g;
	if (hash(id + 2.0) > 0.5) bump.x = -bump.x;

	// Distance to the edges of this board, in metres.
	vec2 inside = vec2(fract(spot.x / board_width) * board_width, fract(start) * board_length);
	vec2 edge = min(inside, vec2(board_width, board_length) - inside);
	vec2 soft = max(fwidth(spot), vec2(0.0015));
	float gap_x = 1.0 - smoothstep(0.003, 0.003 + soft.x * 1.5 + 0.003, edge.x);
	float gap_y = 1.0 - smoothstep(0.002, 0.002 + soft.y * 1.5 + 0.002, edge.y);
	float gap = max(gap_x * min(1.0, 0.008 / soft.x), gap_y * min(1.0, 0.006 / soft.y));
	float rounded = (1.0 - smoothstep(0.0, 0.014, edge.x)) * sign(inside.x - board_width * 0.5);

	float broad = texture(noise_map, spot * 0.07 + 0.2).r;
	float middle = texture(noise_map, spot * vec2(0.33, 0.21)).r;
	vec3 tint = flat_face ? (face.y > 0.0 ? top_tint : under_tint) : wall_tint;
	vec3 color = wood * tint * mix(0.72, 1.22, shade) * mix(vec3(1.0), vec3(1.06, 0.97, 0.86), hash(id + 7.0));
	// Dirt gathers in patches and beside the gaps.
	color *= mix(0.55, 1.12, smoothstep(0.30, 0.66, broad * 0.6 + middle * 0.4));
	color *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.035, edge.x));
	if (!flat_face && dot(face.xz, place.xz - house_centre) > 0.0) {
		float run = texture(noise_map, vec2(spot.x * 0.42, spot.y * 0.04)).r;
		float below = eaves_height - place.y;
		color *= 1.0 - 0.5 * smoothstep(0.42, 0.7, run) * (1.0 - smoothstep(0.0, 3.5, below));
	}
	color *= 1.0 - 0.85 * gap;

	bump.xy *= grain_depth;
	bump.x += rounded * 0.5;
	// The moon has no shadow, so deep grain on a ceiling would catch its light.
	if (face.y < -0.7) bump.xy *= 0.3;
	ALBEDO = color;
	AO = 1.0 - 0.6 * gap;
	ROUGHNESS = clamp(rough * 0.9 + 0.1, 0.0, 1.0);
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(across * bump.x + along * bump.y + face * max(bump.z, 0.25), 0.0)).xyz);
}
