shader_type spatial;
// The Karakundzula's skin while it burns: a person's skin comes out from under the grey, scorched and raw in places.

#include "karakundzula_burn.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic;
varying vec3 place;

void vertex() {
	place = VERTEX;
	ahead = fire_distance(VERTEX);
}

void fragment() {
	vec3 grey = texture(albedo_map, UV).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	float burned = smoothstep(0.03, -0.16, ahead);
	float detail = dot(grey, vec3(0.35, 0.45, 0.2));
	vec3 human = vec3(0.46, 0.25, 0.18) * (0.35 + 1.5 * detail);
	float raw = smoothstep(0.52, 0.72, fire_noise(place * 14.0));
	float soot = smoothstep(0.50, 0.74, fire_noise(place * 8.0 + 5.0));
	human = mix(human, vec3(0.34, 0.035, 0.02), raw * 0.8);
	human = mix(human, vec3(0.025, 0.02, 0.018), soot * 0.85);
	ALBEDO = mix(grey, human, burned);
	float cracks = smoothstep(0.045, 0.0, abs(fire_noise(place * 22.0) - 0.5)) * soot;
	EMISSION = vec3(1.0, 0.2, 0.02) * (3.0 * smoothstep(0.05, 0.0, abs(ahead)) + 1.6 * cracks * smoothstep(0.0, -0.05, ahead) * smoothstep(-0.9, -0.1, ahead));
	NORMAL_MAP = texture(normal_map, UV).rgb;
	AO = orm.r;
	ROUGHNESS = mix(orm.g, mix(0.6, 0.3, raw), burned);
	SPECULAR = 0.4;
}
