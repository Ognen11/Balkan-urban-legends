shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, diffuse_burley, specular_disabled;
// A puff of smoke from burning hair, a particle.

varying float life;

void vertex() {
	life = INSTANCE_CUSTOM.y;
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
}

void fragment() {
	float round = smoothstep(0.5, 0.05, distance(UV, vec2(0.5)));
	ALBEDO = vec3(0.05, 0.045, 0.04);
	ROUGHNESS = 1.0;
	ALPHA = round * 0.22 * smoothstep(0.0, 0.2, life) * smoothstep(1.0, 0.4, life);
}
