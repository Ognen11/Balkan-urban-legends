extends RefCounted
## Makes Terrain3D's own ground shader cheaper without changing the picture.
## It normally blends the paint of four neighbouring points for every pixel. Where all four have the same
## single paint, reading one gives the same colour. The blend towards the flat land around the level is
## also only worked out near the edge of a terrain region, because it is zero elsewhere.

const BLEND := " accumulate_material(base_ddx, base_ddy, TNB, weights[3], index[3], control[3], t_weights[3],"
const ONE_PAINT := """ uvec4 paint = control >> uvec4(7u);
 uint mixed = control[3] >> 14u & 0xFFu;
 if (bilerp && paint.x == paint.w && paint.y == paint.w && paint.z == paint.w
   && (mixed == 0u || mixed == 255u || texture_ids[3].x == texture_ids[3].y)
   && _texture_detile_array[texture_ids[3].x] == vec2(0.0) && _texture_detile_array[texture_ids[3].y] == vec2(0.0)) {
  weights[3] = 1.0;
  bilerp = false;
 }
"""
const EDGE := "if (_background_mode != 0u) {"
const NEAR_EDGE := "if (_background_mode != 0u && (index.z < 0 || min(index.x, index.y) < int(_region_size * 0.03) || max(index.x, index.y) > int(_region_size * 0.97))) {"


static func apply(terrain: Terrain3D) -> void:
	var material := terrain.material
	if material.shader_override_enabled or material.projection_enabled:
		return
	var code := RenderingServer.shader_get_code(material.get_shader_rid())
	if code.is_empty():  # headless, there is no renderer
		return
	if code.count(BLEND) != 1 or code.count(EDGE) != 1:
		push_warning("Terrain3D's ground shader has changed, so the lighter version is not used.")
		return
	var shader := Shader.new()
	shader.code = code.replace(BLEND, ONE_PAINT + BLEND).replace(EDGE, NEAR_EDGE)
	material.shader_override = shader
	material.shader_override_enabled = true
