shader_type spatial;
render_mode specular_schlick_ggx;
// A window with a fire behind it: warm at the bottom, dim at the top, breathing slowly.

uniform vec3 warm : source_color = vec3(1.0, 0.43, 0.12);
uniform float energy = 2.6;

void fragment() {
	vec3 place = NODE_POSITION_WORLD;
	float beat = 0.86 + 0.09 * sin(TIME * 5.1 + place.x) + 0.05 * sin(TIME * 13.7 + place.z);
	float fire = exp(-dot((UV - vec2(0.45, 0.85)) * vec2(1.5, 1.1), (UV - vec2(0.45, 0.85)) * vec2(1.5, 1.1)) * 2.2);
	float cloth = 0.8 + 0.2 * sin(UV.x * 34.0) * smoothstep(0.75, 0.2, UV.y);
	ALBEDO = vec3(0.02);
	ROUGHNESS = 0.18;
	EMISSION = warm * energy * beat * cloth * (0.22 + fire);
}
