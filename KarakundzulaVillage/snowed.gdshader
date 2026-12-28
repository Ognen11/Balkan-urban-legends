shader_type spatial;
// A scanned rock, stump or branch, or a heap of earth, with the village's snow lying on whatever faces up.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap;
uniform sampler2D snow_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float deep = 0.5;  // how much of it the snow covers

uniform bool from_above = false;  // for models without texture places: lays the pictures on from above

varying vec3 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (from_above) {
		TANGENT = normalize(cross(NORMAL, vec3(0.0, 0.0, -1.0)));
		BINORMAL = cross(NORMAL, TANGENT);
	}
}

void fragment() {
	vec2 place = from_above ? spot.xz * 0.6 : UV;
	vec4 paint = texture(albedo_map, place) * COLOR;
	vec3 bump = texture(normal_map, place).rgb;
	vec3 leaning = normalize(NORMAL + (TANGENT * (bump.r * 2.0 - 1.0) + BINORMAL * (bump.g * 2.0 - 1.0)) * 0.7);
	float up = (INV_VIEW_MATRIX * vec4(leaning, 0.0)).y;
	if (from_above) up += (texture(snow_map, spot.xz * 0.35).r - 0.6) * 0.5 + (paint.g - 0.2) * 0.6;  // it holds better in some places
	float snow = smoothstep(0.92 - deep, 1.02 - deep, up);
	ALBEDO = mix(paint.rgb * tint.rgb, texture(snow_map, spot.xz * 0.28).rgb, snow);
	NORMAL_MAP = bump;
	NORMAL_MAP_DEPTH = mix(1.0, 0.25, snow);
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
