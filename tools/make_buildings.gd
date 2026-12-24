extends SceneTree
## Models of the town's buildings: four styles, three sizes. Run from the project folder:
##   godot --headless --path . -s tools/make_buildings.gd
## The fronts' windows are pictures (tools/make_textures.gd); everything that sticks out is modelled. Front = -Z once saved.

const Kit := preload("res://tools/mesh_kit.gd")
const BAY := 3.2
const GROUND := 4.5   # height of the shops' floor
const DEPTH := 16.0
const IRON := Color(0.13, 0.13, 0.14)
var k: Kit
var wide := 0.0       # of the building in hand
var roof := 0.0


func _initialize() -> void:
	var n := 0
	for style in ["Stone", "Brick", "Glass", "Modern"]:
		for size: Array in [["Low", 5, 4], ["Mid", 4, 6], ["High", 6, 9]]:
			k = Kit.new()
			k.xf = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
			wide = size[1] * BAY
			roof = GROUND + size[2] * BAY
			_walls(style, size[1], size[2], n)
			call("_" + style.to_lower(), size[0], size[1], size[2])
			_shops(style, size[1], n)
			k.save("Building_" + style + size[0])
			k = Kit.new()  # and a plain one for the far end of the street
			k.xf = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
			_walls(style, size[1], size[2], n)
			_far(style, size[0], n)
			k.save("Building_" + style + size[0] + "Far")
			n += 1
	quit()


func _far(style: String, size: String, n: int) -> void:
	var trim: Color = {"Stone": Color(0.86, 0.81, 0.71), "Brick": Color(0.45, 0.2, 0.14), "Glass": Color(0.5, 0.53, 0.56), "Modern": Color(0.88, 0.87, 0.83)}[style]
	k.box(Vector3(0, 1.7, -0.1), Vector3(wide, 3.4, 0.2), Color(0.16, 0.17, 0.18), "bdtlr")
	k.box(Vector3(0, 3.78, 0.1), Vector3(wide, 0.84, 0.24), Color.WHITE, "bd", "Sign", Vector2(n * 3, 1))
	k.box(Vector3(0, 2.9, 0.75), Vector3(wide * 0.8, 0.5, 1.3), Color.WHITE, "bd", "Sign", Vector2(n * 3, 1))  # awnings
	k.box(Vector3(0, GROUND, 0.12), Vector3(wide, 0.24, 0.5), trim, "b")
	if style != "Glass":
		_band(roof - 0.2, [Vector2(0, 0), Vector2(0.45, 0.2), Vector2(0.45, 0.9), Vector2(-0.3, 0.9)], trim)
	if style == "Stone" and size != "High":
		_band(roof + 0.42, [Vector2(-0.3, 0), Vector2(-1.5, 2.95)], Color(0.27, 0.3, 0.35))
	else:
		k.box(Vector3(0, roof + 1.4, -8), Vector3(wide * 0.5, 2.8, 6.0), Color(0.42, 0.43, 0.44), "db")


# ---------------------------------------------------------------- shared parts
## Sweep an outline of [out, up] points round the front and both sides at height y.
func _band(y: float, outline: Array, col: Color, front_only := false) -> void:
	for i in outline.size() - 1:
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[i + 1]
		var corner := func(o: Vector2, at: int) -> Vector3:
			var x := wide / 2 + o.x
			return [Vector3(-x, y + o.y, -DEPTH), Vector3(-x, y + o.y, o.x), Vector3(x, y + o.y, o.x), Vector3(x, y + o.y, -DEPTH)][at]
		for s in ([1] if front_only else [0, 1, 2]):
			k.quad("Prop", [corner.call(a, s), corner.call(a, s + 1), corner.call(b, s + 1), corner.call(b, s)], col)


func _walls(style: String, bays: int, floors: int, n: int) -> void:
	var u := n * 0.25  # start at another window, so neighbours don't match
	var v0 := 1.0 + n * 0.25
	var v1 := v0 - floors / 4.0
	var x := wide / 2
	var deep := DEPTH / BAY / 4.0
	var w := bays / 4.0
	for side: Array in [[Vector3(-x, 0, 0), Vector3(x, 0, 0), w], [Vector3(x, 0, 0), Vector3(x, 0, -DEPTH), deep], [Vector3(x, 0, -DEPTH), Vector3(-x, 0, -DEPTH), w], [Vector3(-x, 0, -DEPTH), Vector3(-x, 0, 0), deep]]:
		var a: Vector3 = side[0]
		var b: Vector3 = side[1]
		k.quad(style, [a + Vector3.UP * GROUND, b + Vector3.UP * GROUND, b + Vector3.UP * roof, a + Vector3.UP * roof], Color.WHITE,
			[Vector2(u, v0), Vector2(u + side[2], v0), Vector2(u + side[2], v1), Vector2(u, v1)])
	var plinth: Color = {"Stone": Color(0.72, 0.67, 0.58), "Brick": Color(0.36, 0.2, 0.16), "Glass": Color(0.25, 0.27, 0.29), "Modern": Color(0.62, 0.62, 0.6)}[style]
	for s: float in [-1.0, 1.0]:  # ground floor sides
		k.box(Vector3(s * (x - 0.1), GROUND / 2 - 0.2, -DEPTH / 2), Vector3(0.2, GROUND + 0.4, DEPTH), plinth, "dtb")
	k.rough = 0.95
	k.quad("Prop", [Vector3(-x, roof - 0.05, 0), Vector3(x, roof - 0.05, 0), Vector3(x, roof - 0.05, -DEPTH), Vector3(-x, roof - 0.05, -DEPTH)], Color(0.4, 0.39, 0.38))
	k.rough = 0.8


## An iron railing along x, between x0 and x1, standing at y and z.
func _iron_rail(x0: float, x1: float, y: float, z: float, h := 0.95) -> void:
	k.rough = 0.5
	k.box(Vector3((x0 + x1) / 2, y + h, z), Vector3(x1 - x0, 0.06, 0.06), IRON)
	k.box(Vector3((x0 + x1) / 2, y + 0.12, z), Vector3(x1 - x0, 0.04, 0.03), IRON)
	var n := int((x1 - x0) / 0.32)
	for i in n + 1:
		var x := lerpf(x0, x1, i / float(n))
		k.quad("Prop", [Vector3(x - 0.02, y, z), Vector3(x + 0.02, y, z), Vector3(x + 0.02, y + h, z), Vector3(x - 0.02, y + h, z)], IRON)
	k.rough = 0.8


func _air_unit(at: Vector3, s := Vector3(2.4, 1.5, 1.8)) -> void:
	k.rough = 0.55
	k.box(at + Vector3(0, s.y / 2 + 0.15, 0), s, Color(0.66, 0.67, 0.67))
	for i in 4:
		k.box(at + Vector3(0, 0.45 + i * s.y * 0.2, s.z / 2 + 0.01), Vector3(s.x * 0.86, 0.09, 0.03), Color(0.3, 0.31, 0.32), "dblr")
	for i in 2:
		k.lathe(Transform3D(Basis(), at + Vector3((i - 0.5) * s.x * 0.48, s.y + 0.15, 0)), [Vector2(0.42, 0), Vector2(0.42, 0.14), Vector2(0.34, 0.14), Vector2(0.0, 0.05)], 10, [Color(0.5, 0.51, 0.52), Color(0.5, 0.51, 0.52), Color(0.12, 0.12, 0.13)])
	k.rough = 0.8


# ---------------------------------------------------------------- street level
func _shops(style: String, bays: int, n: int) -> void:
	var trim: Color = [Color(0.2, 0.27, 0.24), Color(0.2, 0.2, 0.21), Color(0.84, 0.8, 0.72), Color(0.22, 0.26, 0.33), Color(0.38, 0.27, 0.2), Color(0.5, 0.5, 0.49)][n % 6]
	var plan: Array = {4: [2, 2], 5: [2, 1, 2], 6: [2, 1, 3]}[bays]
	var x := -wide / 2
	for i in plan.size():
		var w: float = plan[i] * BAY
		if plan[i] == 1:
			_house_door(x + w / 2, style)
		else:
			_shop(x, w, trim, n * 3 + i, i % 2 == 0 and style != "Glass", (n + i) % 2 == 0)
		x += w
	k.box(Vector3(0, GROUND - 0.12, 0.12), Vector3(wide, 0.24, 0.5), trim if style in ["Glass", "Modern"] else Color(0.8, 0.76, 0.68), "b")


## A shop from x to x + w: pillars, a panelled base, big panes that look into a room, a set-back door, sign board, maybe an awning.
func _shop(x: float, w: float, trim: Color, sign: int, awning: bool, door_left: bool) -> void:
	var dark := trim.darkened(0.35)
	k.rough = 0.45
	for px in [x + 0.2, x + w - 0.2]:
		k.box(Vector3(px, 1.65, 0.02), Vector3(0.4, 3.3, 0.36), trim, "dbt")
		k.box(Vector3(px, 0.3, 0.06), Vector3(0.5, 0.6, 0.36), dark, "db")
		k.box(Vector3(px, 3.22, 0.05), Vector3(0.52, 0.16, 0.42), trim.lightened(0.15), "b")
	var a := x + 0.4
	var b := x + w - 0.4
	var room := b - a
	var door := 1.25
	var d0 := a if door_left else b - door
	var g0 := a + door if door_left else a
	var g1 := b if door_left else b - door
	var pane := func(x0: float, x1: float, y0: float, y1: float, z: float) -> void:
		k.quad("Shop", [Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z)], Color.WHITE,
			[Vector2(x0 - a, y0), Vector2(x1 - a, y0), Vector2(x1 - a, y1), Vector2(x0 - a, y1)], Vector2(room, sign))
	pane.call(g0, g1, 0.6, 3.2, -0.1)
	k.box(Vector3((g0 + g1) / 2, 0.3, -0.06), Vector3(g1 - g0, 0.6, 0.2), trim, "db")  # the base, with panels
	var panels := maxi(int((g1 - g0) / 1.3), 1)
	for i in panels:
		var cx := lerpf(g0, g1, (i + 0.5) / panels)
		k.box(Vector3(cx, 0.32, 0.05), Vector3((g1 - g0) / panels - 0.24, 0.36, 0.03), dark, "dblr")
	k.box(Vector3((g0 + g1) / 2, 0.62, 0.02), Vector3(g1 - g0, 0.07, 0.3), trim.lightened(0.12), "b")  # sill
	for i in panels + 1:  # glazing bars
		k.box(Vector3(lerpf(g0, g1, i / float(panels)), 1.92, -0.06), Vector3(0.07, 2.6, 0.1), dark, "dtb")
	k.box(Vector3((g0 + g1) / 2, 2.62, -0.06), Vector3(g1 - g0, 0.06, 0.1), dark, "blr")
	k.box(Vector3((a + b) / 2, 3.24, -0.05), Vector3(room, 0.1, 0.14), dark, "b")
	# the door, set back between two angled panes' worth of wall
	k.quad("Prop", [Vector3(d0, 0, 0.1), Vector3(d0, 0, -0.8), Vector3(d0, 3.2, -0.8), Vector3(d0, 3.2, 0.1)], dark)
	k.quad("Prop", [Vector3(d0 + door, 0, -0.8), Vector3(d0 + door, 0, 0.1), Vector3(d0 + door, 3.2, 0.1), Vector3(d0 + door, 3.2, -0.8)], dark)
	k.quad("Prop", [Vector3(d0, 0.02, 0.15), Vector3(d0 + door, 0.02, 0.15), Vector3(d0 + door, 0.02, -0.8), Vector3(d0, 0.02, -0.8)], Color(0.35, 0.33, 0.3))
	pane.call(d0 + 0.1, d0 + door - 0.1, 0.25, 3.1, -0.8)
	k.box(Vector3(d0 + door / 2, 0.14, -0.78), Vector3(door, 0.28, 0.08), trim, "dblr")
	for px in [d0 + 0.06, d0 + door - 0.06]:
		k.box(Vector3(px, 1.6, -0.76), Vector3(0.12, 3.2, 0.09), trim, "dtb")
	k.box(Vector3(d0 + door / 2, 2.28, -0.76), Vector3(door, 0.1, 0.09), trim, "blr")
	k.metal = 0.8
	k.rough = 0.3
	k.box(Vector3(d0 + (0.24 if door_left else door - 0.24), 1.15, -0.7), Vector3(0.04, 0.5, 0.05), Color(0.8, 0.68, 0.42))
	k.metal = 0.0
	k.rough = 0.8
	# sign board
	var y0 := 3.36
	var y1 := 4.2
	k.box(Vector3(x + w / 2, (y0 + y1) / 2, 0.1), Vector3(w - 0.06, y1 - y0, 0.24), Color.WHITE, "b", "Sign", Vector2(sign, 1))
	var tw := minf(4.45, w - 0.5)
	var th := tw / 5.333
	k.quad("Sign", [Vector3(x + w / 2 - tw / 2, 3.78 - th / 2, 0.225), Vector3(x + w / 2 + tw / 2, 3.78 - th / 2, 0.225), Vector3(x + w / 2 + tw / 2, 3.78 + th / 2, 0.225), Vector3(x + w / 2 - tw / 2, 3.78 + th / 2, 0.225)],
		Color.WHITE, [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)], Vector2(sign, 0))
	if awning:
		var ax := g0 - 0.1
		var bx := g1 + 0.1
		var cloth := Vector2(sign, 2)
		var u0 := 0.0
		var u1 := roundf((bx - ax) / 0.62)
		k.quad("Sign", [Vector3(ax, 2.62, 1.45), Vector3(bx, 2.62, 1.45), Vector3(bx, 3.34, 0.2), Vector3(ax, 3.34, 0.2)], Color.WHITE, [Vector2(u0, 0.4), Vector2(u1, 0.4), Vector2(u1, 1), Vector2(u0, 1)], cloth)
		k.quad("Sign", [Vector3(bx, 2.62, 1.44), Vector3(ax, 2.62, 1.44), Vector3(ax, 3.33, 0.2), Vector3(bx, 3.33, 0.2)], Color(0.6, 0.6, 0.6), [Vector2(u1, 0), Vector2(u0, 0), Vector2(u0, 0.4), Vector2(u1, 0.4)], cloth)
		var folds := int(u1 * 2)
		for i in folds:  # the scalloped edge, both faces
			var fx := lerpf(ax, bx, i / float(folds))
			var gx := lerpf(ax, bx, (i + 1) / float(folds))
			var mid := (fx + gx) / 2
			var uv := Vector2((i + 0.5) / 2.0, 0.7)
			k.quad("Sign", [Vector3(mid - 0.09, 2.36, 1.46), Vector3(mid + 0.09, 2.36, 1.46), Vector3(gx, 2.62, 1.45), Vector3(fx, 2.62, 1.45)], Color(0.92, 0.92, 0.92), uv, cloth)
		for s: Array in [[ax, 1], [bx, -1]]:
			var tri := [Vector3(s[0], 2.62, 0.2), Vector3(s[0], 2.62, 1.45), Vector3(s[0], 3.34, 0.2), Vector3(s[0], 3.34, 0.2)]
			k.quad("Sign", tri if s[1] > 0 else [tri[1], tri[0], tri[2], tri[2]], Color(0.8, 0.8, 0.8), Vector2(0.2, 0.6), cloth)
	else:
		for lx in [x + w * 0.25, x + w * 0.75]:  # picture lamps over the sign
			k.tube([Vector3(lx, 4.3, 0.2), Vector3(lx, 4.5, 0.45), Vector3(lx, 4.42, 0.68)], 0.025, 4, IRON)
			k.glow = Vector2(5, 1)
			k.lathe(Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(lx, 4.34, 0.72)), [Vector2(0.0, 0.0), Vector2(0.1, 0.0)], 6, Color(1, 0.86, 0.62))
			k.glow = Vector2.ZERO
			k.lathe(Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(lx, 4.34, 0.72)), [Vector2(0.12, 0.0), Vector2(0.04, 0.12)], 6, IRON)


## The way up to the flats: steps, a panelled door under a light, stone round it.
func _house_door(x: float, style: String) -> void:
	var stone: Color = {"Stone": Color(0.8, 0.75, 0.65), "Brick": Color(0.74, 0.69, 0.6), "Glass": Color(0.3, 0.32, 0.34), "Modern": Color(0.7, 0.7, 0.68)}[style]
	var wall: Color = {"Stone": Color(0.72, 0.66, 0.55), "Brick": Color(0.46, 0.2, 0.14), "Glass": Color(0.22, 0.24, 0.26), "Modern": Color(0.84, 0.83, 0.79)}[style]
	k.box(Vector3(x, GROUND / 2, -0.1), Vector3(BAY, GROUND, 0.2), wall, "db")
	k.box(Vector3(x, 0.08, 0.4), Vector3(1.9, 0.16, 0.8), stone)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(x + s * 0.86, 1.65, 0.06), Vector3(0.3, 3.3, 0.26), stone, "db")
	k.box(Vector3(x, 3.35, 0.08), Vector3(2.2, 0.3, 0.34), stone, "b")
	k.box(Vector3(x, 3.6, 0.14), Vector3(2.5, 0.14, 0.5), stone.lightened(0.08), "b")
	k.rough = 0.35
	var wood: Color = {"Stone": Color(0.12, 0.25, 0.2), "Brick": Color(0.12, 0.13, 0.15), "Glass": Color(0.1, 0.11, 0.12), "Modern": Color(0.42, 0.27, 0.16)}[style]
	k.box(Vector3(x, 1.35, 0.02), Vector3(1.42, 2.4, 0.06), wood, "db")
	for s: float in [-1.0, 1.0]:
		for y: Array in [[0.72, 0.72], [1.75, 0.95]]:
			k.box(Vector3(x + s * 0.35, y[0], 0.055), Vector3(0.5, y[1], 0.03), wood.lightened(0.09), "db")
	k.glow = Vector2(2.4, 1)
	k.box(Vector3(x, 2.86, 0.03), Vector3(1.42, 0.5, 0.06), Color(0.95, 0.8, 0.55), "db")  # fanlight
	k.glow = Vector2.ZERO
	k.metal = 0.85
	k.ball(Vector3(x + 0.1, 1.3, 0.1), Vector3.ONE * 0.045, 6, 4, Color(0.85, 0.7, 0.4))
	k.metal = 0.0
	k.rough = 0.8


# ---------------------------------------------------------------- the four styles
func _stone(size: String, bays: int, floors: int) -> void:
	var trim := Color(0.86, 0.81, 0.71)
	_band(GROUND, [Vector2(0, -0.02), Vector2(0.18, 0.02), Vector2(0.3, 0.16), Vector2(0.3, 0.3), Vector2(0.0, 0.34)], trim)
	for f: int in ([1, floors - 1] if size != "Low" else [1]):  # long balconies
		var y := GROUND + f * BAY - 0.02
		k.box(Vector3(0, y, 0.36), Vector3(wide - 0.5, 0.16, 0.72), trim, "b")
		for i in bays * 2 + 1:
			k.box(Vector3(lerpf(-wide / 2 + 0.4, wide / 2 - 0.4, i / (bays * 2.0)), y - 0.2, 0.18), Vector3(0.16, 0.26, 0.34), trim.darkened(0.08), "bt")
		_iron_rail(-wide / 2 + 0.3, wide / 2 - 0.3, y + 0.08, 0.66)
	for s: float in [-1.0, 1.0]:  # corner stones
		for i in int((roof - GROUND) / 0.8):
			if i % 2 == 0:
				k.box(Vector3(s * (wide / 2 - 0.28), GROUND + 0.7 + i * 0.8, 0.02), Vector3(0.62, 0.72, 0.12), trim.darkened(0.04), "db")
	_band(roof - 0.35, [Vector2(0, 0), Vector2(0.12, 0.05), Vector2(0.12, 0.3), Vector2(0.5, 0.42), Vector2(0.62, 0.56), Vector2(0.62, 0.72), Vector2(-0.3, 0.78)], trim)
	for i in bays * 4:
		k.box(Vector3(lerpf(-wide / 2, wide / 2, (i + 0.5) / (bays * 4.0)), roof - 0.05, 0.24), Vector3(0.2, 0.22, 0.3), trim.darkened(0.05), "bt")
	if size == "High":
		_parapet(trim)
		_air_unit(Vector3(-4, roof, -9))
		_air_unit(Vector3(4.5, roof, -7), Vector3(3.4, 1.8, 2.2))
		return
	# a steep slate roof with dormers and chimneys
	var slate := Color(0.27, 0.3, 0.35)
	k.rough = 0.6
	_band(roof + 0.42, [Vector2(-0.3, 0), Vector2(-1.35, 2.7), Vector2(-1.8, 2.95)], slate)
	var top := roof + 3.35
	k.quad("Prop", [Vector3(-wide / 2 + 1.8, top, -1.8), Vector3(wide / 2 - 1.8, top, -1.8), Vector3(wide / 2 - 1.8, top, -DEPTH), Vector3(-wide / 2 + 1.8, top, -DEPTH)], slate.darkened(0.2))
	k.rough = 0.8
	for i in bays:
		var x := lerpf(-wide / 2, wide / 2, (i + 0.5) / bays)
		if absf(x) > wide / 2 - 1.4:
			continue
		var y := roof + 0.6
		k.box(Vector3(x, y + 0.9, -0.95), Vector3(1.3, 1.8, 1.3), trim, "db")
		k.prism(PackedVector2Array([Vector2(x - 0.8, y + 1.8), Vector2(x + 0.8, y + 1.8), Vector2(x, y + 2.35)]), -2.0, -0.2, slate)
		k.rough = 0.08
		k.glow = Vector2(1.6, 1) if i % 2 else Vector2.ZERO
		k.box(Vector3(x, y + 0.92, -0.29), Vector3(0.86, 1.36, 0.02), Color(0.22, 0.29, 0.36) if i % 2 == 0 else Color(0.5, 0.42, 0.3), "dblrt")
		k.glow = Vector2.ZERO
		k.rough = 0.8
		k.box(Vector3(x, y + 0.92, -0.27), Vector3(0.05, 1.36, 0.03), trim, "db")
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * (wide / 2 - 0.9), top + 0.2, -6.0), Vector3(1.0, 2.6, 2.6), Color(0.5, 0.3, 0.24))
		k.box(Vector3(s * (wide / 2 - 0.9), top + 1.55, -6.0), Vector3(1.16, 0.16, 2.8), trim)
		for j in 3:
			k.lathe(Transform3D(Basis(), Vector3(s * (wide / 2 - 0.9), top + 1.6, -6.8 + j * 0.8)), [Vector2(0.17, 0), Vector2(0.13, 0.6), Vector2(0.0, 0.6)], 6, Color(0.62, 0.34, 0.24))


func _parapet(col: Color, h := 0.9) -> void:
	_band(roof, [Vector2(0.0, 0.0), Vector2(0.0, h), Vector2(0.08, h), Vector2(0.08, h + 0.12), Vector2(-0.4, h + 0.12), Vector2(-0.4, 0.0)], col)


func _brick(size: String, bays: int, floors: int) -> void:
	var stone := Color(0.76, 0.71, 0.62)
	var brick := Color(0.5, 0.22, 0.15)
	_band(GROUND, [Vector2(0, 0), Vector2(0.2, 0.0), Vector2(0.24, 0.24), Vector2(0.0, 0.3)], stone)
	_band(roof - 0.1, [Vector2(0, -0.1), Vector2(0.16, 0.0), Vector2(0.16, 0.5), Vector2(0.34, 0.6), Vector2(0.34, 0.95), Vector2(0.44, 1.0), Vector2(0.44, 1.16), Vector2(-0.4, 1.2), Vector2(-0.4, 0)], brick.darkened(0.1))
	for i in bays * 3:
		k.box(Vector3(lerpf(-wide / 2, wide / 2, (i + 0.5) / (bays * 3.0)), roof + 0.2, 0.22), Vector3(0.3, 0.5, 0.2), brick, "bt")
	k.box(Vector3(0, roof + 1.14, 0.06), Vector3(wide + 0.95, 0.12, 1.0), stone, "")
	if size != "Low":  # fire escape down the middle
		var fx := -BAY / 2 if bays % 2 == 0 else 0.0
		for f in range(1, floors):
			var y := GROUND + f * BAY + 0.42
			k.rough = 0.6
			k.box(Vector3(fx, y, 0.62), Vector3(3.0, 0.07, 1.05), IRON, "b")
			_iron_rail(fx - 1.5, fx + 1.5, y, 1.13, 0.9)
			for s: float in [-1.0, 1.0]:
				k.box(Vector3(fx + s * 1.5, y + 0.9, 0.62), Vector3(0.05, 0.05, 1.05), IRON)
				k.box(Vector3(fx + s * 1.5, y + 0.45, 0.62), Vector3(0.03, 0.03, 1.05), IRON)
			if f < floors - 1:  # the stair up to the next landing
				var up := 1.0 if f % 2 else -1.0
				for z: float in [0.5, 0.95]:
					k.tube([Vector3(fx - up * 1.2, y, z), Vector3(fx + up * 1.1, y + BAY, z)], 0.045, 4, IRON)
				for j in 9:
					var t := (j + 0.5) / 9.0
					k.box(Vector3(fx + lerpf(-up * 1.2, up * 1.1, t), y + BAY * t, 0.72), Vector3(0.24, 0.03, 0.46), IRON.lightened(0.05), "")
			k.rough = 0.8
	if size == "High":  # water tank on legs
		var at := Vector3(4.5, roof, -7)
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			k.box(at + Vector3(s.x * 1.1, 1.6, s.y * 1.1), Vector3(0.16, 3.2, 0.16), IRON)
		k.lathe(Transform3D(Basis(), at + Vector3(0, 3.1, 0)), [Vector2(0, 0), Vector2(1.7, 0), Vector2(1.72, 1.1), Vector2(1.66, 1.12), Vector2(1.66, 2.9), Vector2(1.85, 2.9), Vector2(0, 4.0)], 14,
			[IRON, Color(0.42, 0.28, 0.18), IRON, Color(0.45, 0.3, 0.19), Color(0.3, 0.3, 0.31), Color(0.34, 0.33, 0.33)])
	else:
		k.box(Vector3(wide / 2 - 3, roof + 1.4, -8), Vector3(3.4, 2.8, 4.0), brick.darkened(0.15))
		k.box(Vector3(wide / 2 - 3, roof + 2.86, -8), Vector3(3.7, 0.14, 4.3), stone)
	_air_unit(Vector3(-wide / 2 + 3, roof, -7))


func _glass(size: String, bays: int, floors: int) -> void:
	var metal := Color(0.62, 0.65, 0.68)
	k.metal = 0.5
	k.rough = 0.35
	for i in bays * 2 + 1:  # fins the height of the building
		var x := lerpf(-wide / 2, wide / 2, i / (bays * 2.0))
		k.box(Vector3(x, (GROUND + roof) / 2 + 0.4, 0.13), Vector3(0.07, roof - GROUND + 0.8, 0.26), metal, "bd")
	for f in range(1, floors):
		k.box(Vector3(0, GROUND + f * BAY + 0.02, 0.05), Vector3(wide, 0.12, 0.12), metal, "b")
	_band(GROUND, [Vector2(0, -0.1), Vector2(0.34, -0.1), Vector2(0.34, 0.24), Vector2(0, 0.24)], metal.darkened(0.3))
	_band(roof, [Vector2(0.0, 0.0), Vector2(0.3, 0.1), Vector2(0.3, 1.3), Vector2(-0.25, 1.3), Vector2(-0.25, 0.0)], metal.darkened(0.15))
	k.metal = 0.0
	k.rough = 0.8
	k.box(Vector3(0, roof + 1.7, -8), Vector3(wide * 0.56, 3.4, 7.0), Color(0.42, 0.44, 0.46))
	for i in 7:
		k.box(Vector3(0, roof + 0.6 + i * 0.4, -4.46), Vector3(wide * 0.5, 0.14, 0.06), Color(0.25, 0.26, 0.28), "dblr")
	_air_unit(Vector3(-wide / 2 + 2, roof, -12))
	if size == "High":
		k.tube([Vector3(1, roof + 3.4, -8), Vector3(1, roof + 9, -8), Vector3(1, roof + 14, -8)], [0.16, 0.1, 0.05], 5, [Color(0.8, 0.8, 0.8), Color(0.75, 0.15, 0.1), Color(0.8, 0.8, 0.8)])
		k.glow = Vector2(8, 1)
		k.ball(Vector3(1, roof + 14.1, -8), Vector3.ONE * 0.16, 6, 4, Color(1, 0.12, 0.08))
		k.glow = Vector2.ZERO


func _modern(size: String, bays: int, floors: int) -> void:
	var white := Color(0.88, 0.87, 0.83)
	var grey := Color(0.36, 0.37, 0.38)
	_band(GROUND, [Vector2(0, 0), Vector2(0.24, 0.0), Vector2(0.24, 0.26), Vector2(0.0, 0.26)], grey)
	for f in range(0, floors):
		for b in bays:
			if (b + f) % 3 != 0 or f == 0:
				continue
			var x := -wide / 2 + (b + 0.5) * BAY
			var y := GROUND + f * BAY + 0.1
			k.box(Vector3(x, y, 0.62), Vector3(2.9, 0.18, 1.24), white, "b")
			k.rough = 0.08
			k.metal = 0.6
			for face: float in [1.0, -1.0]:  # a glass front you can see from both sides
				var p := [Vector3(x - 1.42, y + 0.1, 1.2), Vector3(x + 1.42, y + 0.1, 1.2), Vector3(x + 1.42, y + 1.0, 1.2), Vector3(x - 1.42, y + 1.0, 1.2)]
				if face < 0:
					p = [p[1], p[0], p[3], p[2]]
				k.quad("Prop", p, Color(0.4, 0.46, 0.48))
			for s: float in [-1.0, 1.0]:
				k.box(Vector3(x + s * 1.42, y + 0.55, 0.62), Vector3(0.03, 0.9, 1.16), Color(0.4, 0.46, 0.48), "dt")
			k.rough = 0.35
			k.box(Vector3(x, y + 1.03, 1.2), Vector3(2.9, 0.06, 0.07), grey, "")
			k.metal = 0.0
			k.rough = 0.8
			if (b * 7 + f * 3) % 4 == 0:  # somebody's plants
				k.box(Vector3(x + 0.9, y + 0.28, 0.7), Vector3(0.5, 0.4, 0.4), Color(0.62, 0.36, 0.24))
				for i in 3:
					var dir := Vector3(sin(i * 1.1), 0, cos(i * 1.1)) * 1.0
					k.leaf(Vector2i(i % 2, 0), Vector3(x + 0.9, y + 0.3, 0.7), Vector3(x + 0.9, y + 1.3, 0.7), dir, Vector3(x + 0.9, y + 0.5, 0.7), Color(0.46, 0.5, 0.42), 0.0)
	_parapet(white, 0.7)
	# a set-back top floor with a timber roof terrace
	k.box(Vector3(0, roof + 1.5, -8.2), Vector3(wide - 4.5, 3.0, 9.0), Color(0.3, 0.31, 0.32))
	k.rough = 0.08
	k.box(Vector3(0, roof + 1.45, -3.69), Vector3(wide - 5.6, 2.3, 0.03), Color(0.24, 0.32, 0.38), "dblrt")
	k.rough = 0.8
	k.box(Vector3(0, roof + 3.08, -7.6), Vector3(wide - 3.7, 0.2, 10.6), white)
	for i in 7:
		k.box(Vector3(lerpf(-wide / 2 + 2.4, wide / 2 - 2.4, i / 6.0), roof + 2.86, -2.2), Vector3(0.14, 0.2, 2.6), Color(0.45, 0.3, 0.19), "")
	if size == "High":
		_air_unit(Vector3(4, roof + 3.2, -9))
