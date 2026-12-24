extends SceneTree
## Models of the traffic. Run from the project folder:
##   godot --headless --path . -s tools/make_cars.gd
## They face +X on y = 0 and keep to the half lengths and widths in Track.CAR_KINDS. "Paint" is coloured per car, "Wheel" turns.

const Kit := preload("res://tools/mesh_kit.gd")
const BLACK := Color(0.045, 0.045, 0.05)
const GLASS := Color(0.06, 0.075, 0.09)
const CHROME := Color(0.78, 0.79, 0.8)
const ALLOY := Color(0.66, 0.67, 0.69)
var k: Kit


func _initialize() -> void:
	for taxi: bool in [false, true]:
		k = Kit.new()
		_body([[-2.4, 0.72, 0.78, 0.82], [-2.35, 0.84, 0.87, 0.95], [-2.15, 0.89, 0.91, 1.0], [-1.7, 0.91, 0.92, 1.02], [-0.4, 0.92, 0.91, 0.99], [0.95, 0.92, 0.88, 0.96], [1.6, 0.91, 0.83, 0.89], [2.1, 0.88, 0.76, 0.81], [2.32, 0.8, 0.67, 0.71], [2.4, 0.66, 0.58, 0.61]], [-1.42, 1.46], 0.33, 0.19)
		_cabin([1.02, 0.2, -1.0, -1.86], 0.9, 1.44, 0.8, 0.6, [[0.09, 0.47], [0.51, 0.93]])
		_wheels([-1.42, 1.46], 0.33, 0.8, 0.22)
		_doors([0.86, -0.12, -1.0], 0.76, 0.92, 0.9, [-1.0, 1.04])
		_face(2.4, 0.5, 0.62, 0.64)
		_tail(-2.4, 0.74, 0.66)
		if taxi:
			k.glow = Vector2(3.5, 1)
			k.soft_box(Vector3(-0.3, 1.53, 0), Vector3(0.22, 0.17, 0.62), 0.04, Color(1.0, 0.86, 0.4))
			k.glow = Vector2.ZERO
			for s: float in [-1.0, 1.0]:
				for i in 26:
					for row in 2:
						if (i + row) % 2 == 0:
							k.box(Vector3(-1.0 + i * 0.075, 0.62 + row * 0.075, s * 0.921), Vector3(0.075, 0.075, 0.012), BLACK, "")
		k.shade(2.35, 0.9)
		k.save("Car_Taxi" if taxi else "Car_Sedan", true)

	k = Kit.new()
	_body([[-2.05, 0.76, 0.84, 0.88], [-2.0, 0.85, 0.9, 0.97], [-1.8, 0.88, 0.93, 1.0], [-0.4, 0.89, 0.92, 0.98], [0.9, 0.89, 0.89, 0.97], [1.4, 0.88, 0.85, 0.91], [1.8, 0.85, 0.77, 0.82], [1.98, 0.76, 0.67, 0.71], [2.05, 0.62, 0.58, 0.6]], [-1.26, 1.28], 0.32, 0.19)
	_cabin([1.0, 0.3, -1.42, -1.96], 0.9, 1.5, 0.79, 0.62, [[0.05, 0.2], [0.24, 0.55], [0.58, 0.94]])
	_wheels([-1.26, 1.28], 0.32, 0.77, 0.21)
	_doors([0.84, -0.25], 0.75, 0.89, 0.9, [-0.86, 0.88])
	_face(2.05, 0.5, 0.63, 0.58)
	_tail(-2.05, 0.82, 0.66)
	k.box(Vector3(-1.5, 1.49, 0), Vector3(0.3, 0.035, 1.12), BLACK, "")  # roof spoiler
	k.shade(2.0, 0.88)
	k.save("Car_Hatch", true)

	k = Kit.new()
	_body([[-2.65, 0.9, 1.02, 1.04], [-2.6, 0.97, 1.05, 1.08], [-1.0, 0.99, 1.06, 1.1], [1.6, 0.99, 1.04, 1.1], [2.2, 0.97, 0.98, 1.05], [2.5, 0.9, 0.86, 0.92], [2.65, 0.74, 0.7, 0.74]], [-1.62, 1.66], 0.35, 0.22)
	_cabin([2.3, 1.5, -2.5, -2.6], 1.0, 2.08, 0.95, 0.84, [[0.7, 0.92]])
	_wheels([-1.62, 1.66], 0.35, 0.87, 0.23)
	_doors([0.8, -0.55], 1.85, 0.99, 1.02, [-1.18, 1.22])
	_face(2.65, 0.56, 0.78, 0.7)
	_tail(-2.65, 1.25, 0.8)
	for s: float in [-1.0, 1.0]:  # the firm's sign along the side
		var n := Vector3(0, 0.1, s).normalized()
		var p := []
		for q: Vector2 in [Vector2(-2.35, 1.24), Vector2(0.5, 1.24), Vector2(0.5, 1.77), Vector2(-2.35, 1.77)]:
			p.append(Vector3(q.x, q.y, s * lerpf(0.95, 0.84, (q.y - 1.0) / 1.03)) + n * 0.012)
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		k.quad("Sign", p if s > 0 else [p[1], p[0], p[3], p[2]], Color.WHITE, uv, Vector2(6, 0))
	k.shade(2.6, 0.97)
	k.save("Car_Van", true)
	_bus()
	quit()


func _finish(rough: float, metal := 0.0) -> void:
	k.rough = rough
	k.metal = metal


# ---------------------------------------------------------------- parts of a car
## The lower body: [x, half width, shoulder height, bonnet height] at stations from tail to nose, cut away round the wheels.
func _body(stations: Array, wheels: Array, r: float, sill: float) -> void:
	var arch := r + 0.065
	var xs := []
	for s: Array in stations:
		if wheels.all(func(w: float) -> bool: return absf(s[0] - w) > arch):
			xs.append([s[0], sill])
	for w: float in wheels:
		xs.append([w - arch - 0.002, sill])
		xs.append([w + arch + 0.002, sill])
		for i in 9:
			xs.append([w - arch * cos(i * PI / 8), r + arch * sin(i * PI / 8)])
	xs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var section := func(x: float, low: float) -> Array:  # the right-hand half, from under the car up over its shoulder
		var at := 0
		while at < stations.size() - 2 and stations[at + 1][0] < x:
			at += 1
		var a: Array = stations[at]
		var b: Array = stations[at + 1]
		var f := clampf((x - a[0]) / (b[0] - a[0]), 0, 1)
		var h := lerpf(a[1], b[1], f)
		var belt := lerpf(a[2], b[2], f)
		var deck := lerpf(a[3], b[3], f)
		return [Vector3(x, low, 0), Vector3(x, low, h * 0.9), Vector3(x, minf(low + 0.07, belt - 0.12), h * 0.98), Vector3(x, lerpf(low, belt, 0.55), h), Vector3(x, belt - 0.06, h * 0.98),
			Vector3(x, belt, h * 0.92), Vector3(x, lerpf(belt, deck, 0.75), h * 0.6), Vector3(x, deck, 0)]
	var rows := []
	var slopes := []  # which way the body runs at each point, for smooth shading
	for q: Array in xs:
		rows.append(section.call(q[0], q[1]))
		var ahead: Array = section.call(q[0] + 0.07, q[1])
		var behind: Array = section.call(q[0] - 0.07, q[1])
		slopes.append(range(8).map(func(i: int) -> Vector3: return ahead[i] - behind[i]))
	var last := rows.size() - 1
	var points: int = rows[0].size()
	for i in last:
		for j in points - 1:
			var p := [rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1]]
			var n := []
			for w: Array in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:  # smooth, from the points either side
				var along: Vector3 = slopes[w[0]][w[1]]
				var up: Vector3 = rows[w[0]][mini(w[1] + 1, points - 1)] - rows[w[0]][maxi(w[1] - 1, 1 if j > 0 else 0)]
				if w[1] == points - 1:
					up = Vector3(0, 0, -1)
				n.append(along.cross(up).normalized())
			_both(p, n, BLACK if j == 0 else Color.WHITE, "Prop" if j == 0 else "Paint")
	for end in [0, last]:  # nose and tail
		for j in range(1, points - 1):
			var a: Vector3 = rows[end][j]
			var b: Vector3 = rows[end][j + 1]
			var p := [Vector3(a.x, a.y, a.z), Vector3(a.x, a.y, -a.z), Vector3(b.x, b.y, -b.z), Vector3(b.x, b.y, b.z)]
			k.quad("Paint", p if end == last else [p[1], p[0], p[3], p[2]], Color.WHITE)


## A face of the right-hand side, and its mirror image on the left.
func _both(p: Array, n: Array, c: Color, mat := "Prop") -> void:
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, v.y, -v.z)
	k.quad(mat, p, c, null, null, n if not n.is_empty() else null)
	var q := p.map(flip)
	var m := n.map(flip)
	k.quad(mat, [q[1], q[0], q[3], q[2]], c, null, null, [m[1], m[0], m[3], m[2]] if not m.is_empty() else null)


## Roof, pillars and windows. xs: windscreen foot and top, rear window top and foot. panes: side windows, as shares of the length.
func _cabin(xs: Array, y0: float, y1: float, half0: float, half1: float, panes: Array) -> void:
	var edge := y1 - 0.07
	var a := Vector3(xs[0], y0, half0)
	var b := Vector3(xs[1], edge, half1)
	var c := Vector3(xs[2], edge, half1)
	var d := Vector3(xs[3], y0, half0)
	var out := (a - d).cross(b - a).normalized()
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, v.y, -v.z)
	var soft := (out + Vector3.UP).normalized()
	_both([d, a, b, c], [out, out, soft, soft], Color.WHITE, "Paint")
	var ti := 0.09  # the roof curves in from its edge
	var bi := Vector3(xs[1] - 0.12, y1 - 0.015, half1 - ti)
	var ci := Vector3(xs[2] + 0.12, y1 - 0.015, half1 - ti)
	_both([c, b, bi, ci], [soft, soft, Vector3.UP, Vector3.UP], Color.WHITE, "Paint")
	_both([ci, bi, Vector3(bi.x, y1, 0), Vector3(ci.x, y1, 0)], [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], Color.WHITE, "Paint")
	for f: Array in [[a, b, bi, 1.0], [d, c, ci, -1.0]]:  # front and rear: painted frame, roof lip, glass
		var p := [f[0], flip.call(f[0]), flip.call(f[1]), f[1]]
		var q := [f[1], flip.call(f[1]), flip.call(f[2]), f[2]]
		if f[3] < 0:
			p = [p[1], p[0], p[3], p[2]]
			q = [q[1], q[0], q[3], q[2]]
		var n: Vector3 = ((p[2] - p[0]) as Vector3).cross(p[3] - p[1]).normalized()
		k.quad("Paint", p, Color.WHITE)
		k.quad("Paint", q, Color.WHITE, null, null, [(n + Vector3.UP).normalized(), (n + Vector3.UP).normalized(), Vector3.UP, Vector3.UP])
		_finish(0.05, 0.35)
		var pane := []
		for t: Vector2 in [Vector2(0.045, 0.06), Vector2(0.955, 0.06), Vector2(0.945, 0.95), Vector2(0.055, 0.95)]:
			pane.append((p[0] as Vector3).lerp(p[1], t.x).lerp((p[3] as Vector3).lerp(p[2], t.x), t.y) + n * 0.01)
		k.quad("Prop", pane, GLASS)
	for s: Array in panes:
		var p := []
		for t: Vector2 in [Vector2(s[0], 0.12), Vector2(s[1], 0.12), Vector2(s[1], 0.93), Vector2(s[0], 0.93)]:
			p.append(d.lerp(a, t.x).lerp(c.lerp(b, t.x), t.y) + out * 0.01)
		_both(p, [], GLASS)
		_finish(0.35, 0.6)
		_both([p[0] - Vector3(0, 0.022, 0), p[1] - Vector3(0, 0.022, 0), p[1], p[0]], [], CHROME)  # bright strip under the glass
		_finish(0.05, 0.35)
	_finish(0.6)
	k.box(Vector3(xs[0] - 0.05, y0 + 0.065, 0), Vector3(0.14, 0.02, half0 * 1.6), BLACK)  # wipers' well
	for z: float in [-0.35, 0.2]:
		k.tube([Vector3(xs[0] - 0.02, y0 + 0.09, z), Vector3(lerpf(xs[0], xs[1], 0.12) + 0.03, lerpf(y0, edge, 0.12) + 0.03, z + 0.42)], 0.01, 3, BLACK)


func _doors(cuts: Array, mirror: float, half: float, belt: float, sill: Array) -> void:
	_finish(0.7)
	for s: float in [-1.0, 1.0]:
		for x: float in cuts:
			k.box(Vector3(x, (0.27 + belt) / 2, s * (half - 0.012)), Vector3(0.012, belt - 0.3, 0.03), BLACK)
		k.box(Vector3((sill[0] + sill[1]) / 2, 0.255, s * (half - 0.02)), Vector3(sill[1] - sill[0], 0.05, 0.05), BLACK)
		for i in cuts.size() - 1:
			k.metal = 0.6
			k.rough = 0.3
			k.box(Vector3(cuts[i + 1] + 0.16, belt - 0.16, s * (half - 0.005)), Vector3(0.17, 0.03, 0.035), CHROME, "")
			_finish(0.7)
		k.box(Vector3(mirror, belt + 0.06, s * (half - 0.06)), Vector3(0.07, 0.03, 0.18), BLACK, "")
		k.soft_box(Vector3(mirror, belt + 0.11, s * (half + 0.05)), Vector3(0.11, 0.13, 0.2), 0.03, Color.WHITE, "Paint")
		_finish(0.05, 0.8)
		k.box(Vector3(mirror - 0.058, belt + 0.11, s * (half + 0.05)), Vector3(0.008, 0.1, 0.16), CHROME, "r")
		_finish(0.7)


## Grille, lamps, plate and lower intake on the nose at x.
func _face(x: float, low: float, lamp_y: float, half: float) -> void:
	_finish(0.6)
	k.box(Vector3(x - 0.02, lamp_y - 0.13, 0), Vector3(0.07, 0.13, half * 1.05), BLACK, "")
	k.box(Vector3(x - 0.05, 0.3, 0), Vector3(0.12, 0.13, half * 1.9), BLACK, "")
	_finish(0.25, 0.8)
	for i in 2:
		k.box(Vector3(x + 0.016, lamp_y - 0.16 + i * 0.05, 0), Vector3(0.01, 0.012, half * 1.02), CHROME, "")
	k.box(Vector3(x + 0.02, lamp_y - 0.1, 0), Vector3(0.015, 0.075, 0.11), CHROME, "")
	_finish(0.5)
	k.box(Vector3(x + 0.012, 0.4, 0), Vector3(0.02, 0.105, 0.46), Color(0.92, 0.92, 0.9), "")
	k.box(Vector3(x + 0.024, 0.4, 0), Vector3(0.004, 0.055, 0.34), Color(0.12, 0.12, 0.13), "")
	for s: float in [-1.0, 1.0]:
		var keep := k.xf
		k.xf = keep * Transform3D(Basis(Vector3.UP, -s * 0.42), Vector3(x - 0.085, lamp_y, s * (half + 0.0)))
		var at := Vector3.ZERO
		_finish(0.1, 0.4)
		k.soft_box(at, Vector3(0.13, 0.115, 0.33), 0.03, Color(0.12, 0.13, 0.14))
		k.glow = Vector2(7, 1)
		for i in 2:
			k.lathe(Transform3D(Basis(Vector3.BACK, -PI / 2), at + Vector3(0.063, 0, (i - 0.5) * 0.14)), [Vector2(0.045, 0.0), Vector2(0.03, 0.012), Vector2(0.0, 0.012)], 8, Color(0.98, 0.97, 0.92))
		k.xf = keep
		k.glow = Vector2(1.2, 1)
		k.box(Vector3(x - 0.03, 0.38, s * half * 1.02), Vector3(0.06, 0.05, 0.14), Color(0.95, 0.95, 0.9), "")  # fog lamps
		k.glow = Vector2.ZERO
		k.glare(Vector3(x, lamp_y, s * half), Vector3.RIGHT, 0.8, Color(1, 0.95, 0.84))
	_beam(x)
	_finish(0.7)


## What the headlights throw on the road ahead.
func _beam(x: float) -> void:
	k.quad("Pool", [Vector3(x - 0.6, 0.05, 2.7), Vector3(x + 13.0, 0.05, 2.7), Vector3(x + 13.0, 0.05, -2.7), Vector3(x - 0.6, 0.05, -2.7)], Color(1, 0.95, 0.82),
		[Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])


func _tail(x: float, lamp_y: float, half: float) -> void:
	_finish(0.15, 0.1)
	for s: float in [-1.0, 1.0]:
		k.glow = Vector2(2.6, 1)
		var keep := k.xf
		k.xf = keep * Transform3D(Basis(Vector3.UP, s * 0.32), Vector3(x + 0.07, lamp_y, s * (half + 0.01)))
		k.soft_box(Vector3.ZERO, Vector3(0.12, 0.13, 0.34), 0.03, Color(0.72, 0.035, 0.03))
		k.xf = keep
		k.glare(Vector3(x, lamp_y, s * half), Vector3.LEFT, 0.5, Color(1, 0.1, 0.05))
		k.glow = Vector2(0.3, 1)
		k.box(Vector3(x - 0.012, lamp_y - 0.03, s * (half - 0.02)), Vector3(0.012, 0.035, 0.16), Color(0.95, 0.9, 0.85), "")
		k.glow = Vector2.ZERO
	k.glow = Vector2(1.6, 1)
	k.box(Vector3(x + 0.02, lamp_y + 0.02, 0), Vector3(0.05, 0.03, half * 1.5), Color(0.6, 0.03, 0.03), "")
	k.glow = Vector2.ZERO
	_finish(0.6)
	k.box(Vector3(x - 0.004, 0.55, 0), Vector3(0.02, 0.105, 0.46), Color(0.93, 0.8, 0.25), "")
	k.box(Vector3(x - 0.016, 0.55, 0), Vector3(0.004, 0.055, 0.34), Color(0.12, 0.12, 0.13), "")
	k.box(Vector3(x + 0.04, 0.29, 0), Vector3(0.14, 0.17, half * 2.05), BLACK, "")
	_finish(0.25, 0.9)
	for z: float in [-0.48, 0.48]:
		k.tube([Vector3(x + 0.1, 0.27, z), Vector3(x - 0.04, 0.27, z)], 0.035, 8, CHROME)
	_finish(0.7)


## Tyres, dished rims and five double spokes, all turning about their axle.
func _wheels(xs: Array, r: float, z: float, width: float, trucks := false) -> void:
	for x: float in xs:
		for s: float in [-1.0, 1.0]:
			k.axle = Vector2(x, r)
			var base := Transform3D(Basis(Vector3.RIGHT, s * PI / 2), Vector3(x, r, s * z))
			var w := width / 2
			var rim := r * (0.6 if trucks else 0.69)
			_finish(0.92)
			k.lathe(base, [Vector2(rim, w * 0.92), Vector2(r * 0.8, w), Vector2(r * 0.95, w * 0.94), Vector2(r, w * 0.66), Vector2(r, -w * 0.66), Vector2(r * 0.94, -w), Vector2(rim, -w)], 20, Color(0.05, 0.05, 0.052), "Wheel")
			_finish(0.5, 0.4)
			k.lathe(base, [Vector2(0.0, w * 0.12), Vector2(rim * 0.92, w * 0.12)], 12, Color(0.12, 0.12, 0.13), "Wheel")
			_finish(0.45, 0.4)
			k.lathe(base, [Vector2(rim * 0.92, w * 0.12), Vector2(rim * 0.93, w * 0.75), Vector2(rim, w * 0.95)], 20, [Color(0.16, 0.16, 0.17), ALLOY], "Wheel")
			_finish(0.42, 0.35)
			var keep := k.xf
			for i in 5:
				for split: float in [-0.13, 0.13]:
					k.xf = keep * base * Transform3D(Basis(Vector3.UP, i * TAU / 5 + split), Vector3.ZERO)
					k.box(Vector3(0, w * 0.7, rim * 0.53), Vector3(rim * 0.13, w * 0.24, rim * 0.86), ALLOY, "dfb", "Wheel")
			k.xf = keep
			k.lathe(base, [Vector2(rim * 0.26, w * 0.4), Vector2(rim * 0.25, w * 0.86), Vector2(rim * 0.12, w * 0.95), Vector2(0.0, w * 0.95)], 8, ALLOY, "Wheel")
	_finish(0.7)


# ---------------------------------------------------------------- the bus
func _bus() -> void:
	k = Kit.new()
	var l := 5.5
	var h := 1.24
	_body([[-5.52, 1.1, 1.2, 1.22], [-5.45, 1.2, 1.24, 1.26], [-5.0, h, 1.25, 1.28], [4.9, h, 1.2, 1.2], [5.4, 1.2, 1.1, 1.1], [5.53, 1.08, 1.06, 1.06]], [-3.2, 3.55], 0.48, 0.3)
	# the upper body: rounded corners from above, straight sides, a curved roof
	var ring := [Vector2(-l + 0.02, h - 0.2), Vector2(-l + 0.18, h - 0.02), Vector2(l - 0.3, h - 0.02), Vector2(l - 0.06, h - 0.2)]
	for i in ring.size() - 1:
		var p: Vector2 = ring[i]
		var q: Vector2 = ring[i + 1]
		var lean := 0.94
		_both([Vector3(p.x, 1.15, p.y), Vector3(q.x, 1.15, q.y), Vector3(q.x, 2.86, q.y * lean), Vector3(p.x, 2.86, p.y * lean)], [], Color.WHITE, "Paint")
		_both([Vector3(p.x, 2.86, p.y * lean), Vector3(q.x, 2.86, q.y * lean), Vector3(q.x * 0.985, 3.03, q.y * 0.8), Vector3(p.x * 0.985, 3.03, p.y * 0.8)], [Vector3(0, 0.3, 1), Vector3(0, 0.3, 1), Vector3(0, 1, 0.3), Vector3(0, 1, 0.3)], Color(0.92, 0.92, 0.9))
		_both([Vector3(p.x * 0.985, 3.03, p.y * 0.8), Vector3(q.x * 0.985, 3.03, q.y * 0.8), Vector3(q.x * 0.985, 3.08, 0), Vector3(p.x * 0.985, 3.08, 0)], [], Color(0.92, 0.92, 0.9))
	for e: float in [1.0, -1.0]:
		var x := l - 0.06 if e > 0 else -l + 0.02
		var z := h - 0.2
		var p := [Vector3(x, 1.1, z), Vector3(x, 1.1, -z), Vector3(x, 2.86, -z * 0.94), Vector3(x, 2.86, z * 0.94)]
		var q := [p[3], p[2], Vector3(x * 0.985, 3.05, -z * 0.8), Vector3(x * 0.985, 3.05, z * 0.8)]
		if e < 0:
			p = [p[1], p[0], p[3], p[2]]
			q = [q[1], q[0], q[3], q[2]]
		k.quad("Paint", p, Color.WHITE)
		k.quad("Prop", q, Color(0.92, 0.92, 0.9))
		_finish(0.05, 0.35)
		var y0 := 1.12 if e > 0 else 1.75
		var y1 := 2.5 if e > 0 else 2.6
		var g := [Vector3(x + e * 0.012, y0, z * 0.95), Vector3(x + e * 0.012, y0, -z * 0.95), Vector3(x + e * 0.012, y1, -z * 0.92), Vector3(x + e * 0.012, y1, z * 0.92)]
		k.quad("Prop", g if e > 0 else [g[1], g[0], g[3], g[2]], GLASS)
	var wide := 1.32
	for i in 7:  # side windows, dim light behind them at night
		var x0 := -4.85 + i * (wide + 0.08)
		k.glow = Vector2(0.5, 1)
		var p := []
		for q: Vector2 in [Vector2(x0, 1.5), Vector2(x0 + wide, 1.5), Vector2(x0 + wide, 2.55), Vector2(x0, 2.55)]:
			p.append(Vector3(q.x, q.y, lerpf(1.22, 1.15, (q.y - 1.15) / 1.71) + 0.012))
		_both(p, [], Color(0.09, 0.1, 0.11))
		k.glow = Vector2.ZERO
	_finish(0.6)
	k.box(Vector3(0, 2.62, 0), Vector3(10.4, 0.05, 2.37), BLACK, "")
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(-0.2, 1.42, s * 1.225), Vector3(9.8, 0.09, 0.03), Color(0.92, 0.92, 0.9), "")
		k.tube([Vector3(5.3, 2.5, s * 1.15), Vector3(5.62, 2.45, s * 1.24), Vector3(5.62, 2.2, s * 1.24)], 0.022, 4, BLACK)
		k.box(Vector3(5.6, 2.05, s * 1.22), Vector3(0.08, 0.36, 0.16), BLACK, "")
		k.glow = Vector2(7, 1)
		k.box(Vector3(5.5, 0.82, s * 0.86), Vector3(0.08, 0.16, 0.34), Color(0.98, 0.97, 0.92), "")
		k.glow = Vector2(2.6, 1)
		k.box(Vector3(-5.51, 1.0, s * 0.96), Vector3(0.05, 0.42, 0.16), Color(0.72, 0.035, 0.03), "")
		k.glare(Vector3(5.55, 0.82, s * 0.86), Vector3.RIGHT, 0.85, Color(1, 0.95, 0.84))
		k.glare(Vector3(-5.55, 1.0, s * 0.96), Vector3.LEFT, 0.55, Color(1, 0.1, 0.05))
		k.glow = Vector2.ZERO
		var ad := [Vector3(-2.3, 0.62, s * 1.252), Vector3(1.9, 0.62, s * 1.252), Vector3(1.9, 1.36, s * 1.24), Vector3(-2.3, 1.36, s * 1.24)]
		k.quad("Sign", ad if s > 0 else [ad[1], ad[0], ad[3], ad[2]], Color.WHITE, [Vector2(0, 0.86), Vector2(1, 0.86), Vector2(1, 0.14), Vector2(0, 0.14)], Vector2(1, 3))
	k.box(Vector3(5.5, 0.55, 0), Vector3(0.08, 0.34, 2.05), BLACK, "")
	k.box(Vector3(5.545, 0.52, 0), Vector3(0.02, 0.11, 0.5), Color(0.92, 0.92, 0.9), "")
	k.box(Vector3(-5.525, 0.62, 0), Vector3(0.02, 0.11, 0.5), Color(0.93, 0.8, 0.25), "")
	k.glow = Vector2(3.2, 0)  # where it is going
	k.box(Vector3(5.47, 2.68, 0), Vector3(0.02, 0.24, 1.5), Color(0.05, 0.05, 0.05), "")
	for i in 11:
		k.box(Vector3(5.485, 2.68, -0.6 + i * 0.12), Vector3(0.012, 0.13 if i % 3 else 0.05, 0.07), Color(1.0, 0.6, 0.08), "")
	k.glow = Vector2.ZERO
	for z: float in [-0.28, 0.36]:
		k.tube([Vector3(5.47, 1.14, z), Vector3(5.47, 1.75, z + 0.3)], 0.014, 3, BLACK)
	k.soft_box(Vector3(-2.6, 3.16, 0), Vector3(2.4, 0.24, 1.5), 0.06, Color(0.85, 0.85, 0.84))  # air conditioning
	for i in 3:
		k.box(Vector3(-5.5, 1.5, -0.6 + i * 0.6), Vector3(0.04, 0.24, 0.5), BLACK, "")
	_wheels([-3.2, 3.55], 0.48, 1.08, 0.3, true)
	_beam(5.5)
	k.shade(5.4, 1.2)
	k.save("Car_Bus", true)
