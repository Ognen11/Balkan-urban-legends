# ---------------------------------------------------------------- choreography
# Camera cuts, then one row per limb: hand, grab, pull, snap, release, landing frame.
SHOT_FRAMES = [("Cam_Corner", 0), ("Cam_Front", 46), ("Cam_Beam", 94), ("Cam_Floor", 134), ("Cam_Front", 176),
               ("Cam_Hook", 216), ("Cam_Shelf", 276), ("Cam_Ceiling", 308)]
TEAR = {
    "LegL": dict(hand="L", grab=58, pull=62, snap=74, release=85, land=97),
    "ArmR": dict(hand="R", grab=103, pull=107, snap=117, release=126, land=138),
    "LegR": dict(hand="R", grab=144, pull=147, snap=158, release=168, land=181),
    "ArmL": dict(hand="L", grab=190, pull=193, snap=201, release=208, land=218),
    "Head": dict(hand="L", grab=225, pull=229, snap=244, release=269, land=281),
}
ORDER = ["LegL", "ArmR", "LegR", "ArmL", "Head"]
TORSO_RELEASE, TORSO_LAND = 293, 301
FLOAT_FROM = 304
V3 = Vector

# Baba Roga root: (x, y, heading). Heading 0 = facing -Y (towards the cauldron), -90 deg = facing the front camera.
ROOT = [(0, (0.62, 3.25, -0.10)), (30, (0.50, 1.98, -0.25)), (46, (0.55, 1.58, -1.50)), (58, (0.55, 1.55, -1.52)),
        (74, (0.57, 1.55, -1.45)), (98, (0.55, 1.58, -1.57)), (117, (0.55, 1.64, -1.70)), (134, (0.55, 1.58, -1.57)),
        (158, (0.55, 1.64, -1.68)), (180, (0.55, 1.58, -1.55)), (201, (0.57, 1.55, -1.42)), (222, (0.55, 1.56, -1.52)),
        (268, (0.55, 1.55, -1.45)), (288, (0.26, 1.55, -0.40)), (300, (0.04, 1.44, 0.0)), (END, (0.04, 1.42, 0.0))]


def root_state(f):
    x, y, h = sample(ROOT, f)
    z = -0.03 * abs(math.sin(math.pi * f / 10.0)) if f < 40 else 0.0
    for limb in TEAR.values():  # she sinks into every pull and rears up when it gives
        if limb["pull"] < f < limb["snap"] + 8:
            z -= 0.05 * math.sin(math.pi * (f - limb["pull"]) / (limb["snap"] + 8.0 - limb["pull"]))
    return x, y, z, h


def root_matrix(f):
    x, y, z, h = root_state(f)
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(h, 4, 'Z') @ Matrix.Diagonal((BABA_SCALE,) * 3 + (1,))


def baba_point(bone, f):
    return root_matrix(f) @ BR[bone].head_local


def plan_steps():
    """Feet stay planted until her body has moved off them, then take turns to catch up."""
    out = {"L": [(0, baba_point("Foot_L", 0), root_state(0)[3])], "R": [(0, baba_point("Foot_R", 0), root_state(0)[3])]}
    steps = {"L": [], "R": []}
    f, turn = 0, "R"
    while f < END - 10:
        for side in (turn, "L" if turn == "R" else "R"):
            _, pos, head = out[side][-1]
            ahead = min(END, f + 7)
            goal = baba_point("Foot_" + side, min(END, ahead + 4))
            if (goal - pos).length > 0.13 or abs(root_state(ahead)[3] - head) > 0.28:
                steps[side].append((f, f + 8, pos, goal, head, root_state(ahead)[3]))
                out[side].append((f + 8, goal, root_state(ahead)[3]))
                turn = "L" if side == "R" else "R"
                f += 7
                break
        f += 1
    return steps


STEPS = plan_steps()


def foot_state(side, f):
    pos, head = baba_point("Foot_" + side, 0), root_state(0)[3]
    for lift, plant, a, b, h0, h1 in STEPS[side]:
        if f >= plant:
            pos, head = b, h1
        elif f > lift:
            t = smooth((f - lift) / float(plant - lift))
            pos = a.lerp(b, t)
            pos.z += 0.10 * math.sin(math.pi * t)
            head = h0 + (h1 - h0) * t
    return pos, (Matrix.Rotation(head, 3, 'Z') @ BR["Foot_" + side].matrix_local.to_3x3()).to_quaternion()


# ---- the victim: solved by hand, bone by bone, so a limb can leave the body
GRIP = [(0, (0.16, 3.10, 0.98)), (30, (0.12, 1.95, 0.98)), (46, (-0.38, 1.93, 1.92)), (52, (-0.40, 1.93, 2.04)), (80, (-0.40, 1.93, 2.04)),
        (90, (-0.41, 1.62, 2.06)), (100, (-0.42, 1.32, 2.04)), (172, (-0.42, 1.32, 2.04)), (182, (-0.41, 1.62, 2.06)),
        (189, (-0.40, 1.92, 2.02)), (212, (-0.40, 1.92, 2.02)), (223, (-0.31, 1.78, 1.76)), (244, (-0.31, 1.78, 1.74)), (250, (-0.33, 1.82, 1.64)),
        (270, (-0.33, 1.82, 1.66)), (286, (-0.12, 0.98, 1.98)), (TORSO_RELEASE, (-0.02, 0.62, 1.94)), (TORSO_LAND, (0.0, 0.05, 1.05)), (307, (0.0, 0.0, 0.45)), (END, (0.0, 0.0, 0.45))]
HEADING = [(0, -3.10), (30, -3.05), (48, -1.62), (END, -1.57)]
LEAN = [(0, 0.98), (30, 0.95), (47, 0.05), (52, 0.0), (270, 0.0), (286, -0.25), (TORSO_RELEASE, -0.8), (TORSO_LAND, -1.5), (END, -1.5)]
ROLL = [(52, 0.0), (60, 0.0), (73, -0.30), (78, 0.26), (88, 0.0), (106, 0.0), (116, 0.20), (121, -0.24), (132, 0.0), (146, 0.0),
        (157, 0.32), (162, -0.26), (172, 0.0), (192, 0.0), (200, -0.22), (205, 0.24), (216, 0.0), (END, 0.0)]
N0 = VR["neck01"].head_local.copy()
OFFSET = Vector((0, 0, vic_loc.z))

LIMB = {
    "LegL": dict(root="upperleg01.L", seg1=["upperleg01.L", "upperleg02.L"], seg2=["lowerleg01.L", "lowerleg02.L"], tip="foot.L", grab=0.45),
    "LegR": dict(root="upperleg01.R", seg1=["upperleg01.R", "upperleg02.R"], seg2=["lowerleg01.R", "lowerleg02.R"], tip="foot.R", grab=0.45),
    "ArmL": dict(root="upperarm01.L", seg1=["upperarm01.L", "upperarm02.L"], seg2=["lowerarm01.L", "lowerarm02.L"], tip="wrist.L", grab=0.72),
    "ArmR": dict(root="upperarm01.R", seg1=["upperarm01.R", "upperarm02.R"], seg2=["lowerarm01.R", "lowerarm02.R"], tip="wrist.R", grab=0.72),
}
for d in LIMB.values():
    d["a"] = VR[d["root"]].head_local.copy()
    d["b"] = VR[d["seg2"][0]].head_local.copy()
    d["c"] = VR[d["tip"]].head_local.copy()
    d["l1"] = (d["b"] - d["a"]).length
    d["l2"] = (d["c"] - d["b"]).length
HEAD_ROOT = VR["neck02"].head_local.copy()
SKULL = Vector((0.0, -0.03, VR["head"].tail_local.z + 0.015))

# where the pulling hand drags each limb (world). The first point is wherever the limb is when she takes it.
PULL = {
    "LegL": [(66, (-0.36, 1.34, 1.10)), (74, (-0.32, 1.08, 1.26)), (79, (-0.28, 0.92, 1.62)), (85, (-0.34, 0.78, 1.95))],
    "ArmR": [(110, (-0.45, 2.02, 1.82)), (117, (-0.42, 2.22, 1.84)), (121, (-0.30, 2.38, 1.92)), (126, (-0.42, 1.88, 2.24))],
    "LegR": [(151, (-0.45, 1.78, 1.05)), (158, (-0.40, 1.98, 1.16)), (162, (-0.28, 2.22, 1.48)), (168, (-0.44, 1.82, 2.16))],
    "ArmL": [(196, (-0.44, 1.20, 1.80)), (201, (-0.40, 1.04, 1.82)), (204, (-0.36, 0.88, 1.88)), (208, (-0.32, 0.72, 2.00))],
    "Head": [(232, (-0.31, 1.74, 2.05)), (244, (-0.29, 1.68, 2.12)), (250, (-0.26, 1.46, 2.28)), (257, (-0.36, 1.32, 2.20)), (263, (-0.36, 1.32, 2.20)), (269, (-0.22, 1.02, 2.20))],
}
# which way the torn limb hangs from her hand just before she lets go (from its torn end to her hand)
SWING = {"LegL": (0.0, 0.35, 0.95), "ArmR": (0.1, 0.5, 0.9), "LegR": (0.05, 0.4, 0.95), "ArmL": (0.1, 0.45, 0.9)}
LANDING = {"LegL": (0.10, 0.05, 1.10), "ArmR": (0.05, -0.05, 1.10), "LegR": (-0.15, 0.05, 1.10), "ArmL": (0.20, 0.10, 1.10), "Head": (-0.15, 0.20, 1.12)}
ARC = {"LegL": 0.30, "ArmR": 0.62, "LegR": 0.55, "ArmL": 0.25, "Head": 0.22}
SPIN = {"LegL": 3.4, "ArmR": 5.0, "LegR": 3.6, "ArmL": 4.2, "Head": 3.0}
# (torn end, direction) of every limb adrift in the stew for the last shot
ADRIFT = {"LegL": ((-0.62, 0.22, 1.18), (0.80, -0.42, 0.03)), "ArmR": ((-0.36, 0.40, 1.06), (-0.25, 0.10, 0.95)),
          "LegR": ((0.62, 0.42, 1.17), (0.05, -0.95, 0.03)), "ArmL": ((0.10, 0.02, 1.21), (0.62, 0.10, 0.02)), "Head": ((0.04, 0.34, 1.13), None)}


def alive(f):
    """How hard he fights, 1 to 0."""
    return sample([(0, 1.0), (120, 1.0), (160, 0.75), (201, 0.6), (240, 0.45), (246, 0.0), (END, 0.0)], f)


def shudder(f):
    """A burst of thrashing around every tear."""
    return max([0.0] + [1.0 - abs(f - (t["snap"] + 3)) / 14.0 for t in TEAR.values() if abs(f - (t["snap"] + 3)) < 14 and f < 244])


def rot_between(a, b):
    return a.normalized().rotation_difference(b.normalized())


def two_bone(a, target, l1, l2, pole):
    """Directions of both halves of a limb reaching from a to target, bending towards pole."""
    d = target - a
    n = max(1e-5, d.length)
    u = d / n
    if n >= (l1 + l2) * 0.999:
        return u, u
    n = max(n, abs(l1 - l2) + 0.01)
    c = (l1 * l1 + n * n - l2 * l2) / (2 * l1 * n)
    s = math.sqrt(max(0.0, 1 - c * c))
    side = pole - u * pole.dot(u)
    side.normalize()
    knee = u * (l1 * c) + side * (l1 * s)
    return knee.normalized(), (u * n - knee).normalized()


class Victim:
    """All poses in armature space. `limbs` holds (torn end, dir1, dir2, base rotation) for each limb."""

    def __init__(self):
        self.cache = {}
        self.snap_rot = {}

    def torso(self, f):
        q = rz(sample(HEADING, f) + wobble(f, 0.7, 0.07) * alive(f)) @ rx(-sample(LEAN, f) + wobble(f, 1.1, 0.06, 1.0) * alive(f)) \
            @ ry(sample(ROLL, f) + wobble(f, 1.6, 0.05 + 0.08 * shudder(f)) * alive(f))
        spine = rx(-0.10 * shudder(f) + wobble(f, 2.2, 0.05) * alive(f)) if f < 244 else rx(0.12)
        rel = {"spine03": spine, "spine01": spine}
        g = V3(sample(GRIP, f)) - OFFSET
        m = {}
        pose_tree(m, Matrix.Translation((0, 0, 0)) @ q.to_matrix().to_4x4(), rel, ["root", "spine05", "spine04", "spine03", "spine02", "spine01", "neck01"])
        shift = Matrix.Translation(g - m["neck01"].translation)
        return q, rel, shift @ q.to_matrix().to_4x4()

    def free_target(self, name, f, q, socket):
        """Where a limb that is still his own is trying to go."""
        side = 1.0 if name.endswith("L") else -1.0
        a, s = alive(f), shudder(f)
        if name.startswith("Leg"):
            if f < 34:
                d = V3((0.10 * side, -0.62 + 0.10 * math.sin(f * 0.55 + side), -0.38 + 0.10 * math.sin(f * 0.8 + side * 2)))
            else:
                k = math.sin(f * (0.42 + 0.25 * s) + side * 1.5)
                d = V3((0.07 * side + 0.10 * s * math.sin(f * 0.9 + side), -0.05 - (0.14 + 0.18 * s) * a * (0.5 + k), -0.70 + 0.10 * a * abs(k) + 0.12 * s))
            return socket + q @ d, q @ V3((0.15 * side, -1, 0))
        neck = V3(sample(GRIP, f)) - OFFSET
        clutch = neck + q @ V3((0.09 * side, -0.10, -0.03)) + q @ V3((wobble(f, 3.0, 0.015, side), 0, wobble(f, 2.6, 0.02)))
        flail = socket + q @ V3((0.42 * side, -0.22 + 0.16 * math.sin(f * 0.9 + side), 0.05 + 0.24 * math.sin(f * 0.75 + side * 2)))
        t = min(1.0, s * 1.6)
        if f < 34:
            t = 0.35
        return clutch.lerp(flail, t), q @ V3((0.9 * side, 0.15, -0.6))

    def pull_target(self, name, f, start):
        return V3(sample([(TEAR[name]["grab"], tuple(start + OFFSET))] + PULL[name], f)) - OFFSET

    def limb(self, name, f, q, socket):
        """-> torn end, dir1, dir2, base rotation, hand point"""
        d, t = LIMB[name], TEAR[name]
        lg = d["l1"] + d["l2"] * d["grab"]
        if f < t["grab"]:
            target, pole = self.free_target(name, f, q, socket)
            u1, u2 = two_bone(socket, target, d["l1"], d["l2"], pole)
            return socket, u1, u2, q, socket + u1 * d["l1"] + u2 * (d["l2"] * d["grab"])
        if f <= t["snap"]:
            q0, _, m0 = self.torso(t["grab"])
            target, pole = self.free_target(name, t["grab"], q0, m0 @ d["a"])
            u1, u2 = two_bone(m0 @ d["a"], target, d["l1"], d["l2"], pole)
            start = m0 @ d["a"] + u1 * d["l1"] + u2 * (d["l2"] * d["grab"])
            hand = self.pull_target(name, f, start)
            strain = max(0.0, (f - t["pull"]) / float(t["snap"] - t["pull"]))
            reach = lg + 0.10 * strain ** 2 + 0.012 * strain * math.sin(f * 2.4)
            _, pole = self.free_target(name, f, q, socket)
            along = hand - socket
            if strain > 0.45 or along.length > lg:
                hand = socket + along.normalized() * (reach if along.length > lg or strain > 0.45 else along.length)
            u1, u2 = two_bone(socket, hand, d["l1"], d["l2"] * d["grab"], pole)
            torn = hand - u1 * d["l1"] - u2 * (d["l2"] * d["grab"])
            return torn, u1, u2, q, hand
        if name not in self.snap_rot:
            qs, _, ms = self.torso(t["snap"])
            self.snap_rot[name] = (qs, self.limb(name, t["snap"], qs, ms @ d["a"]))
        qs, (torn, u1, u2, _, h0) = self.snap_rot[name]

        def in_hand(g):
            hand = self.pull_target(name, g, h0)
            slip = 1.0 - smooth((g - t["snap"]) / 9.0)
            hand = hand + (h0 - self.pull_target(name, t["snap"], h0)) * slip
            k = smooth((g - t["snap"]) / float(t["release"] - t["snap"]))
            u = (u1.lerp(V3(SWING[name]), k)).normalized()
            u = (u + V3((0, 0.18 * math.sin((g - t["snap"]) * 0.8) * (1 - k * 0.5), 0))).normalized()
            return hand, u
        if f <= t["release"]:
            hand, u = in_hand(f)
            bend = 0.35 * smooth((f - t["snap"]) / 6.0)
            v = rx(bend) @ u
            return hand - u * d["l1"] - v * (d["l2"] * d["grab"]), u, v, qs, hand
        hand, u = in_hand(t["release"])
        if f < FLOAT_FROM:
            k = min(1.0, (f - t["release"]) / float(t["land"] - t["release"]))
            p = hand.lerp(V3(LANDING[name]) - OFFSET, k) + V3((0, 0, 4 * ARC[name] * k * (1 - k)))
            p.z -= max(0.0, f - t["land"]) * 0.16
            p.z = max(p.z, -1.6)
            turn = rx(SPIN[name] * (f - t["release"]) / float(t["land"] - t["release"]))
            u, v = turn @ u, turn @ (rx(0.35) @ u)
            return p - u * d["l1"] - v * (d["l2"] * d["grab"]), u, v, qs, p
        a, u = ADRIFT[name]
        u = (V3(u) + V3((0, 0, wobble(f, 0.5, 0.04, len(name))))).normalized()
        v = (u + V3((0.0, 0.25, 0.12))).normalized()
        a = V3(a) - OFFSET + V3((0, 0, wobble(f, 0.6, 0.012, a[0] * 9)))
        return a, u, v, qs, a

    def head(self, f, neck_m):
        """-> matrix that carries neck02 and everything above it, hand point"""
        t = TEAR["Head"]
        seat = neck_m
        up = (seat.to_3x3() @ V3((0, 0, 1))).normalized()
        if f < t["grab"]:
            return None, seat @ SKULL
        lh = (SKULL - HEAD_ROOT).length
        base = seat.to_quaternion()
        if f <= t["snap"]:
            strain = max(0.0, (f - t["pull"]) / float(t["snap"] - t["pull"]))
            twist = 0.75 * math.sin(strain * math.pi * 2.5) * smooth(strain * 2)
            tip = rx(-0.25 * strain)
            q = base @ rz(twist) @ tip
            root = seat @ HEAD_ROOT + up * (0.10 * strain ** 2)
        else:
            qs, hs = self.snap_head()
            hand = self.pull_target("Head", f, hs)
            slip = 1.0 - smooth((f - t["snap"]) / 9.0)
            hand = hand + (hs - self.pull_target("Head", t["snap"], hs)) * slip
            face_out = rz(-1.57 + 0.5) @ ry(0.22 * math.sin((f - 244) * 0.5) * (1.0 - smooth((f - 244) / 26.0)))
            q = qs.slerp(face_out, smooth((f - t["snap"]) / 10.0))
            if f > t["release"]:
                hand = self.pull_target("Head", t["release"], hs)
                if f < FLOAT_FROM:
                    k = min(1.0, (f - t["release"]) / float(t["land"] - t["release"]))
                    p = hand.lerp(V3(LANDING["Head"]) - OFFSET, k) + V3((0, 0, 4 * ARC["Head"] * k * (1 - k)))
                    p.z = max(-1.4, p.z - max(0, f - t["land"]) * 0.16)
                    q = rx(SPIN["Head"] * k) @ q
                    hand = p
                else:
                    q = rz(0.35 + wobble(f, 0.3, 0.08)) @ rx(-1.38 + wobble(f, 0.45, 0.06))
                    root = V3(ADRIFT["Head"][0]) - OFFSET + V3((0, 0, wobble(f, 0.6, 0.012)))
                    hand = root + q @ (SKULL - HEAD_ROOT)
            root = hand - q @ (SKULL - HEAD_ROOT)
        m = Matrix.Translation(root) @ q.to_matrix().to_4x4() @ Matrix.Translation(-HEAD_ROOT)
        return m, m @ SKULL

    def snap_head(self):
        if "Head" not in self.snap_rot:
            s = self.solve(TEAR["Head"]["snap"])
            self.snap_rot["Head"] = (s["headq"], s["hands"]["Head"])
        return self.snap_rot["Head"]

    def solve(self, f):
        if f in self.cache:
            return self.cache[f]
        q, rel, body = self.torso(f)
        m = {}
        rel = dict(rel)
        if f < TEAR["Head"]["grab"] or f <= TEAR["Head"]["snap"]:
            fade = 1.0 - smooth((f - TEAR["Head"]["grab"] + 4) / 5.0)
            rel["neck01"] = rx(-0.10 * fade)
            rel["head"] = rx(sample([(0, 0.1), (40, -0.2), (END, -0.25)], f) * fade) @ rz(wobble(f, 1.9, 0.16 + 0.25 * shudder(f)) * alive(f) * fade)
        rel["jaw"] = rx(sample([(0, 0.20), (56, 0.28), (64, 0.45), (END, 0.45)], f) + 0.16 * shudder(f) + wobble(f, 5.0, 0.04) * alive(f))
        pose_tree(m, body, rel, None)
        out = {"m": m, "hands": {}, "limbs": {}}
        for name, d in LIMB.items():
            parent = m[VR[d["root"]].parent.name]
            socket = parent @ VR[d["root"]].parent.matrix_local.inverted() @ d["a"]
            torn, u1, u2, base, hand = self.limb(name, f, q, socket)
            q1 = rot_between(base @ (d["b"] - d["a"]), u1) @ base
            q2 = rot_between(q1 @ (d["c"] - d["b"]), u2) @ q1
            knee = torn + u1 * d["l1"]
            for b in d["seg1"]:
                m[b] = Matrix.Translation(torn) @ q1.to_matrix().to_4x4() @ Matrix.Translation(-d["a"]) @ VR[b].matrix_local
            for b in d["seg2"]:
                m[b] = Matrix.Translation(knee) @ q2.to_matrix().to_4x4() @ Matrix.Translation(-d["b"]) @ VR[b].matrix_local
            out["hands"][name] = hand + OFFSET
            out["limbs"][name] = (torn + OFFSET, u1)
        neck_m = m["neck01"] @ VR["neck01"].matrix_local.inverted()
        head_m, skull = self.head(f, neck_m)
        if head_m is not None:
            m["neck02"] = head_m @ VR["neck02"].matrix_local
            out["headq"] = head_m.to_quaternion()
        out["hands"]["Head"] = skull if f > TEAR["Head"]["snap"] else skull
        out["skull"] = skull + OFFSET
        self.cache[f] = out
        return out


VIC_ORDER = []


def _walk(b):
    VIC_ORDER.append(b.name)
    for c in b.children:
        _walk(c)


for _b in vic.data.bones:
    if _b.parent is None:
        _walk(_b)


def pose_tree(m, body, rel, only):
    """Forward kinematics: `rel` turns a bone about its own head, in rest-pose axes."""
    for name in (only or VIC_ORDER):
        b = VR[name]
        rest = b.matrix_local
        base = body @ rest if b.parent is None else m[b.parent.name] @ b.parent.matrix_local.inverted() @ rest
        if name in rel:
            base = base @ arm_quat(vic, name, rel[name]).to_matrix().to_4x4()
        m[name] = base


man = Victim()
KEYED = ["root", "spine03", "spine01", "neck01", "neck02", "head", "jaw"] + [b for d in LIMB.values() for b in d["seg1"] + d["seg2"]]


def key_victim():
    prev = {}
    for f in range(0, END + 1):
        m = man.solve(f)["m"]
        for name in KEYED:
            b, pb = VR[name], vic.pose.bones[name]
            rest = b.matrix_local
            base = rest if b.parent is None else m[b.parent.name] @ b.parent.matrix_local.inverted() @ rest
            loc, q, _ = (base.inverted() @ m[name]).decompose()
            if name in prev and q.dot(prev[name]) < 0:
                q = -q
            prev[name] = q
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=f)
            if name in ("root", "neck02") or name in [d["root"] for d in LIMB.values()]:
                pb.location = loc
                pb.keyframe_insert("location", frame=f)
    linear_all(vic)
    for fc in iter_fcurves(vic.animation_data.action):  # no gliding into the last shot
        for kp in fc.keyframe_points:
            if kp.co[0] in (FLOAT_FROM - 1,):
                kp.interpolation = 'CONSTANT'


# ---- Baba Roga
SPINE = [(0, 0.12), (30, 0.12), (46, 0.02), (58, 0.20), (64, 0.12), (74, -0.08), (80, -0.16), (92, 0.0), (107, 0.05), (117, -0.10), (122, -0.16), (134, 0.02), (144, 0.24),
         (147, 0.14), (158, -0.02), (163, -0.16), (176, 0.0), (193, 0.04), (201, -0.10), (212, 0.02), (225, 0.12), (238, 0.08), (244, 0.0), (252, -0.06),
         (269, -0.05), (276, 0.0), (292, 0.12), (303, 0.05), (316, 0.35), (END, 0.38)]
CHEST = [(f, v * 1.1) for f, v in SPINE]
TWIST = [(46, 0.0), (62, 0.10), (74, 0.24), (85, 0.20), (96, 0.0), (107, -0.10), (117, -0.26), (126, 0.05), (147, -0.12), (158, -0.26), (168, 0.05),
         (182, 0.0), (193, 0.10), (201, 0.24), (210, 0.15), (222, 0.12), (244, 0.22), (269, 0.18), (276, 0.0), (END, 0.0)]
JAW = [(0, 0.10), (62, 0.12), (74, 0.42), (84, 0.12), (107, 0.12), (117, 0.42), (126, 0.12), (147, 0.12), (158, 0.44), (168, 0.12), (201, 0.40), (210, 0.12),
       (229, 0.15), (244, 0.48), (252, 0.15), (260, 0.40), (268, 0.15), (330, 0.08), (346, 0.55), (END, 0.62)]
# what she looks at: a limb, the camera ahead, or a point
LOOK = [(0, (0.4, 0.0, 1.3)), (30, (0.3, 0.0, 1.3)), (50, "skull"), (58, "LegL"), (80, "LegL"), (90, "skull"), (102, "ArmR"), (128, "ArmR"),
        (138, "skull"), (146, "LegR"), (170, "LegR"), (182, "skull"), (190, "ArmL"), (210, "ArmL"), (222, "skull"), (244, "skull"), (269, "skull"), (278, (0.0, 0.2, 1.3)), (END, (0.0, 0.2, 1.3))]
STARE = [(0, 0.0), (314, 0.0), (330, 1.0), (END, 1.0)]


def look_point(what, f):
    if isinstance(what, str):
        s = man.solve(f)
        return s["skull"] if what == "skull" else s["hands"][what]
    return V3(what)


def blend_modes(keys, f, fn):
    if f <= keys[0][0]:
        return fn(keys[0][1], f)
    for (f0, a), (f1, b) in zip(keys, keys[1:]):
        if f <= f1:
            if a == b:
                return fn(a, f)
            return mix(fn(a, f), fn(b, f), smooth((f - f0) / float(f1 - f0)))
    return fn(keys[-1][1], f)


def mix(a, b, t):
    if isinstance(a, tuple):
        return tuple(mix(x, y, t) for x, y in zip(a, b))
    if isinstance(a, Quaternion):
        return a.slerp(b if a.dot(b) >= 0 else -b, t)
    if isinstance(a, Vector):
        return a.lerp(b, t)
    return a + (b - a) * t


HAND_KEYS = {
    "R": [(0, "hold"), (90, "hold"), (96, (-0.30, 2.05, 1.70)), (103, "ArmR"), (126, "ArmR"), (134, (-0.35, 1.95, 1.60)), (144, "LegR"), (168, "LegR"),
          (174, (-0.35, 1.85, 2.05)), (182, "hold"), (212, "hold"), (221, "back"), (TORSO_RELEASE, "back"), (300, (-0.15, 0.62, 1.72)), (316, "rim"), (END, "rim")],
    "L": [(0, (0.95, 2.75, 1.10)), (30, (0.80, 1.55, 1.15)), (48, (-0.15, 1.20, 1.45)), (58, "LegL"), (85, "LegL"), (90, "hold"), (182, "hold"), (190, "ArmL"),
          (208, "ArmL"), (215, (-0.25, 1.20, 2.05)), (225, "Head"), (269, "Head"), (276, (-0.10, 0.90, 1.95)), (286, "push"), (296, "push"), (303, (0.35, 0.70, 1.70)), (316, "rim"), (END, "rim")],
}
CURL = {
    "R": [(0, 0.45), (90, 0.45), (95, -0.25), (101, -0.25), (105, 0.45), (125, 0.45), (128, -0.35), (142, -0.25), (146, 0.45), (167, 0.45), (170, -0.35), (179, -0.2),
          (183, 0.45), (212, 0.45), (215, 0.0), (222, 0.45), (292, 0.45), (295, -0.35), (316, 0.25), (END, 0.25)],
    "L": [(0, 0.0), (48, -0.2), (56, -0.3), (60, 0.5), (84, 0.5), (87, -0.3), (91, 0.45), (182, 0.45), (186, -0.3), (192, 0.5), (207, 0.5), (210, -0.35), (222, -0.35), (227, 0.35), (268, 0.35),
          (271, -0.35), (300, -0.2), (316, 0.25), (END, 0.25)],
}


def hand_frame(side):
    a = BR["Middle1_" + side].tail_local - BR["Hand_" + side].head_local
    k = BR["Little1_" + side].head_local - BR["Index1_" + side].head_local
    return frame3(a, k)


def frame3(a, k):
    a = a.normalized()
    k = (k - a * k.dot(a)).normalized()
    n = a.cross(k)
    return Matrix((a, k, n)).transposed()


REST_FRAME = {s: hand_frame(s) for s in "LR"}
PALM = 0.125


def hand_goal(side):
    def fn(mode, f):
        s = man.solve(f)
        heading = root_state(f)[3]
        turn = Matrix.Rotation(heading, 3, 'Z')
        shoulder = root_matrix(f) @ BR["UpperArm_" + side].head_local
        body = s["m"]["spine01"].to_3x3() @ VR["spine01"].matrix_local.to_3x3().inverted()
        neck = V3(sample(GRIP, f))
        if mode == "hold":
            p = neck + body @ V3((0, 0.035, 0.03))
            a, k = p - shoulder, body @ V3((0, 0, 1))
        elif mode == "back":
            p = neck + body @ V3((-0.07, 0.10, -0.10))
            a, k = p - shoulder, body @ V3((0.4, 0, 1))
        elif mode == "push":
            p = neck + body @ V3((0.12, 0.06, -0.20))
            a, k = p - shoulder, V3((0, 0, 1))
        elif mode == "rim":
            p = V3((0.50 if side == "L" else -0.50, 0.80, 1.42))
            a, k = V3((0, -1, -0.5)), V3((1, 0, 0))
        elif mode == "Head":
            p = s["skull"]
            a, k = V3((-0.75, 0.10, -0.62)), V3((0, 1, 0.1))
        elif isinstance(mode, str):
            p = s["hands"][mode]
            a, k = p - shoulder, s["limbs"][mode][1]
        else:
            p = V3(mode)
            a, k = p - shoulder, turn @ REST_FRAME[side].col[1]
        ref = turn @ REST_FRAME[side]
        if frame3(a, k).col[1].dot(ref.col[1]) < 0:
            k = -k
        rot = (frame3(a, k) @ REST_FRAME[side].inverted()).to_quaternion()
        return p - a.normalized() * PALM, rot
    return fn


def key_track_all(obj, f):
    obj.keyframe_insert("location", frame=f)
    obj.keyframe_insert("rotation_quaternion", frame=f)


def setup_baba():
    frames = list(range(0, END + 1))
    for f in frames:
        x, y, z, h = root_state(f)
        baba_root.location = (x, y, z)
        baba_root.rotation_euler = (0, 0, h)
        baba_root.keyframe_insert("location", frame=f)
        baba_root.keyframe_insert("rotation_euler", frame=f)
    linear_all(baba_root)
    for f in frames:
        h = root_state(f)[3]
        bend = sample(SPINE, f)
        key_bone_rot(baba, "Spine", f, rz(sample(TWIST, f) * 0.5) @ rx(bend))
        key_bone_rot(baba, "Chest", f, rz(sample(TWIST, f) * 0.6 + wobble(f, 0.8, 0.02)) @ rx(sample(CHEST, f)))
        face = root_matrix(f) @ V3((0, -0.35, 1.42))
        d = Matrix.Rotation(-h, 3, 'Z') @ (blend_modes(LOOK, f, look_point) - face)
        yaw = max(-1.1, min(1.1, math.atan2(d.x, -d.y))) - sample(TWIST, f)
        pitch = max(-0.5, min(0.55, math.atan2(-d.z, math.hypot(d.x, d.y)))) - bend * 1.5
        stare = sample(STARE, f)
        shake = 0.16 * math.sin(f * 1.3) * max([0.0] + [1.0 - abs(f - t["snap"]) / 7.0 for t in TEAR.values() if abs(f - t["snap"]) < 7])
        neck = rz(yaw * 0.4) @ rx(pitch * 0.35)
        head = rz(yaw * 0.6 + shake) @ rx(pitch * 0.65)
        up_neck, up_head = rx(-0.65), ry(0.3 * sample([(0, 0.0), (330, 0.0), (344, 1.0), (END, 1.0)], f)) @ rx(-0.95)
        key_bone_rot(baba, "Neck", f, neck.slerp(up_neck, stare))
        key_bone_rot(baba, "Head", f, head.slerp(up_head, stare))
        jaw = baba.pose.bones["Jaw"]
        jaw.rotation_quaternion = rx(sample(JAW, f) + (wobble(f, 7.0, 0.04) if f > 340 else 0.0))
        jaw.keyframe_insert("rotation_quaternion", frame=f)
        for side in "LR":
            curl = sample(CURL[side], f)
            for finger in ("Index", "Middle", "Ring", "Little", "Thumb"):
                d1 = BR[finger + "1_" + side].vector
                d3 = BR[finger + "3_" + side].vector
                axis = d1.cross(d3).normalized()
                for i in "123":
                    key_bone_rot(baba, finger + i + "_" + side, f, Quaternion(axis, curl * (0.5 if finger == "Thumb" else 1.0)))
    for side in ("L", "R"):
        t = empty("FootT_" + side)
        t.rotation_mode = 'QUATERNION'
        goal = hand_goal(side)
        w = empty("IK_Hand" + side)
        w.rotation_mode = 'QUATERNION'
        last = None
        for f in frames:
            t.location, t.rotation_quaternion = foot_state(side, f)
            key_track_all(t, f)
            loc, rot = blend_modes(HAND_KEYS[side], f, goal)
            r = (rot.to_matrix() @ BR["Hand_" + side].matrix_local.to_3x3()).to_quaternion()
            if last is not None and r.dot(last) < 0:
                r = -r
            last = r.copy()
            w.location, w.rotation_quaternion = loc, r
            key_track_all(w, f)
        for bone, target in (("Foot_" + side, t), ("Hand_" + side, w)):
            cr = baba.pose.bones[bone].constraints.new('COPY_ROTATION')
            cr.target = target
        ik(baba, "Shin_" + side, t, 2)
        ik(baba, "Forearm_" + side, w, 2)
    linear_all(baba)


def ik(rig, bone, target, chain):
    c = rig.pose.bones[bone].constraints.new('IK')
    c.target = target
    c.chain_count = chain
    c.use_tail = True


def reach_report():
    for side in "LR":
        bad = []
        for f in range(0, END + 1, 4):
            scene.frame_set(f)
            tail = baba.matrix_world @ baba.pose.bones["Forearm_" + side].tail
            gap = (tail - bpy.data.objects["IK_Hand" + side].matrix_world.translation).length
            if gap > 0.05:
                bad.append("%d:%.2f" % (f, gap))
        print("INFO_REACH", side, " ".join(bad))


def bake(rig):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='POSE')
    bpy.ops.pose.select_all(action='SELECT')
    bpy.ops.nla.bake(frame_start=0, frame_end=END, step=1, only_selected=True, visual_keying=True,
                     clear_constraints=True, use_current_action=True, bake_types={'POSE'})
    bpy.ops.object.mode_set(mode='OBJECT')


