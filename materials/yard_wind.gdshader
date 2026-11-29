shader_type spatial;
render_mode cull_disabled;

uniform float amplitude : hint_range(0.0, 0.5) = 0.14;
uniform float rate : hint_range(0.0, 3.0) = 0.86;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float root_weight = COLOR.a;
	float gust = sin(TIME * rate + world.x * 0.17 + world.z * 0.13);
	VERTEX.x += gust * amplitude * root_weight;
	VERTEX.z += cos(TIME * rate * 0.73 + world.x * 0.24) * amplitude * root_weight * 0.55;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.91;
}
