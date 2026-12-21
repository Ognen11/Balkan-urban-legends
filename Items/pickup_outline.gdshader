shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform float width = 0.006;

void vertex() {
	vec3 mesh_scale = vec3(length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	VERTEX += sign(VERTEX) * width / max(mesh_scale, vec3(0.0001));
}

void fragment() {
	ALBEDO = vec3(1.0);
}
