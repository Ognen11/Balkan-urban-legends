shader_type spatial;

// Walls whose texture does not visibly repeat: two views of it are mixed by a slow noise, then
// damp, run-off and faded patches are laid over in world space.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.8);
uniform float texture_scale = 0.49;
uniform float normal_strength = 1.2;
// How strongly the reddest parts (bare brick) are kept to a few places.
uniform float gather_brick = 0.0;
uniform float ground_height = 0.75;
uniform float eaves_height = 4.3;
uniform float damp : hint_range(0.0, 1.0) = 0.8;
// Indoors: soot from the stove and candles under the ceiling, dirt along the floor.
uniform float soot : hint_range(0.0, 1.0) = 0.0;
uniform vec2 house_centre = vec2(-34.45, -60.52);
varying vec3 place;
varying vec3 facing;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 face = normalize(facing);
	bool flat_face = abs(face.y) > 0.7;
	vec3 along = flat_face ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), face));
	vec3 up = normalize(cross(face, along));
	vec2 spot = vec2(dot(place, along), flat_face ? dot(place, up) : place.y);
	vec2 uv = vec2(spot.x, -spot.y) * texture_scale;
	vec2 uv_far = uv * vec2(0.79, 0.79) + vec2(0.37, 0.61);
	vec3 near_color = texture(albedo_map, uv).rgb;
	vec3 far_color = texture(albedo_map, uv_far).rgb;
	float broad = texture(noise_map, spot * 0.09).r;
	float middle = texture(noise_map, spot * 0.31 + 0.43).r;
	float red = (near_color.r - near_color.b) - (far_color.r - far_color.b);
	bool indoors = soot > 0.0 && !flat_face && dot(face.xz, place.xz - house_centre) < 0.0;
	float bare = smoothstep(0.0, 0.05, broad * 0.8 + middle * 0.2 - (indoors ? 0.70 : 0.64));
	float pick = (middle - 0.5) * 0.8 + red * gather_brick * mix(1.0, -1.0, bare);
	float mixing = smoothstep(-0.10, 0.10, pick);
	vec3 color = mix(near_color, far_color, mixing);
	float brick = smoothstep(0.22, 0.42, (color.r - color.b) / max(color.r, 0.05)) * (1.0 - bare) * step(0.001, gather_brick);
	color *= tint;
	color = mix(color, texture(albedo_map, uv * 0.6 + vec2(0.13, 0.27)).ggg * vec3(1.02, 0.98, 0.88) * tint, brick * 0.92);
	vec3 orm = mix(texture(orm_map, uv).rgb, texture(orm_map, uv_far).rgb, mixing);
	vec3 bump = mix(texture(normal_map, uv).rgb, texture(normal_map, uv_far).rgb, mixing) * 2.0 - 1.0;
	bump.xy *= normal_strength;

	color *= mix(0.72, 1.12, broad);
	float rise = place.y - ground_height;
	float wet = (1.0 - smoothstep(0.1, 1.5, rise + (middle - 0.5) * 1.6)) * damp;
	float streaks = texture(noise_map, vec2(spot.x * 0.42, spot.y * 0.05)).r * 0.55 + broad * 0.45;
	float run_off = 0.75 * smoothstep(0.46, 0.72, streaks) * (1.0 - smoothstep(0.0, 2.6, eaves_height - place.y)) * damp;
	if (flat_face) {
		wet = 0.0;
		run_off = 0.0;
	}
	if (indoors) {
		wet *= 0.35;
		run_off = 0.0;
		float smoke = smoothstep(1.9, 0.0, eaves_height - place.y + (broad - 0.5) * 2.4);
		color *= mix(vec3(1.0), vec3(0.30, 0.26, 0.21), smoke * soot);
	}
	color *= mix(vec3(1.0), vec3(0.42, 0.40, 0.33), wet);
	color *= mix(vec3(1.0), vec3(0.42, 0.40, 0.36), run_off);
	ALBEDO = color;
	AO = orm.r;
	ROUGHNESS = mix(orm.g, 0.6, wet * 0.6);
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(along * bump.x + up * bump.y + face * max(bump.z, 0.2), 0.0)).xyz);
}
