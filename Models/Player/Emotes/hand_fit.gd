extends RefCounted
## Keeps the first-person hand on the outside of what it touches: measures against the triangles of the
## thing itself. All lines and points are in the space of the hand (fingers along +Y, palm facing +Z).

const Arm := preload("res://Models/Player/Emotes/first_person_arm.gd")
## From the middle of a finger to its skin, and from the middle of the hand to the palm.
const FLESH := 0.007
const PALM_SKIN := 0.016
const FINGERTIP := 0.020
const STEPS := 8
## TriangleMesh overlooks small triangles on short lines (it takes the product of their sizes for zero), so
## everything is measured this much bigger.
const MAGNIFIED := 100.0

static var _triangles: Dictionary[Mesh, TriangleMesh] = {}


## What the hand is measured against, for clears() and the others.
static func solids_of(parts: Array) -> Array:
	var solids := []
	for part: MeshInstance3D in parts:
		if part.mesh and part.is_visible_in_tree():
			if not _triangles.has(part.mesh):
				_triangles[part.mesh] = _magnified(part.mesh)
			if _triangles[part.mesh]:
				solids.append([_triangles[part.mesh], part])
	return solids


static func _magnified(mesh: Mesh) -> TriangleMesh:
	var faces := Transform3D(Basis.from_scale(Vector3.ONE * MAGNIFIED)) * mesh.get_faces()
	var triangles := TriangleMesh.new()
	return triangles if triangles.create_from_faces(faces) else null


## From the space of the hand to that of a solid's triangles.
static func _to_solid(solid: Array, hand: Transform3D) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * MAGNIFIED)) * (solid[1] as Node3D).global_transform.affine_inverse() * hand


## Lines through the hand as its fingers are bent now, `skin` metres toward the palm side. Pairs of points;
## three per finger in the order of Arm.DIGITS, then the palm.
static func lines_of(rig: Skeleton3D, skin := 0.0) -> PackedVector3Array:
	var lines := PackedVector3Array()
	for digit in Arm.DIGITS:
		var joints: Array[int] = []
		for joint in 3:
			joints.append(rig.find_bone(digit + str(joint)))
		for joint in 3:
			var bone := joints[joint]
			var pose := rig.get_bone_global_pose(bone)
			var turn := pose.basis.orthonormalized() * rig.get_bone_global_rest(bone).basis.orthonormalized().inverse()
			var end: Vector3
			if joint < 2:
				end = rig.get_bone_global_pose(joints[joint + 1]).origin
			else:
				end = pose.origin + turn * rig.get_bone_global_rest(joints[1]).origin.direction_to(rig.get_bone_global_rest(bone).origin) * FINGERTIP
			var inward := turn * Vector3.BACK * skin
			lines.append_array([pose.origin + inward, end + inward])
	for knuckle in ["Index0", "Middle0", "Little0"]:
		var inward := Vector3.BACK * skin
		lines.append_array([inward, rig.get_bone_global_rest(rig.find_bone(knuckle)).origin + inward])
	return lines


static func crosses(solids: Array, hand: Transform3D, from: Vector3, to: Vector3) -> bool:
	for solid in solids:
		if is_instance_valid(solid[1]):
			var at := _to_solid(solid, hand)
			if not (solid[0] as TriangleMesh).intersect_segment(at * from, at * to).is_empty():
				return true
	return false


static func clears(solids: Array, hand: Transform3D, lines: PackedVector3Array, moved := Vector3.ZERO) -> bool:
	for i in range(0, lines.size(), 2):
		if crosses(solids, hand, lines[i] + moved, lines[i + 1] + moved):
			return false
	return true


## The shortest way back out of `solids` for a hand at `hand`, starting from the way it already makes.
static func way_out(solids: Array, hand: Transform3D, lines: PackedVector3Array, so_far: Vector3) -> Vector3:
	if clears(solids, hand, lines, so_far):
		return so_far
	for step in range(1, 13):
		for way: Vector3 in [Vector3.DOWN, Vector3.FORWARD, Vector3(0, -0.7, -0.7)]:
			var moved := so_far + way * step * 0.01
			if clears(solids, hand, lines, moved):
				return moved
	return so_far


## How far in front of the palm the surface of `solids` begins, seen from the hand at `hand`; NAN if it isn't there.
static func surface_before_palm(solids: Array, hand: Transform3D) -> float:
	var nearest := NAN
	for x in [-0.02, 0.0, 0.02]:
		for y in [0.045, 0.07, 0.095]:
			for solid in solids:
				if not is_instance_valid(solid[1]):
					continue
				var at := _to_solid(solid, hand)
				var hit: Dictionary = solid[0].intersect_segment(at * Vector3(x, y, -0.4), at * Vector3(x, y, 0.4))
				if not hit.is_empty():
					var depth: float = (at.affine_inverse() * (hit.position as Vector3)).z
					nearest = depth if is_nan(nearest) else minf(nearest, depth)
	return nearest


## Closes straight fingers toward `closed`, each joint only until it meets `solids`, and swings the thumb aside
## when it is in the way. Returns {pose, swing} for Arm.bend_fingers().
static func close_around(rig: Skeleton3D, solids: Array, hand: Transform3D, closed: Array, swing: float) -> Dictionary:
	var pose := []
	for digit in 5:
		pose.append(Vector3.ZERO)
	var thumb_swing := swing
	for step in 16:
		Arm.bend_fingers(rig, pose, thumb_swing)
		if _digit_clears(rig, solids, hand, 4, 0):
			break
		# A little to this side, a little to the other, and further each time.
		thumb_swing = swing + (step / 2 + 1) * 0.12 * (1.0 if step % 2 == 0 else -1.0)
	for joint in 3:
		var stopped := [false, false, false, false, false]
		for step in range(1, STEPS + 1):
			var before := pose.duplicate()
			for digit in 5:
				if not stopped[digit]:
					var bend: Vector3 = pose[digit]
					bend[joint] = closed[digit][joint] * step / STEPS
					pose[digit] = bend
			Arm.bend_fingers(rig, pose, thumb_swing)
			for digit in 5:
				if not stopped[digit] and not _digit_clears(rig, solids, hand, digit, joint):
					pose[digit] = before[digit]
					stopped[digit] = true
	return {pose = pose, swing = thumb_swing}


static func _digit_clears(rig: Skeleton3D, solids: Array, hand: Transform3D, digit: int, joint: int) -> bool:
	for skin in [0.0, FLESH]:
		var lines := lines_of(rig, skin)
		for part in range(joint, 3):
			var line := (digit * 3 + part) * 2
			if crosses(solids, hand, lines[line], lines[line + 1]):
				return false
	return true
