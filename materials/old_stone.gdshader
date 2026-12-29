// Broken field stone, laid along the axes of the building, damp and mossy near the ground.
shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float ground = 3.4;
varying vec3 p; varying vec3 pn; varying float high;
void vertex() {
	mat3 r = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	vec3 w = mat3(MODEL_MATRIX) * VERTEX;
	p = w * r; pn = normalize(mat3(MODEL_MATRIX) * NORMAL) * r;
	high = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - ground;
}
void fragment() {
	vec3 q = abs(normalize(pn));
	vec3 k = pow(q, vec3(10.0)); k /= k.x + k.y + k.z;
	vec2 ux = vec2(p.z, -p.y) * 0.40, uy = p.xz * 0.40, uz = vec2(p.x, -p.y) * 0.40;
	vec3 col = texture(c, ux).rgb * k.x + texture(c, uy).rgb * k.y + texture(c, uz).rgb * k.z;
	vec3 arm = texture(a, ux).rgb * k.x + texture(a, uy).rgb * k.y + texture(a, uz).rgb * k.z;
	vec3 tx = texture(n, ux).rgb * 2.0 - 1.0, ty = texture(n, uy).rgb * 2.0 - 1.0, tz = texture(n, uz).rgb * 2.0 - 1.0;
	vec3 bend = vec3(0.0, tx.y, tx.x) * k.x + vec3(ty.x, 0.0, -ty.y) * k.y + vec3(tz.x, tz.y, 0.0) * k.z;
	vec2 u = k.x > k.z ? ux : uz;
	float s = texture(noise, u * 0.23).r, s2 = texture(noise, u * vec2(0.8, 0.07)).r;
	float damp = clamp(1.0 - (high + (s - 0.5) * 2.8) / 1.4, 0.0, 1.0);
	float streak = smoothstep(0.52, 0.70, s2) * 0.6;
	col = mix(vec3(dot(col, vec3(0.33))), col, 0.7) * mix(0.55, 1.15, s) * (1.0 - streak * 0.6);
	col = mix(col, col * vec3(0.36, 0.40, 0.28), damp * 0.85);
	ALBEDO = col * 0.8;
	ROUGHNESS = mix(arm.g, 0.45, damp * 0.6);
	AO = arm.r; AO_LIGHT_AFFECT = 0.6;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(bend / length(MODEL_MATRIX[0].xyz), 0.0)).xyz * 1.3);
}
