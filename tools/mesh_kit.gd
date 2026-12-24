extends RefCounted
## Builds one model from boxes, extrusions, turned shapes, tubes and leaf cards, sorted into one surface per material.
## x right, y up, z towards the viewer; corners go anticlockwise seen from outside. Colours are sRGB vertex colours.

var xf := Transform3D.IDENTITY   # applied to everything added from here on
var rough := 0.8                 # finish of the "Prop" parts added from here on
var metal := 0.0
var glow := Vector2.ZERO         # light given off, and 1 if only after dark
var axle := Vector2.ZERO         # what the "Wheel" parts turn about
var _tools := {}


func tri(mat: String, p: Array, n: Array, c: Array, uv: Array, uv2: Array, along: Vector3) -> void:
	if not _tools.has(mat):
		_tools[mat] = SurfaceTool.new()
		(_tools[mat] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
	var st: SurfaceTool = _tools[mat]
	for i in ([0, 2, 1] if xf.basis.determinant() > 0 else [0, 1, 2]):  # Godot's front faces are clockwise
		st.set_normal((xf.basis * (n[i] as Vector3)).normalized())
		st.set_tangent(Plane((xf.basis * along).normalized(), 1.0))
		st.set_color(c[i])
		st.set_uv(uv[i])
		st.set_uv2(uv2[i])
		st.add_vertex(xf * (p[i] as Vector3))


## Corners anticlockwise from the bottom left. c: one colour or four. uv, uv2, n: nothing, one value, or four.
func quad(mat: String, p: Array, c: Variant, uv: Variant = null, uv2: Variant = null, n: Variant = null) -> void:
	var flat: Vector3 = (p[2] - p[0]).cross(p[3] - p[1])
	if flat.length() < 1e-9:
		return
	var four := func(v: Variant, fallback: Variant) -> Array: return v if v is Array else [v, v, v, v] if v != null else [fallback, fallback, fallback, fallback]
	var cs: Array = four.call(c, Color.WHITE)
	var us: Array = four.call(uv, Vector2(rough, metal) if mat == "Wheel" else glow)
	var ws: Array = four.call(uv2, axle if mat == "Wheel" else Vector2(rough, metal))
	var ns: Array = four.call(n, flat.normalized())
	var along: Vector3 = p[1] - p[0] if p[1] != p[0] else p[2] - p[3]
	for t in [[0, 1, 2], [0, 2, 3]]:
		if p[t[0]] != p[t[1]] and p[t[1]] != p[t[2]] and p[t[2]] != p[t[0]]:
			tri(mat, t.map(func(i: int): return p[i]), t.map(func(i: int): return ns[i]), t.map(func(i: int): return cs[i]),
				t.map(func(i: int): return us[i]), t.map(func(i: int): return ws[i]), along)


## A box by its middle and size. skip: faces to leave out, any of f(ront) b(ack) r(ight) l(eft) t(op) d(own).
func box(c: Vector3, s: Vector3, col: Color, skip := "d", mat := "Prop", uv2: Variant = null) -> void:
	var h := s / 2.0
	var faces := {"f": [Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)], "b": [Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1)],
		"r": [Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1)], "l": [Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)],
		"t": [Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(-1, 1, -1)], "d": [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1)]}
	for f in faces:
		if not skip.contains(f):
			quad(mat, (faces[f] as Array).map(func(v: Vector3): return c + v * h), col, null, uv2)


## A box with its upright and top edges rounded off by b.
func soft_box(c: Vector3, s: Vector3, b: float, col: Color, mat := "Prop") -> void:
	var h := s / 2.0
	var ring := [Vector2(h.x - b, h.z), Vector2(h.x, h.z - b), Vector2(h.x, -h.z + b), Vector2(h.x - b, -h.z), Vector2(-h.x + b, -h.z), Vector2(-h.x, -h.z + b), Vector2(-h.x, h.z - b), Vector2(-h.x + b, h.z)]
	var top := []
	for i in 8:
		var p: Vector2 = ring[i]
		var q: Vector2 = ring[(i + 1) % 8]
		var pt := Vector2(clampf(p.x, -h.x + b, h.x - b), clampf(p.y, -h.z + b, h.z - b))
		var qt := Vector2(clampf(q.x, -h.x + b, h.x - b), clampf(q.y, -h.z + b, h.z - b))
		var np := Vector3(p.x - pt.x * 0.999, 0.0, p.y - pt.y * 0.999).normalized()
		var nq := Vector3(q.x - qt.x * 0.999, 0.0, q.y - qt.y * 0.999).normalized()
		quad(mat, [c + Vector3(p.x, -h.y, p.y), c + Vector3(q.x, -h.y, q.y), c + Vector3(q.x, h.y - b, q.y), c + Vector3(p.x, h.y - b, p.y)], col, null, null, [np, nq, nq, np])
		quad(mat, [c + Vector3(p.x, h.y - b, p.y), c + Vector3(q.x, h.y - b, q.y), c + Vector3(qt.x, h.y, qt.y), c + Vector3(pt.x, h.y, pt.y)], col, null, null, [np, nq, Vector3.UP, Vector3.UP])
		top.append(c + Vector3(pt.x, h.y, pt.y))
	quad(mat, [top[7], top[1], top[3], top[5]], col)


## Extrude an outline (anticlockwise, x/y) from z0 (back) to z1 (front).
func prism(outline: PackedVector2Array, z0: float, z1: float, col: Color, mat := "Prop", caps := true) -> void:
	for i in outline.size():
		var p := outline[i]
		var q := outline[(i + 1) % outline.size()]
		quad(mat, [Vector3(p.x, p.y, z1), Vector3(p.x, p.y, z0), Vector3(q.x, q.y, z0), Vector3(q.x, q.y, z1)], col)
	if caps:
		var index := Geometry2D.triangulate_polygon(outline)
		for i in range(0, index.size(), 3):
			var a := outline[index[i]]
			var b := outline[index[i + 1]]
			var c := outline[index[i + 2]]
			if (b - a).cross(c - a) < 0:
				var keep := b
				b = c
				c = keep
			quad(mat, [Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(c.x, c.y, z1), Vector3(c.x, c.y, z1)], col)
			quad(mat, [Vector3(c.x, c.y, z0), Vector3(b.x, b.y, z0), Vector3(a.x, a.y, z0), Vector3(a.x, a.y, z0)], col)


## Turn an outline of [radius, height] points round the y axis of base. cols: one colour, or one per step of the outline.
func lathe(base: Transform3D, outline: Array, sides: int, cols: Variant, mat := "Prop", uv2: Variant = null) -> void:
	for k in outline.size() - 1:
		var a: Vector2 = outline[k]
		var b: Vector2 = outline[k + 1]
		var c: Color = cols[k] if cols is Array else cols
		var slope := Vector2(b.y - a.y, a.x - b.x).normalized()  # out and up
		for i in sides:
			var p := []
			var n := []
			for w: Array in [[a, i], [a, i + 1], [b, i + 1], [b, i]]:
				var t: float = w[1] * TAU / sides
				var out := Vector3(sin(t), 0, cos(t))
				p.append(base * (out * w[0].x + Vector3.UP * w[0].y))
				n.append(base.basis * (out * slope.x + Vector3.UP * slope.y))
			quad(mat, p, c, null, uv2, n)


## A pipe through points. radius: one number, or one per point.
func tube(path: Array, radius: Variant, sides: int, col: Variant, mat := "Prop") -> void:
	var side := Vector3.ZERO
	var rings := []
	for i in path.size():
		var dir: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if side == Vector3.ZERO:
			side = dir.cross(Vector3.RIGHT if absf(dir.x) < 0.8 else Vector3.UP).normalized()
		side = (side - dir * side.dot(dir)).normalized()
		var r: float = radius[i] if radius is Array else radius
		var ring := []
		for k in sides:
			var a := k * TAU / sides
			var n := side * cos(a) + dir.cross(side) * sin(a)
			ring.append([path[i] + n * r, n])
		rings.append(ring)
	for i in path.size() - 1:
		for k in sides:
			var j := (k + 1) % sides
			var w := [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
			var c0: Color = col[i] if col is Array else col
			var c1: Color = col[i + 1] if col is Array else col
			quad(mat, w.map(func(v: Array): return v[0]), [c0, c0, c1, c1], null, null, w.map(func(v: Array): return v[1]))


func ball(c: Vector3, r: Vector3, sides: int, rings: int, col: Color, mat := "Prop", top_only := false) -> void:
	for j in rings:
		for i in sides:
			var p := []
			var n := []
			for w: Array in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var lat := lerpf(0.0 if top_only else -PI / 2, PI / 2, w[1] / float(rings))
				var lon: float = w[0] * TAU / sides
				var u := Vector3(sin(lon) * cos(lat), sin(lat), cos(lon) * cos(lat))
				p.append(c + u * r)
				n.append((u / r).normalized())
			quad(mat, p, col, null, null, n)


## A flat picture of foliage: cell x/y of T_Leaves, standing on from towards to, width wide. centre: middle of the plant, for soft shading.
func leaf(cell: Vector2i, from: Vector3, to: Vector3, across: Vector3, centre: Vector3, tint: Color, sway: float, sideways := false) -> void:
	var h := across / 2.0
	var p := [from - h, from + h, to + h, to - h]
	var o := Vector2(cell) * 0.5
	var uv := [o + Vector2(0, 0.5), o + Vector2(0.5, 0.5), o + Vector2(0.5, 0), o] if not sideways else [o + Vector2(0, 0.5), o, o + Vector2(0.5, 0), o + Vector2(0.5, 0.5)]
	var n := p.map(func(v: Vector3): return ((v - centre).normalized() + Vector3.UP * 0.35).normalized())
	var c := p.map(func(v: Vector3): return Color(tint.r, tint.g, tint.b, sway))
	quad("Leaf", p, c, uv, Vector2.ZERO, n)


## Glare round a lamp (see glare.gdshader): seen from the way it shines, or from all round when way is zero.
func glare(at: Vector3, way: Vector3, reach: float, c: Color, by_day := 0.0) -> void:
	c.a = float(way != Vector3.ZERO)
	var n := way if c.a > 0 else Vector3.UP
	for t: Array in [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)], [Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]]:
		tri("Glare", [at, at, at], [n, n, n], [c, c, c], t, [Vector2(reach, by_day), Vector2(reach, by_day), Vector2(reach, by_day)], Vector3.RIGHT)


## A soft dark patch on the ground under something hx by hz (half sizes).
func shade(hx: float, hz: float, dark := 0.62, soft := 0.35, sides := 16) -> void:
	var ring := func(grow: float) -> Array:
		var out := []
		for i in sides:
			var a := (i + 0.5) * TAU / sides
			var corner := Vector2(signf(cos(a)) * (hx - 0.3), signf(sin(a)) * (hz - 0.3)) if hx > 0.4 and hz > 0.4 else Vector2.ZERO
			out.append(Vector3(corner.x + cos(a) * (minf(hx, 0.3) + grow), 0.012, corner.y + sin(a) * (minf(hz, 0.3) + grow)))
		return out
	var inner: Array = ring.call(-0.12)
	var outer: Array = ring.call(soft)
	var c := Color(0, 0, 0, dark)
	for i in sides:
		var j := (i + 1) % sides
		quad("Shade", [inner[i], inner[j], outer[j], outer[i]], [c, c, Color(0, 0, 0, 0), Color(0, 0, 0, 0)])
		quad("Shade", [Vector3(0, 0.012, 0), inner[j], inner[i], inner[i]], c)


func triangles() -> int:
	var n := 0
	for m in _tools:
		n += (_tools[m] as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX].size() / 3
	return n


## Write assets/world/SM_<model>.res. Surfaces are named after their material; Track hands the materials out.
## detail: also make simpler versions for the distance (smooth shapes such as cars).
func save(model: String, detail := false) -> void:
	var count := triangles()
	var mesh := ArrayMesh.new()
	if detail:
		var full := ImporterMesh.new()
		for m in _tools:
			if m == "Glare":  # nothing to simplify
				continue
			(_tools[m] as SurfaceTool).index()
			full.add_surface(Mesh.PRIMITIVE_TRIANGLES, (_tools[m] as SurfaceTool).commit_to_arrays(), [], {}, null, m, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		full.generate_lods(25.0, 60.0, [])
		mesh = full.get_mesh()
		if _tools.has("Glare"):
			var lamps: SurfaceTool = _tools.Glare
			_tools.erase("Glare")
			_tools.Glare = lamps  # last, like its surface
			lamps.commit(mesh, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	else:
		for m in _tools:
			(_tools[m] as SurfaceTool).index()
			(_tools[m] as SurfaceTool).commit(mesh, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	for i in mesh.get_surface_count():
		mesh.surface_set_name(i, _tools.keys()[i])
	var path := "res://assets/world/SM_%s.res" % model
	ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	print("%-16s %5d triangles %4d KB  %s" % [model, count, FileAccess.get_file_as_bytes(path).size() / 1024, ", ".join(_tools.keys())])
