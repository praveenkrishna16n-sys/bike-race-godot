"""Seat the rider on every bike: hands closed round the grips, boots on the footpegs, back leant as far as the reach needs.
The rider files are the simplified figure in one fixed pose and have no skeleton. Every point is looked up in the original
rigged figure by its texture coordinates, which gives its place on the standing figure and the bones it follows; the
skeleton is then posed afresh. The second set of texture coordinates keeps the point's height and side on the standing
figure, by which shaders/suit.gdshader paints the leathers. Safe to rerun. Rerun make_rider.gd and make_cards.gd after it.

usage: python3 tools/pose_riders.py rider_man.glb assets/bikes [GrandPrix ...]   (rider_man.glb: "Just man" by vrimen)
"""
import math, os, struct, sys
from dedupe_textures import read_glb, write_glb
from ready_bikes import WIDTH, accessor, cross, dot, sub

WIDTH.update(VEC4=4, MAT4=16)
HEIGHT = 1.78
SLIM = 0.22    # the figure's shoulders are drawn in by this much, or they hide the road from the camera behind
REACH = 0.93   # of a straight arm; further than this and the back leans until it is so

# metres; x forward, y up, last number out from the middle. seat: under the hips; grip: its inner and outer end;
# peg: middle of its top; lean: of the back, from upright; elbows and knees: how far they point outwards
RIDES = {
    "GrandPrix": dict(seat=(-0.31, 0.81), grip=((0.403, 0.882, 0.225), (0.362, 0.842, 0.338)), peg=(-0.307, 0.424, 0.200), lean=56, elbows=1.0, knees=0.5),
    "Superbike": dict(seat=(-0.33, 0.76), grip=((0.375, 0.835, 0.205), (0.307, 0.798, 0.321)), peg=(-0.324, 0.360, 0.245), lean=50, elbows=0.9, knees=0.45),
    "Naked": dict(seat=(-0.22, 0.85), grip=((0.302, 1.104, 0.240), (0.270, 1.090, 0.364)), peg=(-0.280, 0.336, 0.225), lean=22, elbows=0.9, knees=0.45),
    "Street": dict(seat=(-0.36, 0.78), grip=((0.198, 0.979, 0.177), (0.160, 0.979, 0.272)), peg=(-0.070, 0.294, 0.155), lean=12, elbows=0.6, knees=0.35),
    "Enduro": dict(seat=(-0.30, 0.96), grip=((0.249, 1.235, 0.318), (0.223, 1.235, 0.556)), peg=(-0.338, 0.354, 0.220), lean=14, elbows=1.2, knees=0.5),
    "Classic": dict(seat=(-0.35, 0.88), grip=((0.294, 1.077, 0.231), (0.243, 1.062, 0.387)), peg=(-0.174, 0.333, 0.225), lean=10, elbows=0.7, knees=0.4),
}
BAR = 0.017    # radius of a grip
HIPS = 0.45    # how much of the lean is in the hips; the back bends for the rest
FINGERS = ("Index", "Middle", "Ring", "Pinky")


def add(a, b, k=1.0): return tuple(x + y * k for x, y in zip(a, b))
def unit(a):
    n = math.hypot(*a)
    return tuple(x / n for x in a)


def mat(m, p): return tuple(dot(r, p) for r in m)
def mul(a, b): return tuple(tuple(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)) for i in range(3))
def flip(m): return tuple(zip(*m))


def frame(a, b):
    """Three axes: along a, then as near b as a right angle allows, then across both."""
    a = unit(a)
    c = unit(cross(a, b))
    return a, cross(c, a), c


def between(old, new):
    """The rotation that carries one frame onto another."""
    return mul(flip(new), old)


def spin(axis, angle):
    x, y, z = axis
    c, s = math.cos(angle), math.sin(angle)
    d = 1 - c
    return ((c + x * x * d, x * y * d - z * s, x * z * d + y * s), (y * x * d + z * s, c + y * y * d, y * z * d - x * s),
            (z * x * d - y * s, z * y * d + x * s, c + z * z * d))


class Figure:
    """The standing, rigged original, in the game's axes and metres."""
    def __init__(self, path):
        doc, blob = read_glb(path)
        skin = doc["skins"][0]
        short = lambda i: doc["nodes"][i]["name"].replace("Character3_", "").rsplit("_", 1)[0]
        self.names = [short(i) for i in skin["joints"]]
        up = {c: i for i, n in enumerate(doc["nodes"]) for c in n.get("children", [])}
        self.parent = {short(i): short(up[i]) for i in skin["joints"] if up.get(i) in skin["joints"]}
        self.surfaces = {}  # material -> [(places, normals, texture coordinates, bones, weights, triangles)]
        for n in doc["nodes"]:
            for p in doc["meshes"][n["mesh"]]["primitives"] if "mesh" in n and "skin" in n else []:
                at = {k: accessor(doc, blob, v) for k, v in p["attributes"].items()}
                index = accessor(doc, blob, p["indices"])
                self.surfaces.setdefault(doc["materials"][p["material"]]["name"], []).append(
                    (at["POSITION"], at["NORMAL"], at["TEXCOORD_0"], at["JOINTS_0"], at["WEIGHTS_0"], [index[i:i + 3] for i in range(0, len(index), 3)]))
        # every bone rests where the inverse of its bind matrix says; the skin shares that space
        rest = []
        for m in accessor(doc, blob, skin["inverseBindMatrices"]):
            r = tuple(tuple(m[c * 4 + k] for c in range(3)) for k in range(3))
            size = sum(x * x for x in r[0])
            rest.append(tuple(-dot(c, m[12:15]) / size for c in flip(r)))
        ys = [p[1] for parts in self.surfaces.values() for s in parts for p in s[0]]
        self.floor, self.size = min(ys), HEIGHT / (max(ys) - min(ys))
        self.rest = {n: self.place(p) for n, p in zip(self.names, rest)}
        self.arm = {n for n in self.names if any(k in n for k in ("Arm", "Hand"))}
        self.waist, self.neck = self.rest["Spine"][1], self.rest["LeftShoulder"][1]
        self.shoulder = self.rest["RightArm"][2]
        self.rest = {n: self.slim(p, 1.0 if n in self.arm else 0.0) for n, p in self.rest.items()}
        self.cells = {m: self.index(parts) for m, parts in self.surfaces.items()}

    def place(self, p):  # theirs: x to the rider's left, y up, z ahead
        return p[2] * self.size, (p[1] - self.floor) * self.size, -p[0] * self.size

    def slim(self, p, arm):
        k = min(max((p[1] - self.waist) / (self.neck - self.waist), 0.0), 1.0)
        return p[0], p[1], p[2] * (1 - SLIM * k) * (1 - arm) + (p[2] - math.copysign(SLIM * self.shoulder, p[2])) * arm

    CELL = 1 / 96

    def index(self, parts):
        cells = {}
        for s, part in enumerate(parts):
            for t in part[5]:
                u = [part[2][i] for i in t]
                for x in range(int(min(c[0] for c in u) / self.CELL) - 1, int(max(c[0] for c in u) / self.CELL) + 2):
                    for y in range(int(min(c[1] for c in u) / self.CELL) - 1, int(max(c[1] for c in u) / self.CELL) + 2):
                        cells.setdefault((x, y), []).append((s, t))
        return cells

    def find(self, material, uv, side):
        """Every place whose skin has this texture coordinate, this side of the body first: [(place, normal, bones)]."""
        hits = []
        for s, t in self.cells.get(material, {}).get((int(uv[0] / self.CELL), int(uv[1] / self.CELL)), ()):
            part = self.surfaces[material][s]
            (ax, ay), (bx, by), (cx, cy) = (part[2][i] for i in t)
            area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
            if abs(area) < 1e-12:
                continue
            v = ((uv[0] - ax) * (cy - ay) - (uv[1] - ay) * (cx - ax)) / area
            w = ((bx - ax) * (uv[1] - ay) - (by - ay) * (uv[0] - ax)) / area
            k = [min(max(q, 0.0), 1.0) for q in (1 - v - w, v, w)]
            k = [q / sum(k) for q in k]
            miss = math.dist(uv, [sum(q * part[2][i][n] for q, i in zip(k, t)) for n in (0, 1)])
            place = self.place([sum(q * part[0][i][n] for q, i in zip(k, t)) for n in range(3)])
            hits.append((miss, place, part, t, k))
        close = min((h[0] for h in hits), default=0) + 0.004
        hits.sort(key=lambda h: (h[1][2] * side < 0, h[0]))  # both halves of the body share one texture
        found = []
        for miss, place, part, t, k in hits:
            if miss > close or any(math.dist(place, f[0]) < 0.01 for f in found):
                continue
            n = [sum(q * part[1][i][c] for q, i in zip(k, t)) for c in range(3)]
            bones = {}
            for q, i in zip(k, t):
                for j, w in zip(part[3][i], part[4][i]):
                    if w * q > 0:
                        bones[self.names[j]] = bones.get(self.names[j], 0.0) + w * q
            total = sum(bones.values())
            found.append((place, (n[2], n[1], -n[0]), {b: w / total for b, w in bones.items()}))
        return found


def match(figure, doc, blob):
    """For every point of a rider file: its place on the standing figure, normal and bones. Where the texture is used
    twice, the place that keeps the distances to the neighbouring points is the right one."""
    spots, near, choices = [], {}, {}  # a spot is a place in the file; points on a seam share one
    for p in doc["meshes"][0]["primitives"]:
        name = doc["materials"][p["material"]]["name"]
        at = accessor(doc, blob, p["attributes"]["POSITION"])
        keys = [(name,) + tuple(round(c * 2e4) for c in q) for q in at]
        for key, q, uv in zip(keys, at, accessor(doc, blob, p["attributes"]["TEXCOORD_0"])):
            choices.setdefault(key, (q, []))[1].append(figure.find(name, uv, q[2]))
        index = accessor(doc, blob, p["indices"])
        for i in range(0, len(index), 3):
            t = [keys[j] for j in index[i:i + 3]]
            for a in t:
                near.setdefault(a, set()).update(b for b in t if b != a)
        spots.append(keys)
    best = {k: [f[0] if f else None for f in finds] for k, (_, finds) in choices.items()}
    for _ in range(12):
        for k, (here, finds) in choices.items():
            if any(len(f) > 1 for f in finds):
                around = [(b[0], math.dist(here, choices[n][0])) for n in near[k] for b in best[n] if b]
                best[k] = [min(f, key=lambda h: round(sorted(abs(math.dist(h[0], b) - d) for b, d in around)[len(around) // 2], 2)) if f else None for f in finds]
    skin = {}
    for k, found in best.items():
        found = [f for f in found if f]
        if found:
            bones = {}
            for f in found:
                for b, w in f[2].items():
                    bones[b] = bones.get(b, 0.0) + w / len(found)
            place = tuple(sum(f[0][c] for f in found) / len(found) for c in range(3))
            skin[k] = figure.slim(place, sum(w for b, w in bones.items() if b in figure.arm)), bones, [f and f[1] for f in best[k]]
    return spots, skin, choices


class Pose:
    """Where each bone's joint is, and how far it has turned from the standing figure."""
    def __init__(self, figure):
        self.f, self.turn, self.at = figure, {}, {}

    def joint(self, name):
        """A joint's place as its parent carries it."""
        if name not in self.at:
            up = self.f.parent.get(name)
            if up is None:
                return self.f.rest[name]
            self.at[name] = add(self.joint(up), mat(self.turned(up), sub(self.f.rest[name], self.f.rest[up])))
        return self.at[name]

    def turned(self, name):
        if name not in self.turn:
            up = self.f.parent.get(name)
            self.turn[name] = self.turned(up) if up else spin((0, 0, 1), 0.0)
        return self.turn[name]

    def skin(self, place, normal, bones):
        p, n = (0.0,) * 3, (0.0,) * 3
        for b, w in bones.items():
            r = self.turned(b)
            p = add(p, add(self.joint(b), mat(r, sub(place, self.f.rest[b]))), w)
            n = add(n, mat(r, normal), w)
        return p, unit(n)


def bend(a, c, la, lb, hint):
    """The knee or elbow between a and c, pointing towards hint."""
    d = sub(c, a)
    far = min(math.hypot(*d), (la + lb) * 0.9995)
    d = unit(d)
    along = (la * la - lb * lb + far * far) / (2 * far)
    n = unit(add(hint, d, -dot(hint, d)))
    return add(add(a, d, along), n, math.sqrt(max(la * la - along * along, 0.0)))


def limb(pose, upper, lower, end, target, hint):
    """Reach a joint chain to the target; its hinge follows the bend."""
    rest = pose.f.rest
    a, b, c = pose.joint(upper), rest[lower], rest[end]
    first, second = sub(b, rest[upper]), sub(c, b)
    mid = bend(a, target, math.hypot(*first), math.hypot(*second), hint)
    hinge, new = cross(first, second), cross(sub(mid, a), sub(target, mid))
    pose.turn[upper] = between(frame(first, hinge), frame(sub(mid, a), new))
    pose.turn[lower] = between(frame(second, hinge), frame(sub(target, mid), new))


def torso(figure, ride, lean):
    """Hips on the seat, the back bent forward to this angle, the head level."""
    pose = Pose(figure)
    pose.at["Hips"] = (ride["seat"][0], ride["seat"][1] + 0.1, 0.0)

    def back(extra):
        for name, k in (("Hips", 0.0), ("Spine", 1 / 3), ("Spine1", 2 / 3), ("Spine2", 1.0)):
            pose.turn[name] = spin((0, 0, 1), -(lean * HIPS + extra * k))
        for name in ("Spine", "Spine1", "Spine2", "Neck"):
            pose.at.pop(name, None)
        d = sub(pose.joint("Neck"), pose.joint("Hips"))
        return math.atan2(d[0], d[1])
    low, high = -1.0, 2.0
    for _ in range(40):
        extra = (low + high) / 2
        low, high = (extra, high) if back(extra) < lean else (low, extra)
    pose.turn["Neck"] = spin((0, 0, 1), -(lean * HIPS + extra) * 0.3)
    pose.turn["Head"] = spin((0, 0, 1), 0.0)
    return pose


def grasp(pose, side, ride):
    """Close one hand round its grip; returns how much of the arm's length that takes."""
    L, rest = ("Right", "Left")[side < 0], pose.f.rest
    inner, outer = ((x, y, z * side) for x, y, z in ride["grip"])
    along, bar = unit(sub(inner, outer)), add(inner, sub(outer, inner), 0.5)
    wrist = rest[L + "Hand"]
    knuckles = [rest[L + "Hand%s1" % f] for f in FINGERS]
    middle = tuple(sum(k) / 4 for k in zip(*knuckles))
    across = sub(knuckles[0], knuckles[3])                     # little finger to index finger
    old = frame(sub(middle, wrist), across)                    # hand axes: ahead, across, and out of the palm or the back
    palm = math.copysign(1.0, dot(old[2], sub(rest[L + "HandMiddle4"], middle)))
    a = pose.joint(L + "Arm")
    la = math.dist(rest[L + "Arm"], rest[L + "ForeArm"])
    lb = math.dist(rest[L + "ForeArm"], wrist)
    hint = (-0.35, -1.0, side * ride["elbows"])
    long = math.dist(middle, wrist)
    target = add(bar, (1, 0, 0), -long)
    for _ in range(8):  # the hand carries on the line of the forearm, which depends on where the wrist is
        ahead = unit(sub(target, bend(a, target, la, lb, hint)))
        ahead = unit(add(ahead, along, -dot(ahead, along)))
        new = frame(ahead, along)
        target = add(add(bar, new[0], -long * 0.88), new[2], -palm * (BAR + 0.017))
    limb(pose, L + "Arm", L + "ForeArm", L + "Hand", target, hint)
    hand = pose.turn[L + "Hand"] = between(old, new)
    # the forearm takes half of the hand's twist
    axis = unit(sub(target, pose.joint(L + "ForeArm")))
    q = mul(hand, flip(pose.turn[L + "ForeArm"]))
    twist = math.atan2(dot(axis, (q[2][1] - q[1][2], q[0][2] - q[2][0], q[1][0] - q[0][1])), q[0][0] + q[1][1] + q[2][2] - 1 + 1e-9)
    pose.turn[L + "ForeArm"] = mul(spin(axis, twist * 0.5), pose.turn[L + "ForeArm"])
    # fingers over the bar, thumb under it: each joint in turn is laid on a circle round the bar
    for finger, way in [(f, 1) for f in FINGERS] + [("Thumb", -1)]:
        ring = BAR + (0.0095 if way > 0 else 0.011)
        for j in (1, 2, 3):
            n = "%sHand%s%d" % (L, finger, j)
            here, bone = pose.joint(n), sub(rest[n[:-1] + str(j + 1)], rest[n])
            centre = add(bar, along, dot(sub(here, bar), along))
            out = sub(here, centre)
            far, step = math.hypot(*out), math.hypot(*bone)
            e = unit(out)
            f = cross(e, along)
            if dot(f, new[2]) * palm * way < 0 if j == 1 else dot(f, last) < 0:
                f = tuple(-x for x in f)
            if far > ring + step:      # too far to touch: straight at the bar's near side
                c = (far * far - ring * ring) / (2 * far) / step
            else:
                c = (far * far + step * step - ring * ring) / (2 * far * step)
            c = min(max(c, -1.0), 1.0)
            go = add(tuple(-x * c for x in e), f, math.sqrt(1 - c * c))
            pose.turn[n] = between(frame(bone, old[1]), frame(go, along))
            last = go
    return math.dist(a, target) / (la + lb)


def stand(pose, side, ride):
    """One boot on its peg."""
    L, rest = ("Right", "Left")[side < 0], pose.f.rest
    x, y, z = ride["peg"]
    ankle, toe = rest[L + "Foot"], rest[L + "ToeBase"]
    yaw = math.atan2((toe[2] - ankle[2]) * side, toe[0] - ankle[0])
    foot = mul(spin((0, 0, 1), -math.radians(14)), spin((0, 1, 0), side * (yaw - math.radians(9))))  # toes a little out and down
    sole = (ankle[0] * 0.3 + toe[0] * 0.7, 0.0, ankle[2] * 0.3 + toe[2] * 0.7)
    target = add((x, y, z * side), mat(foot, sub(ankle, sole)))
    limb(pose, L + "UpLeg", L + "Leg", L + "Foot", target, (1.0, 0.45, side * ride["knees"]))
    pose.turn[L + "Foot"] = foot


def ride_on(figure, ride):
    lean = math.radians(ride["lean"])
    while True:
        pose = torso(figure, ride, lean)
        reach = max(grasp(pose, side, ride) for side in (-1, 1))
        if reach < REACH or lean > 1.2:
            break
        lean += math.radians(0.5)
    for side in (-1, 1):
        stand(pose, side, ride)
    return pose, lean, reach


def main(source, folder, only):
    figure = Figure(source)
    for bike, ride in RIDES.items():
        if only and bike not in only:
            continue
        path = os.path.join(folder, "SM_Rider_%s.glb" % bike)
        doc, blob = read_glb(path)
        blob = bytearray(blob)
        pose, lean, reach = ride_on(figure, ride)
        spots, skin, _ = match(figure, doc, blob)
        turn = {}
        for keys, p in zip(spots, doc["meshes"][0]["primitives"]):
            places, normals = [], []
            for k in keys:
                turn[k] = turn.get(k, -1) + 1
                place, bones, faces = skin[k]
                q, n = pose.skin(place, faces[turn[k]] or faces[0], bones)
                places.append(q)
                normals.append(n)
            for kind, rows in (("POSITION", places), ("NORMAL", normals)):
                a = doc["accessors"][p["attributes"][kind]]
                v = doc["bufferViews"][a["bufferView"]]
                for i, row in enumerate(rows):
                    struct.pack_into("<3f", blob, v.get("byteOffset", 0) + a.get("byteOffset", 0) + i * (v.get("byteStride") or 12), *row)
                if kind == "POSITION":
                    a["min"], a["max"] = ([f(struct.unpack("f", struct.pack("f", r[c]))[0] for r in rows) for c in range(3)] for f in (min, max))
            if "TEXCOORD_1" not in p["attributes"]:
                p["attributes"]["TEXCOORD_1"] = len(doc["accessors"])
                doc["accessors"].append({"bufferView": len(doc["bufferViews"]), "componentType": 5126, "count": len(keys), "type": "VEC2"})
                doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": 8 * len(keys), "target": 34962})
                for k in keys:
                    blob += struct.pack("<2f", *skin[k][0][1:])
        head = next(n for n in doc["nodes"] if n.get("name") == "Head")
        head["translation"] = [round(c, 4) for c in add(pose.joint("Head"), (0.0, -0.15, 0.0))]  # the helmet hangs from the throat
        doc["buffers"][0]["byteLength"] = len(blob)
        write_glb(path, doc, bytes(blob))
        joints = ", ".join("Vector3(%.3f, %.3f, %.3f)" % tuple(c + 0.0 for c in pose.joint(n)) for n in ("Neck", "Hips", "RightUpLeg", "RightLeg", "RightFoot"))
        print("%-10s leans %.0f degrees, arms at %.0f%% of their length; for JOINTS in scripts/catalog.gd: [%s]" % (bike, math.degrees(lean), reach * 100, joints))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3:])
