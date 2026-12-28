shader_type spatial;

// The earth that fills a grave. Every handful that lands leaves a mound, and the mounds grow into one another.

const int MOST = 128;
uniform vec4 mounds[MOST]; // x, z, height, spread
uniform int landed = 0;
uniform sampler2D earth : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_height : filter_linear_mipmap, repeat_enable;

varying float deep;

float height(vec2 at) {
	float h = 0.0;
	for (int i = 0; i < landed; i++) {
		vec2 off = at - mounds[i].xy;
		h += mounds[i].z * exp(-dot(off, off) / (mounds[i].w * mounds[i].w));
	}
	return h + (textureLod(earth_height, at * 0.8, 0.0).r - 0.5) * 0.10 * smoothstep(0.0, 0.10, h);
}

void vertex() {
	vec2 at = VERTEX.xz;
	deep = height(at);
	float dx = height(at + vec2(0.03, 0.0)) - deep;
	float dz = height(at + vec2(0.0, 0.03)) - deep;
	NORMAL = normalize(vec3(-dx, 0.03, -dz));
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
	VERTEX.y += deep;
	UV = at * 0.8;
}

void fragment() {
	if (deep < 0.012) {
		discard;
	}
	ALBEDO = texture(earth, UV).rgb * vec3(1.06, 1.16, 1.41);
	NORMAL_MAP = texture(earth_normal, UV).rgb;
	vec3 arm = texture(earth_arm, UV).rgb;
	AO = arm.r;
	ROUGHNESS = min(1.0, arm.g * 1.1);
	SPECULAR = 0.3;
}
