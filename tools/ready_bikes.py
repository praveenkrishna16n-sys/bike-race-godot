"""Put the downloaded bikes in riding order. Each is three files: frame, front wheel, rear wheel.
 - A wheel gets everything that turns with it (the first split left most rims, spokes and tyre blocks on the frame),
   and turns about its true middle: "front" and "rear" in scripts/catalog.gd are rewritten to match.
 - Stands are taken off; a bike that was modelled leaning on one is stood up, and turned handlebars are set straight.
 - Texture coordinates no material uses are dropped.
Bikes it has done before are left alone. Rerun make_rider.gd and make_cards.gd after it.

usage: python3 tools/ready_bikes.py assets/bikes scripts/catalog.gd
"""
import math, os, re, struct, sys
from dedupe_textures import read_glb, write_glb
from drop_helmet import texture_refs

FORMAT = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}
STANDS = ("Superbike", "Street", "Classic")


def dot(a, b): return sum(x * y for x, y in zip(a, b))
def sub(a, b): return tuple(x - y for x, y in zip(a, b))
def cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def turn(p, axis, angle):
    """p turned about an axis through the origin."""
    c, s, k, d = math.cos(angle), math.sin(angle), cross(axis, p), dot(axis, p) * (1 - math.cos(angle))
    return tuple(p[i] * c + k[i] * s + axis[i] * d for i in range(3))


def accessor(doc, blob, index):
    a = doc["accessors"][index]
    v = doc["bufferViews"][a["bufferView"]]
    n = WIDTH[a["type"]]
    form = "<%d%s" % (n, FORMAT[a["componentType"]])
    step = v.get("byteStride") or struct.calcsize(form)
    start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    rows = [struct.unpack_from(form, blob, start + i * step) for i in range(a["count"])]
    return [r[0] for r in rows] if n == 1 else rows


class Piece:
    """Triangles joined by shared points: a spoke, a tyre, a fairing."""
    def __init__(self, tris, points):
        self.tris = tris
        self.ids = sorted({i for t in tris for i in t[:3]})
        self.materials = {t[3] for t in tris}
        self.measure(points)

    def measure(self, points):
        self.points = [points[i] for i in self.ids]
        self.lo = [min(p[k] for p in self.points) for k in range(3)]
        self.hi = [max(p[k] for p in self.points) for k in range(3)]
        self.mid = [(a + b) / 2 for a, b in zip(self.lo, self.hi)]

    def radii(self, wheel):
        return [math.hypot(p[0] - wheel[0], p[1] - wheel[1]) for p in self.points]


def pieces_of(points, tris):
    key = {}
    ids = [key.setdefault(tuple(round(c * 5000) for c in p), len(key)) for p in points]
    root = list(range(len(key)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for t in tris:
        a = find(ids[t[0]])
        for k in (1, 2):
            root[find(ids[t[k]])] = a
    groups = {}
    for t in tris:
        groups.setdefault(find(ids[t[0]]), []).append(t)
    return [Piece(g, points) for g in groups.values()]


def tyre_at(pieces, wheel):
    """The largest ring round this axle."""
    r = wheel[1]
    rings = [p for p in pieces if 0.9 * r < max(p.radii(wheel)) < 1.12 * r and p.hi[0] - p.lo[0] > 1.5 * r
             and math.hypot(p.mid[0] - wheel[0], p.mid[1] - wheel[1]) < 0.2 * r]
    return max(rings, key=lambda p: len(p.tris))


def axle_of(points, tyre):
    """Middle and axle of a tyre: its surface spreads least along the axle."""
    area, m, c = 0.0, [0.0] * 3, [[0.0] * 3 for _ in range(3)]
    for t in tyre.tris:
        a, b, d = (points[i] for i in t[:3])
        w = math.hypot(*cross(sub(b, a), sub(d, a))) / 6
        area += w * 3
        for p, q in ((a, b), (b, d), (d, a)):
            e = [(x + y) / 2 for x, y in zip(p, q)]
            for i in range(3):
                m[i] += w * e[i]
                for j in range(3):
                    c[i][j] += w * e[i] * e[j]
    m = [x / area for x in m]
    c = [[c[i][j] / area - m[i] * m[j] for j in range(3)] for i in range(3)]
    spread, v = c[0][0] + c[1][1] + c[2][2], (0.1, 0.1, 1.0)
    for _ in range(300):  # power iteration
        v = [spread * v[i] - dot(c[i], v) for i in range(3)]
        n = math.hypot(*v)
        v = [x / n for x in v]
    return m, v


def circle(pieces, wheel, half):
    """Middle and radius of the tread, from its outermost point in each ten degrees."""
    x, y, r = wheel[0], wheel[1], wheel[1]
    for _ in range(3):
        rim = {}
        for piece in pieces:
            if max(-piece.lo[2], piece.hi[2]) > half + 0.004 or max(piece.radii((x, y))) > r * 1.12:
                continue  # mudguards are wider than the tyre
            for p in piece.points:
                d = math.hypot(p[0] - x, p[1] - y)
                if d > r * 0.93 and abs(p[2]) < half * 0.7:
                    k = int(math.degrees(math.atan2(p[1] - y, p[0] - x)) // 10)
                    if d > rim.get(k, (0,))[0]:
                        rim[k] = (d, p)
        ring = [p for _, p in rim.values()]
        # least squares for x^2 + y^2 = 2ax + 2by + c
        rows = [(2 * p[0], 2 * p[1], 1.0, p[0] ** 2 + p[1] ** 2) for p in ring]
        m = [[sum(a[i] * a[j] for a in rows) for j in range(4)] for i in range(3)]
        for i in range(3):
            for j in range(3):
                if i != j:
                    f = m[j][i] / m[i][i]
                    m[j] = [q - f * w for q, w in zip(m[j], m[i])]
        x, y, c = (m[i][3] / m[i][i] for i in range(3))
        r = math.sqrt(c + x * x + y * y)
    return x, y, r


def turning(pieces, wheel, r, half):
    """The pieces inside this wheel that turn with it."""
    near = []
    for p in pieces:
        d = [q / r for q in p.radii(wheel)]
        if max(d) < 1.1 and abs(p.mid[2]) < half + 0.03:
            near.append((p, min(d), max(d), math.degrees(math.atan2(p.mid[1] - wheel[1], p.mid[0] - wheel[0]))))

    def centred(p):  # rims, discs, hubs, sprockets
        wide, tall = p.hi[0] - p.lo[0], p.hi[1] - p.lo[1]
        return math.hypot(p.mid[0] - wheel[0], p.mid[1] - wheel[1]) < 0.05 * r and abs(wide - tall) < 0.12 * max(wide, tall)

    def ring(p, low, high):  # spokes, tread blocks and bolts stand all the way round; a chain or a calliper's bolts do not
        at = sorted(g for q, lo, hi, g in near if q.materials == p.materials and abs(len(q.tris) - len(p.tris)) <= 0.3 * len(p.tris)
                    and abs(lo - low) < 0.04 and abs(hi - high) < 0.04 and abs(q.mid[2] - p.mid[2]) < 0.012)
        return len(at) > 3 and max(b - a for a, b in zip(at, at[1:] + [at[0] + 360])) < 100
    own = set(tyre_at(pieces, (wheel[0], r)).materials)  # what the tyre, rim and discs are mostly made of
    for p, low, high, _ in near:
        if centred(p) and high > 0.3:
            made = [t[3] for t in p.tris]
            own.add(max(set(made), key=made.count))
    if len({m for p in pieces for m in p.materials}) == 1:  # the whole bike is one material: that says nothing
        own = set()
    return [p for p, low, high, _ in near if centred(p) or ring(p, low, high)
            or max(-p.lo[2], p.hi[2]) < half + 0.004  # forks, callipers and mudguards reach past the tyre's sides
            and (p.materials <= own or low < 0.4 < 0.55 < high or not own and low > 0.55
                 or 0.5 < low and high < 0.9 and abs(p.mid[2]) < 0.02)]  # the valve


def steers(piece, pieces, ahead, hub, r):
    """Whether a piece of a bike with turned handlebars turns with them; ahead(p) is the distance in front of the steering axis."""
    if max(math.dist(p, hub) for p in piece.points) < 1.25 * r:  # front wheel and mudguard
        return True
    d = [ahead(p) for p in piece.points]
    mean = sum(d) / len(d)
    high = piece.lo[1] > 0.93  # above the tank only the handlebars are left: grips far back, mirrors far out
    if not (-0.3 < mean < 0.32 if high else -0.18 < mean < 0.24 and max(d) < 0.34):
        return False
    if len(piece.tris) > 700 and piece.hi[1] - piece.lo[1] < 0.3 and piece.lo[1] > 0.7:  # tank
        return False
    if max(d) < 0 and max(-piece.lo[2], piece.hi[2]) < 0.075 and piece.lo[1] > 0.7:  # filler cap, gusset
        return False

    def twins(a, b):  # b is a's mirror image across the frame
        return all(abs(a.lo[k] - b.lo[k]) < 0.005 and abs(a.hi[k] - b.hi[k]) < 0.005 for k in (0, 1)) \
            and abs(a.lo[2] + b.hi[2]) < 0.005 and abs(a.hi[2] + b.lo[2]) < 0.005
    central = max(-piece.lo[2], piece.hi[2]) < 0.05
    return central or not any(twins(piece, q) for q in pieces)


def write_part(path, name, tris, points, normals, uvs, materials):
    """One mesh with a surface per material."""
    doc = {"asset": {"version": "2.0", "generator": "ready_bikes.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
           "nodes": [{"name": name, "mesh": 0}], "meshes": [{"name": name, "primitives": []}], "materials": [],
           "accessors": [], "bufferViews": []}
    blob = bytearray()

    def add(rows, form, kind, code, target):
        blob.extend(b"\0" * (-len(blob) % 4))
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": struct.calcsize(form) * len(rows), "target": target})
        a = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": code, "count": len(rows), "type": kind}
        if kind == "VEC3" and "POSITION" not in at:
            a["min"], a["max"] = ([f(struct.unpack("f", struct.pack("f", r[k]))[0] for r in rows) for k in range(3)] for f in (min, max))
        for r in rows:
            blob.extend(struct.pack(form, *r))
        doc["accessors"].append(a)
        return len(doc["accessors"]) - 1
    textures, images, samplers = [], [], []
    for material in sorted({t[3] for t in tris}):
        entry, source = materials[material]
        for ref in texture_refs(entry):
            old = source["textures"][ref["index"]] if "was" not in ref else ref["was"]
            ref["was"] = old
            image, sampler = source["images"][old["source"]], source["samplers"][old["sampler"]]
            image = {"uri": image["uri"]}
            if image not in images: images.append(image)
            if sampler not in samplers: samplers.append(sampler)
            texture = {"source": images.index(image), "sampler": samplers.index(sampler)}
            if texture not in textures: textures.append(texture)
            ref["index"] = textures.index(texture)
        used = [t for t in tris if t[3] == material]
        order, corners = {}, []
        for t in used:
            for i in t[:3]:
                corners.append((order.setdefault((points[i], normals[i], uvs[i]), len(order)),))
        at = {}
        at["POSITION"] = add([k[0] for k in order], "<3f", "VEC3", 5126, 34962)
        at["NORMAL"] = add([k[1] for k in order], "<3f", "VEC3", 5126, 34962)
        if list(texture_refs(entry)):
            at["TEXCOORD_0"] = add([k[2] for k in order], "<2f", "VEC2", 5126, 34962)
        index = add(corners, *(("<H", "SCALAR", 5123) if len(order) < 65536 else ("<I", "SCALAR", 5125)), 34963)
        doc["meshes"][0]["primitives"].append({"attributes": at, "indices": index, "material": len(doc["materials"])})
        doc["materials"].append(entry)
    doc = {**doc, **{k: v for k, v in (("textures", textures), ("images", images), ("samplers", samplers)) if v}}
    extensions = sorted({e for m in doc["materials"] for e in m.get("extensions", {})})
    if extensions:
        doc["extensionsUsed"] = extensions
    doc["buffers"] = [{"byteLength": len(blob)}]
    clean = [dict(r) for m in doc["materials"] for r in texture_refs(m)]
    for m in doc["materials"]:
        for r in texture_refs(m):
            r.pop("was")
    write_glb(path, doc, bytes(blob))
    for r, was in zip((r for m in doc["materials"] for r in texture_refs(m)), clean):
        r["was"] = was["was"]


def ready(folder, bike, axles):
    points, normals, uvs, tris, materials = [], [], [], [], {}
    for part, (x, y) in (("", (0, 0)), ("_WheelF", axles[0]), ("_WheelR", axles[1])):
        doc, blob = read_glb(os.path.join(folder, "SM_Bike_%s%s.glb" % (bike, part)))
        if doc["asset"].get("generator") == "ready_bikes.py":
            return axles
        for m in doc["materials"]:
            materials.setdefault(m["name"], (m, doc))
        for p in doc["meshes"][0]["primitives"]:
            base, at = len(points), p["attributes"]
            points += [(a + x, b + y, c) for a, b, c in accessor(doc, blob, at["POSITION"])]
            normals += accessor(doc, blob, at["NORMAL"])
            uvs += accessor(doc, blob, at["TEXCOORD_0"]) if "TEXCOORD_0" in at else [(0.0, 0.0)] * (len(points) - base)
            index = accessor(doc, blob, p["indices"])
            name = doc["materials"][p["material"]]["name"]
            tris += [(base + index[i], base + index[i + 1], base + index[i + 2], name) for i in range(0, len(index), 3)]
    pieces = pieces_of(points, tris)

    def move(ids, place, face):
        for i in ids:
            points[i], normals[i] = place(points[i]), face(normals[i])
    everything = range(len(points))
    front, rear = (axle_of(points, tyre_at(pieces, a)) for a in axles)
    lean, side = math.atan2(rear[1][1], rear[1][2]), (1.0, 0.0, 0.0)
    off = (0.0, 0.0, turn(rear[0], side, lean)[2])
    lift = lambda p: sub(turn(p, side, lean), off)
    move(everything, lift, lambda n: turn(n, side, lean))
    front, rear = ((lift(m), turn(a, side, lean)) for m, a in (front, rear))
    for p in pieces:
        p.measure(points)
    steer = math.acos(min(1.0, front[1][2]))
    if steer > 0.02:
        rake = math.atan2(front[1][1], front[1][0])
        axis, out = (-math.sin(rake), math.cos(rake), 0.0), (math.cos(rake), math.sin(rake), 0.0)
        behind = dot(front[0], out) + front[0][2] / math.tan(steer)  # the axis: where the wheel's sideways offset swings back to zero
        ahead = lambda p: dot(p, out) - behind
        pivot = tuple(behind * c for c in out)
        for p in [p for p in pieces if steers(p, pieces, ahead, front[0], axles[0][1])]:
            cable = p.materials == {"tex_plastic"} and 0.7 < p.lo[1] < 0.9 and min(map(ahead, p.points)) < -0.1 and max(map(ahead, p.points)) > 0
            for i in p.ids:
                w = min(max((ahead(points[i]) + 0.2) / 0.18, 0.0), 1.0) if cable else 1.0  # cables bend, their far end stays on the frame
                angle = -steer * w * w * (3 - 2 * w)
                normals[i] = turn(normals[i], axis, angle)
                points[i] = tuple(a + b for a, b in zip(turn(sub(points[i], pivot), axis, angle), pivot))
            p.measure(points)
        print("%s: leaned %.1f degrees, steering turned %.1f, rake %.1f" % (bike, math.degrees(lean), math.degrees(steer), math.degrees(rake)))
    half = [max(-tyre_at(pieces, a).lo[2], tyre_at(pieces, a).hi[2]) for a in axles]
    if bike in STANDS:
        on_wheel = lambda p: any(max(p.radii(a)) < 1.15 * a[1] for a in axles)
        stand = [p for p in pieces if p.hi[1] < 0.34 and not on_wheel(p)
                 and (p.lo[1] < 0.14 or bike == "Street" and -0.21 < p.lo[0] and p.hi[0] < -0.14)]  # that one's spring hangs higher
        pieces = [p for p in pieces if p not in stand]
        print("%s: stand of %d triangles taken off" % (bike, sum(len(p.tris) for p in stand)))
    wheels = [circle(pieces, a, h) for a, h in zip(axles, half)]
    # both tyres on the ground, axles the same distance either side of the origin
    (fx, fy, fr), (rx, ry, rr) = wheels
    pitch = -math.atan2((fy - fr) - (ry - rr), fx - rx)
    level = lambda p: turn((p[0] - rx, p[1] - (ry - rr), p[2]), (0.0, 0.0, 1.0), pitch)
    middle = level((fx, fy, 0.0))[0] / 2 + level((rx, ry, 0.0))[0] / 2
    move({i for p in pieces for i in p.ids}, lambda p: sub(level(p), (middle, 0.0, 0.0)), lambda n: turn(n, (0.0, 0.0, 1.0), pitch))
    for p in pieces:
        p.measure(points)
    wheels = [sub(level((x, y, 0.0)), (middle, 0.0, 0.0))[:2] + (r,) for x, y, r in wheels]
    parts, left = [], pieces
    for (x, y, r), h in zip(wheels, half):
        parts.append(turning(left, (x, y), r, h))
        left = [p for p in left if p not in parts[-1]]
    for part, group, (x, y) in (("", left, (0.0, 0.0)), ("_WheelF", parts[0], wheels[0][:2]), ("_WheelR", parts[1], wheels[1][:2])):
        name = "SM_Bike_%s%s" % (bike, part)
        local = [(p[0] - x, p[1] - y, p[2]) for p in points]
        write_part(os.path.join(folder, name + ".glb"), name, [t for p in group for t in p.tris], local, normals, uvs, materials)
    print("%s: %d triangles on the frame, %d and %d on the wheels; wheels %s" % (bike, *(sum(len(p.tris) for p in g) for g in (left, *parts)),
          ["%.3f %.3f r %.3f" % w for w in wheels]))
    return [w[:2] for w in wheels]


if __name__ == "__main__":
    folder, catalog = sys.argv[1:3]
    text = open(catalog).read()
    spot = r'("id": "%s".*?"front": )\[([\d.-]+), ([\d.-]+)\](, "rear": )\[([\d.-]+), ([\d.-]+)\]'
    for bike in re.findall(r'"id": "(\w+)", "name": "[^"]+", "credit"', text):
        m = re.search(spot % bike, text)
        axles = ready(folder, bike, [(float(m[2]), float(m[3])), (float(m[5]), float(m[6]))])
        text = re.sub(spot % bike, lambda m: "%s[%.3f, %.3f]%s[%.3f, %.3f]" % (m[1], *axles[0], m[4], *axles[1]), text)
    open(catalog, "w").write(text)
