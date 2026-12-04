shader_type spatial;
render_mode cull_disabled;

uniform sampler2D facade_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D facade_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D facade_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D drip_mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 facade_tint : source_color = vec4(1.0);
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform float wear_strength : hint_range(0.0, 1.0) = 0.45;
uniform float whitewash : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_position;
varying float local_height;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_height = VERTEX.y;
}

void fragment() {
	vec2 atlas_uv = UV * uv_scale.xy + uv_offset.xy;
	vec3 base = texture(facade_albedo, atlas_uv).rgb * facade_tint.rgb;
	vec3 orm = texture(facade_orm, atlas_uv).rgb;

	float horizontal = world_position.x * 0.33 + world_position.z * 0.29;
	float stains = texture(drip_mask, vec2(horizontal * 0.68, world_position.y * 0.125)).r;
	vec3 dirt = texture(dirt_albedo, vec2(horizontal, world_position.y * 0.31)).rgb;
	float runoff = smoothstep(0.26, 0.83, stains);
	float lower_edge = 1.0 - smoothstep(0.02, 0.85, local_height);
	float wear = wear_strength * clamp(runoff * 0.56 + lower_edge * 0.34, 0.0, 1.0);

	vec3 weathered = mix(base, base * 0.50 + dirt * 0.18, wear);
	float relief = dot(weathered, vec3(0.299, 0.587, 0.114));
	vec3 paint = vec3(0.88, 0.91, 0.92) * (0.72 + relief * 0.28 - wear * 0.23);
	ALBEDO = mix(weathered, paint, whitewash);
	NORMAL_MAP = texture(facade_normal, atlas_uv).rgb;
	AO = mix(orm.r, orm.r * 0.78, wear);
	ROUGHNESS = mix(orm.g, 0.97, wear);
	METALLIC = mix(orm.b, orm.b * 0.62, wear) * (1.0 - whitewash);
}
