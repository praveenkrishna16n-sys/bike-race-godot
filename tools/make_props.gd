extends SceneTree
## Models of everything beside the road except buildings and cars. Run from the project folder:
##   godot --headless --path . -s tools/make_props.gd
## Street and roadside things face the road with their -Z side when they stand on its right.

const Kit := preload("res://tools/mesh_kit.gd")
const IRON := Color(0.15, 0.16, 0.17)
const STEEL := Color(0.62, 0.64, 0.66)
const WOOD := Color(0.5, 0.34, 0.21)
const BARK := Color(0.33, 0.25, 0.18)
var k: Kit
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	for f: Callable in [_street_lamp, _traffic_light.bind(true), _traffic_light.bind(false), _railing, _bench, _bin, _planter, _bus_stop, _cafe, _hydrant, _post_box, _bollard, _kiosk,
			_tree.bind("TreeStreet", 5, 2.5, 6.2, 1.9), _tree.bind("TreeOak", 11, 2.0, 8.0, 3.1), _tree.bind("TreeAsh", 23, 3.0, 10.0, 2.4), _pine.bind("PineTall", 31, 12.0), _pine.bind("PineSmall", 37, 7.0),
			_tree.bind("TreeStreetFar", 5, 2.5, 6.2, 1.9, true), _tree.bind("TreeOakFar", 11, 2.0, 8.0, 3.1, true), _tree.bind("TreeAshFar", 23, 3.0, 10.0, 2.4, true), _pine.bind("PineTallFar", 31, 12.0, true), _pine.bind("PineSmallFar", 37, 7.0, true),
			_bush, _grass, _flowers, _reeds, _rock.bind("RockA", 3), _rock.bind("RockB", 8), _guard_rail, _fence, _hay, _power_pole, _chevron.bind(false), _chevron.bind(true), _billboard, _farmhouse, _barn, _windmill, _blades, _gantry, _tyres, _flag, _stand]:
		rng.seed = 1
		k = Kit.new()
		k.xf = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		f.call()
	quit()


func _finish(rough: float, metal := 0.0) -> void:
	k.rough = rough
	k.metal = metal


# ---------------------------------------------------------------- street
func _street_lamp() -> void:
	_finish(0.45, 0.3)
	k.lathe(Transform3D(), [Vector2(0.26, 0), Vector2(0.26, 0.12), Vector2(0.17, 0.2), Vector2(0.17, 0.95), Vector2(0.2, 1.0), Vector2(0.11, 1.1), Vector2(0.075, 5.6)], 6, IRON)
	k.lathe(Transform3D(Basis(), Vector3(0, 5.5, 0)), [Vector2(0.12, 0), Vector2(0.12, 0.08), Vector2(0.07, 0.1)], 6, Color(0.75, 0.6, 0.32))
	k.tube([Vector3(0, 5.6, 0), Vector3(0, 6.5, 0.08), Vector3(0, 7.1, 0.5), Vector3(0, 7.35, 1.2), Vector3(0, 7.38, 2.1)], [0.075, 0.07, 0.06, 0.05, 0.045], 5, IRON)
	k.tube([Vector3(0, 6.2, 0.05), Vector3(0, 6.55, 0.5), Vector3(0, 7.2, 0.95)], 0.025, 4, IRON)
	k.box(Vector3(0, 7.34, 2.45), Vector3(0.3, 0.14, 0.95), IRON, "")
	k.box(Vector3(0, 7.43, 2.4), Vector3(0.2, 0.06, 0.7), IRON.lightened(0.1))
	k.glow = Vector2(9, 1)
	k.quad("Prop", [Vector3(0.12, 7.265, 2.05), Vector3(-0.12, 7.265, 2.05), Vector3(-0.12, 7.265, 2.86), Vector3(0.12, 7.265, 2.86)], Color(1, 0.88, 0.66))
	k.glare(Vector3(0, 7.2, 2.45), Vector3.ZERO, 1.5, Color(1, 0.8, 0.5))
	k.glow = Vector2.ZERO
	_finish(0.8)
	for y: float in [3.3, 5.0]:  # a banner on two brackets
		k.box(Vector3(0.42, y, 0), Vector3(0.8, 0.04, 0.04), IRON, "")
	for face: float in [1.0, -1.0]:
		var p := [Vector3(0.12, 3.34, 0.01 * face), Vector3(0.78, 3.34, 0.01 * face), Vector3(0.78, 4.98, 0.01 * face), Vector3(0.12, 4.98, 0.01 * face)]
		k.quad("Sign", p if face > 0 else [p[1], p[0], p[3], p[2]], Color(1, 1, 1, 0.3), [Vector2(0.1, 0.5), Vector2(0.9, 0.5), Vector2(0.9, 1), Vector2(0.1, 1)], Vector2(0, 1))
		for i in 3:
			var y := 3.5 + i * 0.16
			var q := [Vector3(0.12, y, 0.014 * face), Vector3(0.78, y + 0.3, 0.014 * face), Vector3(0.78, y + 0.38, 0.014 * face), Vector3(0.12, y + 0.08, 0.014 * face)]
			k.quad("Prop", q if face > 0 else [q[1], q[0], q[3], q[2]], Color(0.95, 0.95, 0.93))
	k.save("StreetLamp")
	k = Kit.new()  # its light on the ground
	k.quad("Pool", [Vector3(-8.5, 0, 6.5), Vector3(8.5, 0, 6.5), Vector3(8.5, 0, -6.5), Vector3(-8.5, 0, -6.5)], Color(1.0, 0.74, 0.43), [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	k.save("LampPool")


## Faces riders coming from -X. With an arm it reaches out over the road.
func _traffic_light(arm: bool) -> void:
	_finish(0.45, 0.2)
	k.xf = Transform3D()
	k.lathe(Transform3D(), [Vector2(0.24, 0), Vector2(0.24, 0.35), Vector2(0.1, 0.45), Vector2(0.075, 6.0 if arm else 3.5)], 8, IRON)
	var head := func(at: Vector3) -> void:
		k.soft_box(at, Vector3(0.24, 1.0, 0.36), 0.05, Color(0.07, 0.07, 0.075))
		k.box(at + Vector3(-0.09, 0, 0), Vector3(0.02, 1.24, 0.6), Color(0.05, 0.05, 0.055), "")
		k.glare(at + Vector3(-0.2, -0.31, 0), Vector3.LEFT, 0.55, Color(0.25, 1.0, 0.6), 0.3)
		for i in 3:
			var y := at.y + 0.31 - i * 0.31
			var lens := Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(at.x - 0.125, y, at.z))
			k.glow = Vector2(7 if i == 2 else 0, 0)
			k.lathe(lens, [Vector2(0.0, 0.03), Vector2(0.11, 0.0)].duplicate(), 10, [Color(0.3, 0.05, 0.04), Color(0.32, 0.2, 0.04), Color(0.15, 1.0, 0.45)][i])
			k.lathe(lens, [Vector2(0.11, 0.0), Vector2(0.0, 0.03)], 10, [Color(0.3, 0.05, 0.04), Color(0.32, 0.2, 0.04), Color(0.15, 1.0, 0.45)][i])
			k.glow = Vector2.ZERO
			for s in 5:  # the hood over each lens
				var a0 := lerpf(-0.2, PI + 0.2, s / 5.0)
				var a1 := lerpf(-0.2, PI + 0.2, (s + 1) / 5.0)
				var p := [Vector3(at.x - 0.12, y + sin(a0) * 0.14, at.z + cos(a0) * 0.14), Vector3(at.x - 0.3, y + sin(a0) * 0.14, at.z + cos(a0) * 0.14), Vector3(at.x - 0.3, y + sin(a1) * 0.14, at.z + cos(a1) * 0.14), Vector3(at.x - 0.12, y + sin(a1) * 0.14, at.z + cos(a1) * 0.14)]
				k.quad("Prop", p, Color(0.05, 0.05, 0.055))
				k.quad("Prop", [p[1], p[0], p[3], p[2]], Color(0.05, 0.05, 0.055))
	head.call(Vector3(-0.18, 2.9, 0))
	k.box(Vector3(0.12, 1.15, 0), Vector3(0.12, 0.26, 0.16), Color(0.85, 0.68, 0.1))
	if arm:
		k.tube([Vector3(0, 5.7, 0), Vector3(0, 6.05, -1.0), Vector3(0, 6.15, -4.6)], [0.07, 0.06, 0.045], 6, IRON)
		head.call(Vector3(-0.18, 5.9, -2.6))
		head.call(Vector3(-0.18, 5.95, -4.5))
	k.save("TrafficMast" if arm else "TrafficLight")


## 3 m of pedestrian railing from the post at x = 0; only its road side (-Z) is modelled.
func _railing() -> void:
	_finish(0.5, 0.2)
	k.xf = Transform3D()
	var green := Color(0.12, 0.24, 0.2)
	k.lathe(Transform3D(), [Vector2(0.065, 0), Vector2(0.045, 0.09), Vector2(0.045, 1.08), Vector2(0.065, 1.13), Vector2(0.0, 1.21)], 5, [green, green, Color(0.8, 0.66, 0.3), Color(0.8, 0.66, 0.3)])
	for y: Array in [[1.0, 0.055], [0.86, 0.03], [0.16, 0.04]]:
		k.box(Vector3(1.5, y[0], 0), Vector3(2.92, y[1], y[1] * 0.9), green, "lrfd" if y[0] > 0.9 else "lrfdt")
	for i in 19:
		var x := 0.15 + i * 0.15
		k.quad("Prop", [Vector3(x + 0.012, 0.16, 0), Vector3(x - 0.012, 0.16, 0), Vector3(x - 0.012, 0.88, 0), Vector3(x + 0.012, 0.88, 0)], green)
	k.save("Railing")


func _bench() -> void:
	for s: float in [-0.75, 0.75]:
		_finish(0.5, 0.4)
		k.box(Vector3(s, 0.22, 0.05), Vector3(0.06, 0.44, 0.44), IRON)
		k.box(Vector3(s, 0.62, -0.2), Vector3(0.06, 0.5, 0.06), IRON)
		k.box(Vector3(s, 0.64, 0.08), Vector3(0.06, 0.05, 0.5), IRON, "")
	_finish(0.7)
	for i in 4:
		k.box(Vector3(0, 0.45, -0.12 + i * 0.12), Vector3(1.8, 0.04, 0.1), WOOD.lightened(0.05 * (i % 2)), "")
	for i in 3:
		k.box(Vector3(0, 0.58 + i * 0.13, -0.2 - i * 0.02), Vector3(1.8, 0.1, 0.035), WOOD.lightened(0.05 * (i % 2)), "")
	k.save("Bench")


func _bin() -> void:
	_finish(0.5, 0.2)
	var g := Color(0.13, 0.22, 0.18)
	k.lathe(Transform3D(), [Vector2(0.2, 0), Vector2(0.27, 0.08), Vector2(0.3, 0.78), Vector2(0.32, 0.8), Vector2(0.32, 0.84), Vector2(0.24, 0.85)], 10, [g.darkened(0.3), g, g, Color(0.75, 0.6, 0.3), g])
	for i in 3:
		var a := i * TAU / 3
		k.box(Vector3(sin(a) * 0.24, 0.96, cos(a) * 0.24), Vector3(0.04, 0.24, 0.04), g)
	k.lathe(Transform3D(Basis(), Vector3(0, 1.06, 0)), [Vector2(0.33, 0), Vector2(0.33, 0.04), Vector2(0.0, 0.2)], 10, g)
	k.save("Bin")


func _planter() -> void:
	_finish(0.85)
	k.soft_box(Vector3(0, 0.27, 0), Vector3(1.7, 0.54, 0.7), 0.05, Color(0.62, 0.6, 0.56))
	k.box(Vector3(0, 0.545, 0), Vector3(1.5, 0.02, 0.5), Color(0.2, 0.14, 0.1), "dlrfb")
	var mid := Vector3(0, 0.6, 0)
	for i in 11:
		var x := rng.randf_range(-0.7, 0.7)
		var a := rng.randf() * PI
		k.leaf(Vector2i(i % 2, 0), Vector3(x, 0.42, rng.randf_range(-0.15, 0.15)), Vector3(x * 1.1, rng.randf_range(1.0, 1.35), rng.randf_range(-0.3, 0.3)), Vector3(cos(a), 0, sin(a)) * 0.9, mid, Color(0.46, 0.5, 0.4), 0.3)
	_finish(0.7)
	for i in 26:
		var c: Color = [Color(0.92, 0.35, 0.42), Color(0.98, 0.82, 0.3), Color(0.96, 0.95, 0.92)][i % 3]
		k.ball(Vector3(rng.randf_range(-0.78, 0.78), rng.randf_range(0.8, 1.2), rng.randf_range(-0.34, 0.34)), Vector3.ONE * 0.05, 4, 2, c)
	k.save("Planter")


func _bus_stop() -> void:
	_finish(0.4, 0.3)
	for x: float in [-2.0, 2.0]:
		for z: float in [-0.7, 0.55]:
			k.box(Vector3(x, 1.25, z), Vector3(0.09, 2.5, 0.09), IRON)
	k.box(Vector3(0, 2.56, -0.02), Vector3(4.5, 0.14, 1.75), IRON.lightened(0.05), "")
	k.box(Vector3(0, 2.68, -0.02), Vector3(4.2, 0.1, 1.5), Color(0.75, 0.77, 0.78))
	k.glow = Vector2(3, 1)
	k.box(Vector3(0, 2.485, 0), Vector3(3.6, 0.02, 0.16), Color(1, 0.96, 0.88), "tlrfb")
	k.glow = Vector2.ZERO
	for x: float in [-0.66, 0.66]:  # clear glass: only its frame and two frosted bands show
		k.box(Vector3(x, 1.32, -0.7), Vector3(0.04, 2.1, 0.04), IRON, "")
	for y: float in [0.3, 2.35]:
		k.box(Vector3(0, y, -0.7), Vector3(3.96, 0.05, 0.04), IRON, "")
	for y: float in [1.0, 1.55]:
		k.box(Vector3(0, y, -0.7), Vector3(3.9, 0.07, 0.01), Color(0.86, 0.89, 0.9), "")
	_finish(0.7)
	k.box(Vector3(-0.3, 0.5, -0.45), Vector3(2.6, 0.07, 0.4), WOOD, "")
	for x: float in [-1.4, 0.8]:
		k.box(Vector3(x, 0.25, -0.45), Vector3(0.07, 0.5, 0.34), IRON)
	k.box(Vector3(2.0, 1.3, -0.08), Vector3(0.16, 2.0, 1.16), IRON, "")  # poster box at the end
	for face: float in [1.0, -1.0]:
		var x := 2.0 + 0.085 * face
		var p := [Vector3(x, 0.8, 0.44), Vector3(x, 0.8, -0.6), Vector3(x, 1.8, -0.6), Vector3(x, 1.8, 0.44)]
		k.quad("Sign", p if face > 0 else [p[1], p[0], p[3], p[2]], Color.WHITE, [Vector2(0.18, 1), Vector2(0.82, 1), Vector2(0.82, 0), Vector2(0.18, 0)], Vector2(0, 3))
	k.box(Vector3(-2.5, 1.4, 0.55), Vector3(0.07, 2.8, 0.07), IRON)
	k.box(Vector3(-2.5, 2.6, 0.55), Vector3(0.62, 0.62, 0.05), Color(0.12, 0.34, 0.62), "")
	k.box(Vector3(-2.5, 2.6, 0.58), Vector3(0.36, 0.3, 0.02), Color(0.95, 0.95, 0.95), "")
	k.save("BusStop")


## Two tables under parasols, with chairs.
func _cafe() -> void:
	for t: float in [-1.25, 1.25]:
		_finish(0.5, 0.3)
		k.lathe(Transform3D(Basis(), Vector3(t, 0, 0)), [Vector2(0.24, 0), Vector2(0.24, 0.03), Vector2(0.03, 0.06), Vector2(0.03, 2.35)], 6, IRON)
		k.lathe(Transform3D(Basis(), Vector3(t, 0.7, 0)), [Vector2(0.0, 0), Vector2(0.38, 0.0), Vector2(0.38, 0.035), Vector2(0.0, 0.035)], 10, Color(0.85, 0.83, 0.78))
		_finish(0.8)
		for i in 8:  # parasol: striped cloth
			var a0 := i * TAU / 8
			var a1 := (i + 1) * TAU / 8
			var rim := func(a: float, r: float, y: float) -> Vector3: return Vector3(t + sin(a) * r, y, cos(a) * r)
			var c := Color.WHITE if i % 2 else Color(0.78, 0.78, 0.78)
			var uv := Vector2(0.25 if i % 2 else 0.75, 0.9)
			k.quad("Sign", [rim.call(a0, 1.15, 2.05), rim.call(a1, 1.15, 2.05), Vector3(t, 2.55, 0), Vector3(t, 2.55, 0)], Color.WHITE, uv, Vector2(0, 2))
			k.quad("Sign", [rim.call(a1, 1.14, 2.04), rim.call(a0, 1.14, 2.04), Vector3(t, 2.5, 0), Vector3(t, 2.5, 0)], Color(0.55, 0.55, 0.55), uv, Vector2(0, 2))
			k.quad("Sign", [rim.call(a0, 1.16, 1.88), rim.call(a1, 1.16, 1.88), rim.call(a1, 1.15, 2.05), rim.call(a0, 1.15, 2.05)], c, uv, Vector2(0, 2))
		for s: float in [-1.0, 1.0]:
			var x: float = t + s * 0.62
			k.box(Vector3(x, 0.45, 0), Vector3(0.4, 0.04, 0.4), WOOD.lightened(0.12), "")
			k.box(Vector3(x + s * 0.19, 0.72, 0), Vector3(0.03, 0.42, 0.38), WOOD.lightened(0.12), "")
			for c: Vector2 in [Vector2(-0.17, -0.17), Vector2(0.17, -0.17), Vector2(0.17, 0.17), Vector2(-0.17, 0.17)]:
				k.box(Vector3(x + c.x, 0.22, c.y), Vector3(0.03, 0.44, 0.03), IRON)
	k.save("Cafe")


func _hydrant() -> void:
	_finish(0.5, 0.1)
	var red := Color(0.72, 0.12, 0.08)
	k.lathe(Transform3D(), [Vector2(0.17, 0), Vector2(0.17, 0.05), Vector2(0.11, 0.07), Vector2(0.11, 0.5), Vector2(0.14, 0.52), Vector2(0.14, 0.57), Vector2(0.1, 0.66), Vector2(0.03, 0.72), Vector2(0.0, 0.76)], 10, red)
	for s: float in [-1.0, 1.0]:
		k.lathe(Transform3D(Basis(Vector3.BACK, -s * PI / 2), Vector3(s * 0.1, 0.4, 0)), [Vector2(0.06, 0), Vector2(0.06, 0.08), Vector2(0.0, 0.09)], 8, Color(0.82, 0.8, 0.74))
	k.save("Hydrant")


func _post_box() -> void:
	_finish(0.4, 0.1)
	var red := Color(0.7, 0.07, 0.06)
	k.lathe(Transform3D(), [Vector2(0.28, 0), Vector2(0.28, 0.12), Vector2(0.24, 0.14), Vector2(0.24, 1.25), Vector2(0.29, 1.28), Vector2(0.29, 1.36), Vector2(0.2, 1.46), Vector2(0.0, 1.5)], 14, [IRON, IRON, red, red, red, red, red])
	k.box(Vector3(0, 1.1, 0.235), Vector3(0.28, 0.05, 0.03), Color(0.04, 0.04, 0.04), "")
	k.box(Vector3(0, 0.78, 0.24), Vector3(0.2, 0.26, 0.02), Color(0.93, 0.92, 0.88), "")
	k.save("PostBox")


func _bollard() -> void:
	_finish(0.45, 0.3)
	k.lathe(Transform3D(), [Vector2(0.11, 0), Vector2(0.11, 0.06), Vector2(0.07, 0.1), Vector2(0.065, 0.72), Vector2(0.066, 0.8), Vector2(0.09, 0.84), Vector2(0.075, 0.95), Vector2(0.0, 1.0)], 8, [IRON, IRON, IRON, Color(0.9, 0.9, 0.88), IRON, IRON, IRON])
	k.save("Bollard")


## A newsstand: hexagonal, green, domed.
func _kiosk() -> void:
	_finish(0.5, 0.1)
	var g := Color(0.1, 0.24, 0.2)
	k.lathe(Transform3D(Basis(Vector3.UP, PI / 6), Vector3.ZERO), [Vector2(1.3, 0), Vector2(1.3, 0.9), Vector2(1.24, 0.95), Vector2(1.24, 2.3), Vector2(1.6, 2.36), Vector2(1.6, 2.55), Vector2(1.2, 2.75), Vector2(0.7, 3.2), Vector2(0.14, 3.42), Vector2(0.08, 3.8), Vector2(0.0, 3.95)], 6,
		[g, g, Color(0.2, 0.2, 0.2), g, Color(0.82, 0.68, 0.36), g, g, g, Color(0.82, 0.68, 0.36), Color(0.82, 0.68, 0.36)])
	k.glow = Vector2(1.5, 1)
	k.box(Vector3(0, 1.6, 1.09), Vector3(1.0, 1.2, 0.03), Color(0.9, 0.78, 0.56), "")
	k.glow = Vector2.ZERO
	_finish(0.8)
	for i in 14:  # magazines
		var c: Color = [Color(0.8, 0.2, 0.16), Color(0.95, 0.8, 0.3), Color(0.2, 0.4, 0.62), Color(0.92, 0.9, 0.86), Color(0.3, 0.52, 0.34)][i % 5]
		k.box(Vector3(-0.42 + (i % 7) * 0.14, 1.25 + (i / 7) * 0.34, 1.13 - (i / 7) * 0.015), Vector3(0.12, 0.26, 0.02), c, "")
	k.box(Vector3(0, 0.98, 1.3), Vector3(1.2, 0.05, 0.4), WOOD, "")
	k.save("Kiosk")


# ---------------------------------------------------------------- plants
## far: the same tree with a sixth of the triangles.
func _tree(model: String, seed: int, bole: float, tall: float, spread: float, far := false) -> void:
	k.xf = Transform3D()
	rng.seed = seed
	_finish(0.95)
	if model == "TreeStreet":
		k.box(Vector3(0, 0.01, 0), Vector3(1.3, 0.03, 1.3), IRON)
		k.box(Vector3(0, 0.02, 0), Vector3(0.7, 0.03, 0.7), Color(0.2, 0.15, 0.1))
	var mid := Vector3(0, bole + (tall - bole) * 0.52, 0)
	var up := (tall - bole) * 0.52
	var r0 := tall * 0.028
	k.tube([Vector3(0, -0.3, 0), Vector3(0, 0.12, 0), Vector3(rng.randf_range(-0.08, 0.08), bole * 0.6, rng.randf_range(-0.08, 0.08)), Vector3(rng.randf_range(-0.15, 0.15), bole * 1.15, 0.1), mid + Vector3(0, up * 0.3, 0)],
		[r0 * 1.7, r0 * 1.15, r0, r0 * 0.8, r0 * 0.2], 3 if far else 7, BARK)
	for i in (0 if far else 6):
		var a := i * TAU / 6 + rng.randf_range(-0.4, 0.4)
		var from := Vector3(0, bole * rng.randf_range(0.8, 1.3), 0)
		var to := mid + Vector3(cos(a) * spread * 0.7, rng.randf_range(-0.3, 0.45) * up, sin(a) * spread * 0.7)
		k.tube([from, from.lerp(to, 0.5) + Vector3(0, 0.12, 0), to], [r0 * 0.55, r0 * 0.34, r0 * 0.1], 5, BARK)
	# The crown is several clumps of leaf sprays, so light and shade fall across it as on a real tree.
	var clumps := [[mid + Vector3(0, up * 0.52, 0), 0.62], [mid, 0.72]]
	for i in 7:
		var a := i * TAU / 7 + rng.randf_range(-0.25, 0.25)
		clumps.append([mid + Vector3(cos(a) * spread * 0.62, up * (0.18 if i % 2 else -0.32) + rng.randf_range(-0.1, 0.1) * up, sin(a) * spread * 0.62), rng.randf_range(0.46, 0.58)])
	for clump: Array in clumps:
		var c: Vector3 = clump[0]
		var r: float = clump[1] * spread
		var hue := rng.randf_range(0.95, 1.12)
		if far:  # two crossed cards for each clump
			for i in 2:
				var height := (c.y - mid.y) / up
				var light := 0.31 + 0.1 * height
				var turn := c.x * 7.0 + i * PI / 2
				k.leaf(Vector2i(i, 0), c - Vector3(0, r * 1.12, 0), c + Vector3(0, r * 1.12, 0), Vector3(cos(turn), 0, sin(turn)) * r * 2.5, (c + mid) / 2.0 - Vector3(0, up * 0.25, 0), Color(light * hue * 0.94, light * 0.82, light * 0.74), 0.0)
			continue
		for i in 9:
			var y := 1.0 - 2.0 * (i + 0.5) / 9.0
			var a := i * 2.39996 + c.x
			var out := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
			var p := c + out * r * Vector3(0.68, 0.62, 0.68)
			var face := a + rng.randf_range(-0.8, 0.8)  # cards stand up and look outwards: riders see trees from the side
			var lie := Vector3(-sin(face), rng.randf_range(-0.3, 0.3), cos(face)).normalized()
			var rise := Vector3(-cos(face) * 0.45 * y, 1.0, -sin(face) * 0.45 * y).normalized()
			var size := r * rng.randf_range(0.66, 0.86)
			var height := (p.y - mid.y) / up  # -1 at the bottom of the crown, 1 at the top
			var light := 0.31 + 0.1 * height + 0.05 * y + rng.randf_range(-0.03, 0.04)
			k.leaf(Vector2i(i % 2, 0), p - rise * size, p + rise * size, lie * size * 2.0, (c + mid) / 2.0 - Vector3(0, up * 0.25, 0), Color(light * hue * 0.94, light * 0.82, light * 0.74), clampf(0.5 + 0.4 * height, 0.1, 1.0))
	k.save(model)


func _pine(model: String, seed: int, tall: float, far := false) -> void:
	k.xf = Transform3D()
	rng.seed = seed
	_finish(0.95)
	var r0 := tall * 0.022
	k.tube([Vector3(0, -0.3, 0), Vector3(0, tall * 0.5, 0), Vector3(0, tall * 0.97, 0)], [r0 * 1.4, r0 * 0.8, 0.02], 3 if far else 6, BARK.darkened(0.1))
	var layers := 8 if far else 13
	for j in layers:
		var f := j / float(layers - 1)
		var y := lerpf(tall * 0.14, tall * 0.93, f)
		var reach := lerpf(tall * 0.25, tall * 0.05, pow(f, 0.85))
		var n := 3 if far else (7 if j < 6 else 5)
		for i in n:
			var a := (i + 0.5 * (j % 2)) * TAU / n + rng.randf_range(-0.18, 0.18)
			var out := Vector3(cos(a), 0, sin(a))
			var l := reach * rng.randf_range(0.86, 1.12) * (1.1 if far else 1.0)
			var from := Vector3(0, y + l * 0.1, 0)
			var to := from + out * l + Vector3(0, -l * rng.randf_range(0.22, 0.42) + l * 0.35 * f, 0)
			var light := 0.3 + 0.2 * f + rng.randf_range(-0.03, 0.05)
			for tilt: float in [0.62, -0.62]:  # two crossed boughs, so a branch has body from every side
				k.leaf(Vector2i(0, 1), from, to, out.cross(Vector3.UP).rotated(out, tilt) * l * (1.7 if far else 1.05), Vector3(0, y - reach * 0.9, 0), Color(light, light * 1.04, light), 0.2 + 0.5 * f, true)
	k.leaf(Vector2i(0, 1), Vector3(0, tall * 0.88, 0), Vector3(0, tall * 1.03, 0), Vector3(tall * 0.07, 0, 0), Vector3(0, tall * 0.8, 0), Color(0.5, 0.52, 0.5), 0.8, true)
	k.leaf(Vector2i(0, 1), Vector3(0, tall * 0.88, 0), Vector3(0, tall * 1.03, 0), Vector3(0, 0, tall * 0.07), Vector3(0, tall * 0.8, 0), Color(0.5, 0.52, 0.5), 0.8, true)
	k.save(model)


func _bush() -> void:
	k.xf = Transform3D()
	for i in 17:
		var a := i * 2.4
		var f := i / 17.0
		var p := Vector3(cos(a) * 0.62, 0.25 + 0.5 * f, sin(a) * 0.62) * (1.0 - 0.35 * f)
		var lie := Vector3(-sin(a), rng.randf_range(-0.25, 0.25), cos(a)).normalized()
		var rise := Vector3(cos(a) * 0.35, 1.0, sin(a) * 0.35).normalized()
		var light := 0.28 + 0.2 * f
		k.leaf(Vector2i(i % 2, 0), p - rise * 0.55, p + rise * 0.6, lie * 1.25, Vector3(0, 0.1, 0), Color(light, light, light * 0.85), 0.2)
	k.save("Bush")


## A patch of long grass about 1.6 m across.
func _grass() -> void:
	k.xf = Transform3D()
	for i in 9:
		var a := i * 2.4
		var at := Vector3(cos(a), 0, sin(a)) * 0.62 * sqrt(i / 9.0)
		var side := Vector3(cos(i * 1.27), 0, sin(i * 1.27))
		var tall := rng.randf_range(0.45, 0.85)
		var light := rng.randf_range(0.42, 0.62)
		k.leaf(Vector2i(1, 1), at - Vector3(0, 0.05, 0), at + Vector3(rng.randf_range(-0.12, 0.12), tall, 0), side * tall * 1.35, at - Vector3(0, 1.5, 0), Color(light * 1.12, light, light * 0.7), 0.5)
	k.save("Grass")


func _flowers() -> void:
	k.xf = Transform3D()
	_finish(0.7)
	for i in 5:
		var a := i * 2.4
		var at := Vector3(cos(a), 0, sin(a)) * 0.4 * sqrt(i / 5.0)
		k.leaf(Vector2i(1, 1), at, at + Vector3(0, 0.42, 0), Vector3(cos(i * 1.3), 0, sin(i * 1.3)) * 0.6, at - Vector3(0, 1.5, 0), Color(0.5, 0.52, 0.36), 0.4)
	for i in 30:
		var c: Color = [Color(0.86, 0.16, 0.1), Color(0.95, 0.9, 0.84), Color(0.93, 0.76, 0.2)][i % 3]
		var p := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.16, 0.34), rng.randf_range(-0.5, 0.5))
		for s: float in [0.0, PI / 2]:
			var w := Vector3(cos(s), 0, sin(s)) * 0.028
			k.quad("Prop", [p - w, p + w, p + w * 1.3 + Vector3(0, 0.045, 0), p - w * 1.3 + Vector3(0, 0.045, 0)], c)
			k.quad("Prop", [p + w, p - w, p - w * 1.3 + Vector3(0, 0.045, 0), p + w * 1.3 + Vector3(0, 0.045, 0)], c)
	k.save("Flowers")


func _reeds() -> void:
	k.xf = Transform3D()
	for i in 8:
		var a := i * 2.4
		var at := Vector3(cos(a), 0, sin(a)) * 0.7 * sqrt(i / 8.0)
		k.leaf(Vector2i(1, 1), at - Vector3(0, 0.2, 0), at + Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(1.2, 1.9), 0), Vector3(cos(i * 1.27), 0, sin(i * 1.27)) * 1.1, at - Vector3(0, 2, 0), Color(0.56, 0.52, 0.4), 0.8)
	_finish(0.9)
	for i in 7:
		var p := Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(0.7, 1.15), rng.randf_range(-0.55, 0.55))
		k.tube([Vector3(p.x * 0.8, 0, p.z * 0.8), p], 0.01, 3, Color(0.45, 0.46, 0.25))
		k.lathe(Transform3D(Basis(), p), [Vector2(0.0, 0), Vector2(0.035, 0.02), Vector2(0.035, 0.22), Vector2(0.0, 0.26)], 4, Color(0.36, 0.22, 0.13))
	k.save("Reeds")


func _rock(model: String, seed: int) -> void:
	k.xf = Transform3D()
	_finish(0.92)
	rng.seed = seed
	var sides := 13
	var rings := 7
	var bumps := []
	for j in rings + 1:
		var row := []
		for i in sides:
			row.append(rng.randf_range(0.84, 1.1))
		bumps.append(row)
	var at := func(i: int, j: int) -> Vector3:
		var lat := lerpf(-0.45, PI / 2, j / float(rings))
		var lon := (i % sides) * TAU / sides
		var r: float = bumps[j][i % sides] if j < rings else 1.0
		return Vector3(sin(lon) * cos(lat) * 0.62, sin(lat) * 0.5, cos(lon) * cos(lat) * 0.5) * r
	for j in rings:
		for i in sides:
			var y: float = (at.call(i, j) as Vector3).y
			var c := Color(0.4, 0.385, 0.355).lerp(Color(0.54, 0.52, 0.48), y + 0.4)
			if j >= rings - 2 and rng.randf() < 0.45:
				c = Color(0.4, 0.43, 0.26)  # moss
			var p := [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
			var face: Vector3 = ((p[2] - p[0]) as Vector3).cross(p[3] - p[1]).normalized()
			k.quad("Prop", p, c, null, null, p.map(func(v: Vector3) -> Vector3: return (v.normalized() + face * 0.7).normalized()))
	k.save(model)


# ---------------------------------------------------------------- roadside
## 4 m of steel barrier, its beam on the road side.
func _guard_rail() -> void:
	k.xf = Transform3D()
	_finish(0.38, 0.65)
	var wave := [Vector2(0.0, 0.46), Vector2(-0.075, 0.5), Vector2(-0.075, 0.56), Vector2(-0.01, 0.61), Vector2(-0.01, 0.65), Vector2(-0.075, 0.7), Vector2(-0.075, 0.76), Vector2(0.0, 0.8)]
	for i in wave.size() - 1:
		var a: Vector2 = wave[i]
		var b: Vector2 = wave[i + 1]
		k.quad("Prop", [Vector3(4.02, a.y, a.x - 0.05), Vector3(0, a.y, a.x - 0.05), Vector3(0, b.y, b.x - 0.05), Vector3(4.02, b.y, b.x - 0.05)], STEEL)
	k.quad("Prop", [Vector3(0, 0.46, -0.045), Vector3(4.02, 0.46, -0.045), Vector3(4.02, 0.8, -0.045), Vector3(0, 0.8, -0.045)], STEEL.darkened(0.25))
	for x: float in [0.0, 2.0]:
		k.box(Vector3(x, 0.32, 0.03), Vector3(0.1, 1.0, 0.14), STEEL.darkened(0.18))
	k.metal = 0.0
	k.glow = Vector2(2.2, 1)
	k.box(Vector3(0.0, 0.63, -0.07), Vector3(0.05, 0.1, 0.02), Color(1, 0.62, 0.12), "")  # reflector
	k.glow = Vector2.ZERO
	k.save("GuardRail")


## 3 m of split-rail fence from x = 0.
func _fence() -> void:
	k.xf = Transform3D()
	_finish(0.95)
	k.box(Vector3(0, 0.45, 0), Vector3(0.14, 1.3, 0.14), WOOD.darkened(0.15))
	for y: Array in [[0.32, 0.03], [0.62, -0.03], [0.92, 0.02]]:
		k.tube([Vector3(-0.1, y[0] + y[1], 0.05), Vector3(1.5, y[0] - y[1] * 0.4, 0.05), Vector3(3.1, y[0] - y[1], 0.05)], 0.05, 5, WOOD.lightened(0.04))
	k.save("Fence")


func _hay() -> void:
	k.xf = Transform3D()
	_finish(1.0)
	var on_side := Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.62, -0.62))
	k.lathe(on_side, [Vector2(0.0, 0.0), Vector2(0.28, 0.02), Vector2(0.5, 0.0), Vector2(0.64, 0.04), Vector2(0.67, 0.4), Vector2(0.67, 0.84), Vector2(0.64, 1.2), Vector2(0.5, 1.24), Vector2(0.28, 1.22), Vector2(0.0, 1.24)], 16,
		[Color(0.72, 0.58, 0.3), Color(0.62, 0.48, 0.24), Color(0.74, 0.6, 0.32), Color(0.78, 0.65, 0.36), Color(0.72, 0.58, 0.3), Color(0.78, 0.65, 0.36), Color(0.74, 0.6, 0.32), Color(0.62, 0.48, 0.24), Color(0.72, 0.58, 0.3)])
	k.save("Hay")


## A pole and the wires to the next one, 40 m along +X.
func _power_pole() -> void:
	k.xf = Transform3D()
	_finish(0.95)
	k.lathe(Transform3D(), [Vector2(0.17, -0.5), Vector2(0.11, 8.6), Vector2(0.0, 8.7)], 7, WOOD.darkened(0.25))
	k.box(Vector3(0, 7.9, 0), Vector3(0.1, 0.12, 2.3), WOOD.darkened(0.2), "")
	k.box(Vector3(0, 7.1, 0), Vector3(0.1, 0.12, 1.6), WOOD.darkened(0.2), "")
	_finish(0.3)
	for w: Vector2 in [Vector2(7.96, -1.05), Vector2(7.96, 0.35), Vector2(7.96, 1.05), Vector2(7.16, -0.7), Vector2(7.16, 0.7)]:
		k.lathe(Transform3D(Basis(), Vector3(0, w.x, w.y)), [Vector2(0.05, 0), Vector2(0.06, 0.08), Vector2(0.03, 0.14), Vector2(0.0, 0.16)], 6, Color(0.6, 0.72, 0.68))
		var last := Vector3(0, w.x + 0.15, w.y)
		for i in 10:
			var f := (i + 1) / 10.0
			var next := Vector3(f * 40.0, w.x + 0.15 - 4.0 * 0.9 * f * (1.0 - f), w.y)
			for up: float in [0.0, 1.0]:  # a flat strip each way: always about a pixel wide
				var t := Vector3(0, 0.012, 0) if up == 0.0 else Vector3(0, 0, 0.012)
				k.quad("Prop", [last - t, next - t, next + t, last + t], Color(0.1, 0.1, 0.1))
				k.quad("Prop", [next - t, last - t, last + t, next + t], Color(0.1, 0.1, 0.1))
			last = next
	k.save("PowerPole")


## A bend marker board facing riders from -X, its arrow pointing right (+Z) or left.
func _chevron(left: bool) -> void:
	k.xf = Transform3D(Basis.from_scale(Vector3(1, 1, -1 if left else 1)), Vector3.ZERO)
	_finish(0.5)
	for z: float in [-0.5, 0.5]:
		k.box(Vector3(0.05, 0.75, z), Vector3(0.07, 1.6, 0.07), STEEL)
	k.box(Vector3(0, 1.4, 0), Vector3(0.05, 0.86, 1.7), Color(0.95, 0.95, 0.93), "")
	k.glow = Vector2(0.9, 1)
	for i in 2:
		var z := -0.55 + i * 0.72
		var top := [Vector2(z, 1.4 + 0.4), Vector2(z + 0.32, 1.4 + 0.4), Vector2(z + 0.62, 1.4), Vector2(z + 0.3, 1.4)]
		top.reverse()
		k.quad("Prop", top.map(func(p: Vector2): return Vector3(-0.035, p.y, p.x)), Color(0.82, 0.08, 0.05))
		var low := [Vector2(z + 0.3, 1.4), Vector2(z + 0.62, 1.4), Vector2(z + 0.32, 1.0), Vector2(z, 1.0)]
		low.reverse()
		k.quad("Prop", low.map(func(p: Vector2): return Vector3(-0.035, p.y, p.x)), Color(0.82, 0.08, 0.05))
	k.save("ChevronLeft" if left else "ChevronRight")


## 8 x 4 m, facing riders from -X.
func _billboard() -> void:
	k.xf = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3.ZERO)
	_finish(0.6, 0.3)
	for x: float in [-2.6, 2.6]:
		k.box(Vector3(x, 2.6, -0.3), Vector3(0.26, 5.8, 0.26), IRON)
		k.tube([Vector3(x, 0, -2.2), Vector3(x, 4.2, -0.4)], 0.07, 5, IRON)
	k.box(Vector3(0, 5.2, -0.12), Vector3(8.4, 4.4, 0.22), Color(0.2, 0.2, 0.21), "")
	k.box(Vector3(0, 2.9, 0.45), Vector3(8.4, 0.08, 0.8), IRON, "")
	for face in [0]:
		k.quad("Sign", [Vector3(-4, 3.2, 0.0), Vector3(4, 3.2, 0.0), Vector3(4, 7.2, 0.0), Vector3(-4, 7.2, 0.0)], Color.WHITE, [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)], Vector2(0, 3))
	k.glow = Vector2(6, 1)
	for i in 4:
		k.box(Vector3(-3 + i * 2, 3.0, 0.8), Vector3(0.3, 0.06, 0.1), Color(1, 0.93, 0.8), "d")
	k.save("Billboard0")
	# the second poster on the same frame
	var again: ArrayMesh = load("res://assets/world/SM_Billboard0.res").duplicate(true)
	var other := ArrayMesh.new()
	for i in again.get_surface_count():
		var arrays := again.surface_get_arrays(i)
		if again.surface_get_name(i) == "Sign":
			var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			for j in uv2.size():
				uv2[j].x = 1.0
			arrays[Mesh.ARRAY_TEX_UV2] = uv2
		other.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		other.surface_set_name(i, again.surface_get_name(i))
	ResourceSaver.save(other, "res://assets/world/SM_Billboard1.res", ResourceSaver.FLAG_COMPRESS)
	for i in 2:  # and as adverts on a bare end wall
		k = Kit.new()
		k.xf = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3.ZERO)
		_finish(0.6, 0.3)
		k.box(Vector3(0, 0, -0.07), Vector3(10.3, 5.3, 0.12), Color(0.14, 0.14, 0.15), "")
		k.quad("Sign", [Vector3(-5, -2.5, 0), Vector3(5, -2.5, 0), Vector3(5, 2.5, 0), Vector3(-5, 2.5, 0)], Color.WHITE, [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)], Vector2(i, 3))
		k.save("Advert%d" % i)


func _gable_roof(at: Vector3, w: float, d: float, rise: float, over: float, col: Color) -> void:
	for s: float in [-1.0, 1.0]:
		var eave: float = d / 2 + over
		var drop := rise * over / (d / 2)
		var p := [Vector3(-w / 2 - over, -drop, eave), Vector3(w / 2 + over, -drop, eave), Vector3(w / 2 + over, rise, 0), Vector3(-w / 2 - over, rise, 0)]
		if s < 0:
			p = [Vector3(w / 2 + over, -drop, -eave), Vector3(-w / 2 - over, -drop, -eave), Vector3(-w / 2 - over, rise, 0), Vector3(w / 2 + over, rise, 0)]
		var rows := 7
		for i in rows:  # courses of tiles, each a touch proud of the one above
			var a := i / float(rows)
			var b := (i + 1) / float(rows)
			var lift := Vector3(0, 0.07, 0)
			k.quad("Prop", [at + (p[0] as Vector3).lerp(p[3], a) + lift, at + (p[1] as Vector3).lerp(p[2], a) + lift, at + (p[1] as Vector3).lerp(p[2], b), at + (p[0] as Vector3).lerp(p[3], b)], col.lightened(0.05 * (i % 2)))
			k.quad("Prop", [at + (p[0] as Vector3).lerp(p[3], a) - lift * 0.3, at + (p[1] as Vector3).lerp(p[2], a) - lift * 0.3, at + (p[1] as Vector3).lerp(p[2], a) + lift, at + (p[0] as Vector3).lerp(p[3], a) + lift], col.darkened(0.45))
		k.quad("Prop", [at + p[1] - Vector3(0, 0.02, 0), at + p[0] - Vector3(0, 0.02, 0), at + p[3] - Vector3(0, 0.02, 0), at + p[2] - Vector3(0, 0.02, 0)], Color(0.3, 0.22, 0.16))
	k.box(at + Vector3(0, rise + 0.04, 0), Vector3(w + over * 2, 0.12, 0.26), col.darkened(0.15), "")


func _window(at: Vector3, w: float, h: float, shutters: Color, lit: bool) -> void:
	k.box(at, Vector3(w + 0.2, h + 0.2, 0.08), Color(0.93, 0.92, 0.88), "db")
	k.rough = 0.08
	k.glow = Vector2(1.6, 1) if lit else Vector2.ZERO
	k.box(at + Vector3(0, 0, 0.045), Vector3(w, h, 0.01), Color(0.24, 0.31, 0.38) if not lit else Color(0.55, 0.46, 0.32), "dblrt")
	k.glow = Vector2.ZERO
	k.rough = 0.85
	k.box(at + Vector3(0, 0, 0.055), Vector3(0.05, h, 0.03), Color(0.93, 0.92, 0.88), "dbt")
	k.box(at + Vector3(0, 0, 0.055), Vector3(w, 0.05, 0.03), Color(0.93, 0.92, 0.88), "blr")
	if shutters.a > 0:
		for s: float in [-1.0, 1.0]:
			k.box(at + Vector3(s * (w / 2 + 0.34), 0, 0.02), Vector3(0.42, h + 0.1, 0.07), shutters, "db")


func _farmhouse() -> void:
	_finish(0.88)
	var wall := Color(0.86, 0.79, 0.65)
	var tile := Color(0.6, 0.3, 0.2)
	k.box(Vector3(0, 2.6, 0), Vector3(12, 6.0, 7), wall)
	k.box(Vector3(0, 0.2, 0), Vector3(12.2, 1.2, 7.2), Color(0.55, 0.52, 0.47))

	for s: float in [-1.0, 1.0]:  # gable ends
		var p := [Vector3(s * 6.0, 5.6, 3.5 * s), Vector3(s * 6.0, 5.6, -3.5 * s), Vector3(s * 6.0, 8.0, 0), Vector3(s * 6.0, 8.0, 0)]
		k.quad("Prop", p, wall)
	_gable_roof(Vector3(0, 5.6, 0), 12, 7, 2.4, 0.5, tile)
	var blue := Color(0.28, 0.42, 0.46)
	for x: float in [-4.2, -1.6, 1.6, 4.2]:
		_window(Vector3(x, 4.3, 3.52), 0.9, 1.2, blue, x == 1.6)
		if absf(x) > 2.0:
			_window(Vector3(x, 1.7, 3.52), 1.0, 1.4, blue, x < 0)
	k.box(Vector3(0, 1.2, 3.54), Vector3(1.3, 2.4, 0.1), Color(0.36, 0.22, 0.14), "db")
	k.box(Vector3(0, 2.75, 4.2), Vector3(2.6, 0.12, 1.5), tile, "")
	for x: float in [-1.15, 1.15]:
		k.box(Vector3(x, 1.35, 4.8), Vector3(0.14, 2.7, 0.14), WOOD)
	k.box(Vector3(3.6, 8.0, -0.8), Vector3(0.9, 2.2, 0.9), Color(0.55, 0.32, 0.25))
	k.box(Vector3(3.6, 9.15, -0.8), Vector3(1.1, 0.16, 1.1), Color(0.6, 0.57, 0.52))
	k.box(Vector3(8.0, 1.4, -0.4), Vector3(4.2, 3.4, 5.0), wall.darkened(0.08))  # lean-to
	k.quad("Prop", [Vector3(5.9, 3.0, 2.5), Vector3(10.4, 3.0, 2.5), Vector3(10.4, 4.6, -3.1), Vector3(5.9, 4.6, -3.1)], tile.darkened(0.08))
	k.box(Vector3(8.0, 1.2, 2.13), Vector3(2.4, 2.3, 0.06), WOOD.darkened(0.2), "db")
	k.save("Farmhouse")


func _barn() -> void:
	_finish(0.9)
	var red := Color(0.5, 0.15, 0.11)
	var white := Color(0.88, 0.86, 0.8)
	k.box(Vector3(0, 2.2, 0), Vector3(9.0, 5.2, 14), red)
	for face: float in [1.0, -1.0]:  # gambrel ends
		var z: float = 7.0 * face
		var o := [Vector3(-4.5, 4.8, z), Vector3(4.5, 4.8, z), Vector3(3.2, 7.2, z), Vector3(-3.2, 7.2, z)]
		k.quad("Prop", o if face > 0 else [o[1], o[0], o[3], o[2]], red)
		var t := [Vector3(-3.2, 7.2, z), Vector3(3.2, 7.2, z), Vector3(0, 8.8, z), Vector3(0, 8.8, z)]
		k.quad("Prop", t if face > 0 else [t[1], t[0], t[2], t[2]], red)
	var tin := Color(0.5, 0.51, 0.52)
	_finish(0.5, 0.4)
	for s: float in [-1.0, 1.0]:
		var a := [Vector3(4.8 * s, 4.6, 7.4 * s), Vector3(4.8 * s, 4.6, -7.4 * s), Vector3(3.3 * s, 7.3, -7.4 * s), Vector3(3.3 * s, 7.3, 7.4 * s)]
		k.quad("Prop", a, tin)
		var b := [Vector3(3.3 * s, 7.3, 7.4 * s), Vector3(3.3 * s, 7.3, -7.4 * s), Vector3(0, 8.95, -7.4 * s), Vector3(0, 8.95, 7.4 * s)]
		k.quad("Prop", b, tin.lightened(0.06))
	_finish(0.9)
	for i in 22:  # boards
		k.box(Vector3(-4.5 + (i + 0.5) * 9.0 / 22, 2.2, 7.01), Vector3(0.03, 5.2, 0.03), red.darkened(0.3), "dbt")
	for i in 30:
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(s * 4.51, 2.2, -7 + (i + 0.5) * 14.0 / 30), Vector3(0.03, 5.2, 0.03), red.darkened(0.3), "dt")
	k.box(Vector3(0, 1.8, 7.06), Vector3(3.8, 3.6, 0.1), red.darkened(0.12), "db")
	for s: Array in [[Vector3(-1.95, 1.8, 7.12), Vector3(0.18, 3.8, 0.06)], [Vector3(1.95, 1.8, 7.12), Vector3(0.18, 3.8, 0.06)], [Vector3(0, 3.65, 7.12), Vector3(4.1, 0.18, 0.06)], [Vector3(0, 1.8, 7.12), Vector3(0.18, 3.6, 0.06)]]:
		k.box(s[0], s[1], white, "b")
	for s: float in [-1.0, 1.0]:  # crossed braces on the doors
		for d: float in [-1.0, 1.0]:
			var x0: float = s * 0.95 - d * 0.78
			var x1: float = s * 0.95 + d * 0.78
			var n := Vector3(0.07, 0.03 * d, 0)
			k.quad("Prop", [Vector3(x0 - 0.08, 0.1, 7.14), Vector3(x0 + 0.08, 0.1, 7.14), Vector3(x1 + 0.08, 3.5, 7.14), Vector3(x1 - 0.08, 3.5, 7.14)], white)
	_window(Vector3(0, 6.0, 7.0), 1.1, 1.2, Color(0, 0, 0, 0), false)
	k.save("Barn")


func _windmill() -> void:
	k.xf = Transform3D()
	_finish(0.5)
	var w := Color(0.9, 0.91, 0.92)
	k.lathe(Transform3D(), [Vector2(1.9, -2), Vector2(1.7, 4), Vector2(0.95, 52)], 12, w)
	k.soft_box(Vector3(0.6, 53, 0), Vector3(5.4, 2.0, 2.0), 0.4, w)
	k.glow = Vector2(6, 1)
	k.ball(Vector3(2.4, 54.3, 0), Vector3.ONE * 0.22, 6, 4, Color(1, 0.1, 0.06))
	k.glare(Vector3(2.4, 54.3, 0), Vector3.ZERO, 1.6, Color(1, 0.12, 0.08))
	k.save("Turbine")


## The turbine's rotor, turning about X.
func _blades() -> void:
	k.xf = Transform3D()
	_finish(0.5)
	var w := Color(0.92, 0.93, 0.94)
	k.ball(Vector3.ZERO, Vector3(1.5, 1.0, 1.0), 10, 6, w)
	for b in 3:
		var turn := Basis(Vector3.RIGHT, b * TAU / 3)
		var last: Array = []
		for s in 6:
			var f := s / 5.0
			var chord := lerpf(1.3, 0.25, f) if s > 0 else 0.9
			var twist := lerpf(0.5, 0.05, f)
			var mid := Vector3(0, 0.7 + f * 27.0, 0)
			var c := Vector3(-sin(twist), 0, cos(twist)) * chord
			var t := Vector3(cos(twist), 0, sin(twist)) * chord * 0.16
			var row := [mid - c * 0.35, mid + t, mid + c * 0.65, mid - t]
			if not last.is_empty():
				for i in 4:
					var j := (i + 1) % 4
					k.quad("Prop", [turn * last[j], turn * last[i], turn * row[i], turn * row[j]], w)
			last = row
	k.save("Rotor")


# ---------------------------------------------------------------- the start
## Two lattice towers HALF + 1.2 m out and a truss across; the finish banner hangs from it, facing riders from -X.
func _gantry() -> void:
	k.xf = Transform3D()
	_finish(0.45, 0.4)
	var c := Color(0.75, 0.77, 0.79)
	var reach := 6.45
	for s: float in [-1.0, 1.0]:
		var at := Vector3(0, 0, s * reach)
		k.box(at + Vector3(0, 0.15, 0), Vector3(1.5, 0.34, 1.3), Color(0.45, 0.45, 0.44))
		for l: Vector2 in [Vector2(-0.4, -0.4), Vector2(0.4, -0.4), Vector2(0.4, 0.4), Vector2(-0.4, 0.4)]:
			k.box(at + Vector3(l.x, 3.9, l.y), Vector3(0.09, 7.4, 0.09), c)
		for i in 9:
			var y := 0.4 + i * 0.8
			for f in 4:
				var a := Vector3(0.4, 0, 0.4).rotated(Vector3.UP, f * PI / 2)
				var b := Vector3(0.4, 0, 0.4).rotated(Vector3.UP, (f + 1) * PI / 2)
				k.tube([at + a + Vector3(0, y, 0), at + b + Vector3(0, y + 0.8, 0)] if i % 2 else [at + b + Vector3(0, y, 0), at + a + Vector3(0, y + 0.8, 0)], 0.025, 3, c)
	for l: Vector2 in [Vector2(-0.4, 6.7), Vector2(0.4, 6.7), Vector2(0.4, 7.6), Vector2(-0.4, 7.6)]:
		k.box(Vector3(l.x, l.y, 0), Vector3(0.09, 0.09, reach * 2 + 0.8), c, "")
	for i in 14:
		var z := -reach + i * reach / 7.0
		var up := i % 2 == 0
		for x: float in [-0.4, 0.4]:
			k.tube([Vector3(x, 6.7 if up else 7.6, z), Vector3(x, 7.6 if up else 6.7, z + reach / 7.0)], 0.025, 3, c)
		k.tube([Vector3(-0.4, 6.7, z), Vector3(0.4, 6.7, z + reach / 7.0)], 0.02, 3, c)
	_finish(0.8)
	for face: float in [-1.0, 1.0]:  # chequered banner, both faces; the middle stays free for the lights' panel
		for row in 3:
			for col in 30:
				var z := -6.0 + col * 0.4
				var y := 5.35 + row * 0.4
				var x: float = 0.46 * face
				var p := [Vector3(x, y, z), Vector3(x, y, z + 0.4), Vector3(x, y + 0.4, z + 0.4), Vector3(x, y + 0.4, z)]
				k.quad("Prop", p if face < 0 else [p[1], p[0], p[3], p[2]], Color(0.94, 0.94, 0.93) if (row + col) % 2 else Color(0.04, 0.04, 0.045))
	k.box(Vector3(-0.5, 5.95, 0), Vector3(0.12, 1.3, 5.2), Color(0.06, 0.065, 0.075), "")
	k.box(Vector3(-0.55, 6.63, 0), Vector3(0.1, 0.08, 5.3), Color(1, 0.72, 0.05), "")
	k.box(Vector3(-0.55, 5.27, 0), Vector3(0.1, 0.08, 5.3), Color(1, 0.72, 0.05), "")
	k.glow = Vector2(8, 1)
	for i in 6:
		k.box(Vector3(-0.62, 7.75, -5 + i * 2.0), Vector3(0.24, 0.14, 0.42), Color(1, 0.96, 0.88), "")
		k.glare(Vector3(-0.8, 7.72, -5 + i * 2.0), Vector3.LEFT, 1.3, Color(1, 0.94, 0.82))
	k.save("Gantry")


## A stack of painted tyres: a corner's crash barrier.
func _tyres() -> void:
	k.xf = Transform3D()
	_finish(0.9)
	for i in 3:
		for j in 3:
			var c := Color(0.85, 0.12, 0.08) if (i + j) % 2 == 0 and j == 1 else (Color(0.92, 0.92, 0.9) if j == 1 else Color(0.09, 0.09, 0.095))
			k.lathe(Transform3D(Basis(), Vector3(i * 0.62, j * 0.24, 0)), [Vector2(0.28, 0.0), Vector2(0.31, 0.06), Vector2(0.31, 0.17), Vector2(0.28, 0.23), Vector2(0.17, 0.21), Vector2(0.17, 0.08)], 10, c)
	k.save("Tyres")


## A feather flag 3.6 m tall.
func _flag() -> void:
	k.xf = Transform3D()
	_finish(0.5, 0.3)
	k.lathe(Transform3D(), [Vector2(0.22, 0), Vector2(0.22, 0.05), Vector2(0.03, 0.08), Vector2(0.025, 3.7)], 6, STEEL)
	_finish(0.9)
	for i in 8:
		var y0 := 0.8 + i * 0.36
		var y1 := y0 + 0.36
		var w := func(y: float) -> float: return 0.78 * (1.0 - pow(clampf((y - 2.4) / 1.35, 0, 1), 2.0))
		var cols := 4 if i < 2 else 1  # a chequered foot under a plain amber sail
		for face: float in [1.0, -1.0]:
			for c in cols:
				var at := func(u: float, y: float) -> Vector3: return Vector3(0.03 + w.call(y) * u, y, 0.01 * face + 0.05 * u)
				var u0 := c / float(cols)
				var u1 := (c + 1) / float(cols)
				var p := [at.call(u0, y0), at.call(u1, y0), at.call(u1, y1), at.call(u0, y1)]
				var col := Color(1.0, 0.6, 0.02) if i > 1 else (Color(0.93, 0.93, 0.92) if (c + i) % 2 else Color(0.04, 0.04, 0.045))
				k.quad("Prop", p if face > 0 else [p[1], p[0], p[3], p[2]], col)
	k.save("Flag")


## 12 m of covered grandstand with a crowd, facing the road.
func _stand() -> void:
	_finish(0.8)
	var steps := 5
	for i in steps:
		k.box(Vector3(0, 0.35 + i * 0.25, -1.0 - i * 0.85), Vector3(12, 0.7 + i * 0.5, 0.86), Color(0.58, 0.58, 0.57))
		k.box(Vector3(0, 0.95 + i * 0.5, -1.2 - i * 0.85), Vector3(11.6, 0.08, 0.36), [Color(0.12, 0.3, 0.6), Color(0.85, 0.85, 0.84)][i % 2], "")
	for x: float in [-5.9, -2.0, 2.0, 5.9]:
		k.box(Vector3(x, 3.3, -5.3), Vector3(0.16, 6.6, 0.16), STEEL)
		k.tube([Vector3(x, 5.2, -5.3), Vector3(x, 6.35, -1.5)], 0.05, 4, STEEL)
	k.box(Vector3(0, 6.55, -3.0), Vector3(12.6, 0.14, 6.0), Color(0.86, 0.87, 0.88), "")
	k.box(Vector3(0, 6.35, 0.02), Vector3(12.6, 0.55, 0.08), Color(1, 1, 1, 0), "", "Sign", Vector2(3, 1))
	k.box(Vector3(0, 1.0, -0.5), Vector3(12, 0.06, 0.06), STEEL, "")
	k.box(Vector3(0, 0.55, -0.52), Vector3(12, 0.8, 0.04), Color(1, 1, 1, 0), "b", "Sign", Vector2(5, 1))
	for i in steps:
		for j in 19:
			if rng.randf() < 0.82:
				_person(Vector3(-5.6 + j * 0.62 + rng.randf_range(-0.08, 0.08), 0.99 + i * 0.5, -1.2 - i * 0.85), true)
	k.save("Stand")
	for n in 3:
		k = Kit.new()
		k.xf = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		rng.seed = 90 + n
		for i in 3 - n / 2:
			var spot := Vector3((i - 0.8) * 0.75 + rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.25, 0.25))
			_person(spot, false)
			var keep := k.xf
			k.xf = keep.translated_local(spot)
			k.shade(0.2, 0.2, 0.5, 0.3, 8)
			k.xf = keep
		k.save("People%d" % n)


## A simple spectator, sitting or standing.
func _person(at: Vector3, sitting: bool) -> void:
	_finish(0.9)
	var shirt: Color = [Color(0.75, 0.16, 0.13), Color(0.16, 0.32, 0.56), Color(0.9, 0.88, 0.84), Color(0.93, 0.7, 0.2), Color(0.22, 0.42, 0.3), Color(0.2, 0.2, 0.22), Color(0.6, 0.62, 0.66), Color(0.55, 0.3, 0.5)][rng.randi_range(0, 7)]
	var legs: Color = [Color(0.17, 0.22, 0.33), Color(0.15, 0.15, 0.16), Color(0.5, 0.44, 0.34)][rng.randi_range(0, 2)]
	var skin: Color = [Color(0.9, 0.72, 0.58), Color(0.55, 0.36, 0.25), Color(0.74, 0.53, 0.38), Color(0.4, 0.26, 0.19)][rng.randi_range(0, 3)]
	var hair: Color = [Color(0.1, 0.08, 0.07), Color(0.14, 0.1, 0.08), Color(0.32, 0.2, 0.12), Color(0.42, 0.27, 0.15), Color(0.62, 0.46, 0.25), Color(0.5, 0.48, 0.46), Color(0.75, 0.15, 0.12), Color(0.12, 0.22, 0.42), Color(0.88, 0.86, 0.82)][rng.randi_range(0, 8)]  # the last three are caps
	var hip := 0.05 if sitting else 0.86
	var sides := 5 if sitting else 6  # a stand holds eighty
	if sitting:
		k.box(at + Vector3(0, 0.07, 0.2), Vector3(0.34, 0.15, 0.44), legs, "bd")
		k.box(at + Vector3(0, -0.2, 0.4), Vector3(0.32, 0.42, 0.13), legs, "bdt")
	else:
		for s: float in [-0.09, 0.09]:
			k.box(at + Vector3(s, 0.43, rng.randf_range(-0.06, 0.06)), Vector3(0.14, 0.88, 0.17), legs, "dt")
			k.box(at + Vector3(s, 0.05, 0.05), Vector3(0.13, 0.1, 0.27), Color(0.12, 0.11, 0.1), "d")
	k.lathe(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.62)), at + Vector3(0, hip, 0)), [Vector2(0.17, 0), Vector2(0.19, 0.3), Vector2(0.21, 0.5), Vector2(0.08, 0.6)].slice(1 if sitting else 0), sides, shirt)
	k.lathe(Transform3D(Basis(), at + Vector3(0, hip + 0.58, 0)), [Vector2(0.055, 0), Vector2(0.055, 0.1)], sides - 2, skin)
	k.ball(at + Vector3(0, hip + 0.76, 0), Vector3(0.095, 0.125, 0.105), sides, sides - 3, skin)
	k.ball(at + Vector3(0, hip + 0.785, -0.016), Vector3(0.108, 0.125, 0.112), sides, 3 if not sitting else 2, hair, "Prop", true)
	var wave := rng.randf() < 0.3
	for s: float in [-1.0, 1.0]:
		var shoulder := at + Vector3(s * 0.2, hip + 0.5, 0)
		var elbow := shoulder + (Vector3(s * 0.13, 0.2, 0.06) if wave and s > 0 else Vector3(s * 0.07, -0.27, 0.05))
		var hand := elbow + (Vector3(-s * 0.03, 0.3, 0.05) if wave and s > 0 else Vector3(-s * 0.05, -0.2 if not sitting else -0.05, 0.16))
		k.tube([shoulder, elbow, hand], [0.05, 0.042, 0.035], 3, [shirt, shirt, skin])
