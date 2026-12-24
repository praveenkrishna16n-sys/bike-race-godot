extends SceneTree
## The riders' helmet, and for every bike a plain copy of bike and rider that only casts their shadow (the real ones have
## 50,000 triangles and a shadow is drawn several times a frame). Run from the project folder:
##   godot --headless --path . -s tools/make_rider.gd

const Kit := preload("res://tools/mesh_kit.gd")
const GRID := 0.06  # metres; a shadow's own pixels are about 4 cm


func _initialize() -> void:
	_helmet()
	for b: Dictionary in Catalog.BIKES:
		_shadow(b)
	quit()


## Full-face, facing +X, its origin at the throat. Rings run front - top - back so stripes come out straight.
func _helmet() -> void:
	var k := Kit.new()
	k.xf = Transform3D(Basis(Vector3.BACK, deg_to_rad(-7.0)), Vector3(0.012, 0.215, 0))
	var turns := [-90, -75, -60, -48, -36, -24, -14, -10, 0, 10, 20, 26, 30, 42, 54, 66, 78, 90, 102, 114, 126, 138, 146, 154, 162, 174, 186, 198, 210, 222, 236, 252, 270]
	var sides := [-90, -78, -66, -58, -48, -38, -28, -17, -11, 0, 11, 17, 28, 38, 48, 58, 66, 78, 90]
	var at := func(turn: float, side: float, grow := 0.0) -> Vector3:
		var t := deg_to_rad(turn)
		var s := deg_to_rad(side)
		var p := Vector3(cos(s) * cos(t) * 0.158, cos(s) * sin(t) * 0.156, sin(s) * 0.126)
		p *= 1.0 + grow
		var front := smoothstep(0.02, 0.13, p.x)
		p.x += front * 0.026 * smoothstep(0.02, -0.08, p.y)          # the chin bar juts out
		p.y *= 1.0 - 0.1 * front * smoothstep(-0.02, -0.12, p.y)
		p *= 1.0 + 0.055 * exp(-pow((turn - 148.0) / 9.0, 2.0)) * smoothstep(62.0, 30.0, absf(side))  # a small spoiler at the back
		p.y = maxf(p.y, -0.128)
		return p
	for i in turns.size() - 1:
		for j in sides.size() - 1:
			var t: float = (turns[i] + turns[i + 1]) / 2.0
			var s := absf(sides[j] + sides[j + 1]) / 2.0
			var visor: bool = t > -14 and t < 30 and s < 66
			var edge: bool = (t > -14 and t < 30 and s < 78 and not visor)
			var grow := 0.022 if visor else 0.0
			var p := [at.call(turns[i], sides[j], grow), at.call(turns[i + 1], sides[j], grow), at.call(turns[i + 1], sides[j + 1], grow), at.call(turns[i], sides[j + 1], grow)]
			var n := []
			for w: Vector2 in [Vector2(turns[i], sides[j]), Vector2(turns[i + 1], sides[j]), Vector2(turns[i + 1], sides[j + 1]), Vector2(turns[i], sides[j + 1])]:
				var q: Vector3 = (at.call(w.x + 2.0, clampf(w.y, -86, 86)) as Vector3) - at.call(w.x - 2.0, clampf(w.y, -86, 86))
				var r: Vector3 = (at.call(w.x, minf(w.y + 3.0, 88)) as Vector3) - at.call(w.x, maxf(w.y - 3.0, -88))
				n.append(q.cross(r).normalized())
			var under: bool = p.all(func(v: Vector3) -> bool: return v.y < -0.127)
			k.metal = 0.0
			k.rough = 0.75
			if under:
				k.quad("Prop", p, Color(0.03, 0.03, 0.035), null, null, Vector3.DOWN)
			elif visor:
				k.rough = 0.04
				k.metal = 0.55
				k.quad("Prop", p, Color(0.16, 0.13, 0.2), null, null, n)
			elif edge or (t < -14 and t > -40 and s < 26 and t < -20):
				k.quad("Prop", p, Color(0.04, 0.04, 0.045), null, null, n)  # visor hinge, chin vent
			elif t > 30 and t < 215 and s > 11 and s < 17:
				k.rough = 0.25
				k.quad("Prop", p, Color(0.93, 0.93, 0.92), null, null, n)  # two stripes over the top
			elif t > 30 and t < 146 and s < 11:
				k.rough = 0.25
				k.quad("Prop", p, Color(0.05, 0.05, 0.055), null, null, n)
			else:
				k.quad("Paint", p, Color.WHITE, null, null, n)
	k.save("Helmet")
	k = Kit.new()  # a padded collar that fills the jacket's opening, which lies behind the head and tilts forward
	k.tube([Vector3(-0.15, 0.07, 0), Vector3(-0.1, 0.095, 0), Vector3(-0.04, 0.135, 0), Vector3(0, 0.19, 0)], [0.1, 0.118, 0.092, 0.08], 14, Color(0.03, 0.03, 0.035))
	k.save("Collar")
	k = Kit.new()  # the soft dark patch under a bike, darkest where the tyres stand
	var dark := Color(0, 0, 0, 0.5)
	for spot: Array in [[Vector2.ZERO, Vector2(0.75, 0.1), Vector2(1.12, 0.4)], [Vector2(0.72, 0), Vector2(0.09, 0.03), Vector2(0.3, 0.13)], [Vector2(-0.72, 0), Vector2(0.09, 0.03), Vector2(0.3, 0.13)]]:
		var rim := func(i: int, half: Vector2, high: float) -> Vector3: return Vector3(spot[0].x + cos(i * TAU / 16) * half.x, high, sin(i * TAU / 16) * half.y)
		var high := 0.012 if spot[0] == Vector2.ZERO else 0.016
		for i in 16:
			k.quad("Shade", [Vector3(spot[0].x, high, 0), rim.call(i + 1, spot[1], high), rim.call(i, spot[1], high), rim.call(i, spot[1], high)], dark)
			k.quad("Shade", [rim.call(i, spot[1], high), rim.call(i + 1, spot[1], high), rim.call(i + 1, spot[2], high), rim.call(i, spot[2], high)], [dark, dark, Color(0, 0, 0, 0), Color(0, 0, 0, 0)])
	k.save("BikeShade")
	k = Kit.new()
	k.glare(Vector3.ZERO, Vector3.RIGHT, 0.75, Color(1, 0.95, 0.84))
	k.save("BikeLamp")
	k = Kit.new()
	k.glare(Vector3.ZERO, Vector3.LEFT, 0.3, Color(1, 0.1, 0.05))
	k.save("BikeTail")


func _shadow(b: Dictionary) -> void:
	var seen := {}  # triangles by their corners
	for part: Array in [["Bike", "", Vector3.ZERO], ["Rider", "", Vector3.ZERO], ["Bike", "_WheelF", Vector3(b.front[0], b.front[1], 0)], ["Bike", "_WheelR", Vector3(b.rear[0], b.rear[1], 0)]]:
		var n: Node3D = load("res://assets/bikes/SM_%s_%s%s.glb" % [part[0], b.id, part[1]]).instantiate()
		var head := n.find_child("Head", true, false) as Node3D  # the rider files hold only its place
		if head:
			var helmet := MeshInstance3D.new()
			helmet.mesh = load("res://assets/world/SM_Helmet.res")
			helmet.transform = head.transform
			n.add_child(helmet)
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var at := Transform3D(Basis(), part[2]) * mi.transform
			for i in mi.mesh.get_surface_count():
				var a := mi.mesh.surface_get_arrays(i)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				for q in range(0, index.size(), 3):  # corners pulled onto a coarse grid: small parts vanish, big ones join up
					var c := [0, 1, 2].map(func(j: int) -> Vector3: return (at * v[index[q + j]]).snapped(Vector3.ONE * GRID))
					if c[0] == c[1] or c[1] == c[2] or c[2] == c[0]:
						continue
					var key := c.duplicate()
					key.sort()
					seen[key] = c
		n.free()
	var outside := {}  # keep only what can be seen from somewhere: the nearest triangle in each cell, from 26 directions
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if x or y or z:
					var look := Basis.looking_at(Vector3(x, y, z).normalized(), Vector3.UP if x or z else Vector3.RIGHT).inverse()
					var nearest := {}
					for key: Array in seen:
						var mid: Vector3 = look * ((key[0] + key[1] + key[2]) / 3.0)
						var cell := Vector2i((Vector2(mid.x, mid.y) / (GRID * 0.8)).round())
						if not nearest.has(cell) or nearest[cell][0] < mid.z:
							nearest[cell] = [mid.z, key]
					for cell in nearest:
						outside[nearest[cell][1]] = true
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	for key in outside:
		for w: Vector3 in seen[key]:
			out.add_vertex(w)
	out.index()
	var path := "res://assets/world/SM_Shadow_%s.res" % b.id
	ResourceSaver.save(out.commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES), path, ResourceSaver.FLAG_COMPRESS)
	print("%-10s shadow %5d triangles %3d KB" % [b.id, outside.size(), FileAccess.get_file_as_bytes(path).size() / 1024])
