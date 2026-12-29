extends RefCounted
## The true height of the Terrain3D ground at a point.
##
## Terrain3DData.get_height() does not interpolate on this map (vertex spacing 1.46 m): it returns the height of
## one corner for the whole grid square. On flat ground that is right, on the mountain slopes it is up to 1.2 m
## off, mostly too high, which left the grass, plants and loose rocks hanging in the air (found Dec 28, 2026).
## This reads the four corners of the square and blends them, which matches the drawn ground and its collision.
##
## Returns NAN outside the terrain, like get_height().

## Just inside the square, so that rounding never picks the neighbouring corner.
const INSIDE := 0.01


static func at(terrain: Object, point: Vector3) -> float:
	var spacing: float = terrain.vertex_spacing
	var data: Object = terrain.data
	var x := point.x / spacing
	var z := point.z / spacing
	var column := floorf(x)
	var row := floorf(z)
	x -= column
	z -= row
	var left := (column + INSIDE) * spacing
	var near := (row + INSIDE) * spacing
	var a: float = data.get_height(Vector3(left, 0.0, near))
	var b: float = data.get_height(Vector3(left + spacing, 0.0, near))
	var c: float = data.get_height(Vector3(left, 0.0, near + spacing))
	var d: float = data.get_height(Vector3(left + spacing, 0.0, near + spacing))
	return lerpf(lerpf(a, b, x), lerpf(c, d, x), z)
