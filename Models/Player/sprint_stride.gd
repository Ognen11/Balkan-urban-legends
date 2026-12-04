extends RefCounted

# Contact, drive, toe-off, heel recovery, knee drive, then prepare contact.
# Both rigs face +Z in skeleton space.
const THIGH := [46.0, 10.0, -25.0, -12.0, 63.0, 53.0]
const SHIN := [17.0, 30.0, 26.0, 102.0, 88.0, 35.0]
const ANKLE := [5.0, 0.0, -26.0, -15.0, 6.0, 8.0]


static func leg(phase: float) -> Vector3:
	var frame := fposmod(phase, 1.0) * THIGH.size()
	var a := floori(frame)
	var b := (a + 1) % THIGH.size()
	var t := smoothstep(0.0, 1.0, frame - a)
	return Vector3(-lerpf(THIGH[a], THIGH[b], t), lerpf(SHIN[a], SHIN[b], t),
		lerpf(ANKLE[a], ANKLE[b], t))


static func arm(phase: float) -> Vector2:
	var swing := cos(TAU * phase)
	return Vector2(-swing * 42.0, -91.0 + swing * 16.0)


static func pitch(rig: Skeleton3D, bone: int, degrees: float) -> Quaternion:
	var parent := rig.get_bone_global_rest(rig.get_bone_parent(bone)).basis
	var axis := (parent.inverse() * Vector3.RIGHT).normalized()
	return Quaternion(axis, deg_to_rad(degrees)) * rig.get_bone_rest(bone).basis.get_rotation_quaternion()
