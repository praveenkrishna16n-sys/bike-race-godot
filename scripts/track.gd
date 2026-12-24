class_name Track
extends Node3D
## The whole world for one of TRACKS: a closed road from town out to the countryside, its scenery, lighting and
## traffic. Every machine builds the same copy from fixed seeds; the host drives the traffic and sends it out
## with the race state. Units are metres; the ground is y = 0.

## Each track: a closed loop of points (metres, x/z) starting with downtown, the point where town ends, how hilly the land is (metres),
## and maybe a river from west to east: its z, and how far it wanders either side.
const TRACKS := [
	{"name": "Downtown Loop", "hills": 7.0, "city_end": 7, "points": [Vector2(0, 0), Vector2(240, 0), Vector2(360, 0), Vector2(440, 60),
		Vector2(440, 240), Vector2(400, 320), Vector2(240, 340), Vector2(120, 340), Vector2(0, 400), Vector2(-160, 560),
		Vector2(-360, 520), Vector2(-480, 360), Vector2(-400, 200), Vector2(-520, 40), Vector2(-360, -100), Vector2(-160, 0)]},
	{"name": "Riverside Sprint", "hills": 5.0, "river": Vector2(376, 9), "city_end": 5, "points": [Vector2(0, 0), Vector2(260, 0), Vector2(380, 40), Vector2(420, 160),
		Vector2(360, 280), Vector2(200, 320), Vector2(0, 300), Vector2(-180, 320), Vector2(-320, 260), Vector2(-360, 140),
		Vector2(-300, 30), Vector2(-160, 0)]},
	{"name": "Hill Country", "hills": 15.0, "city_end": 2, "points": [Vector2(0, 0), Vector2(200, 0), Vector2(320, 0), Vector2(460, 80),
		Vector2(560, 240), Vector2(520, 420), Vector2(380, 520), Vector2(200, 500), Vector2(80, 600), Vector2(-100, 640),
		Vector2(-300, 560), Vector2(-420, 400), Vector2(-560, 260), Vector2(-540, 80), Vector2(-400, -60), Vector2(-200, -40)]},
]
const ROAD_WIDTH := 10.5           # one-way, three 3.5 m lanes
const LANE_WIDTH := ROAD_WIDTH / 3.0
const HALF := ROAD_WIDTH / 2.0
const LANE_SPEED := [16.0, 13.0, 10.0]  # m/s, left to right; one speed per lane so cars never catch each other
## Traffic models (tools/make_cars.gd): name, half length and half width in metres.
const CAR_KINDS := [["Sedan", 2.4, 0.95], ["Hatch", 2.05, 0.92], ["Van", 2.65, 1.02], ["Bus", 5.55, 1.27]]
const WHEEL := [0.33, 0.32, 0.35, 0.48]  # radius of their wheels
const CAR_EVERY := 90.0  # metres of road per car: busy enough to weave through
const CHUNK := 110.0     # the map is drawn in squares this big
const FAR := 170.0       # metres to where trees and buildings turn into simpler models
const KERB := 0.13       # height of the pavements
const STYLES := ["Stone", "Brick", "Glass", "Modern"]
const SIZES := {"Low": 16.0, "Mid": 12.8, "High": 19.2}  # of buildings, and how wide each is

var id := 0                  # which of TRACKS; set before adding to the tree
var tod := 0                 # which of TIMES; set_time() changes it on the fly
## Time of day: sun direction, colours and grading. Sunset is low, warm and long-shadowed; night is moonlit with
## glowing street lamps (riders get headlights, see Bike).
const TIMES := [
	# Natural grading: AgX tonemapping (soft highlights), close to neutral saturation, a hazy horizon.
	{"name": "Day", "sun_dir": Vector3(-48, 140, 0), "sun": Color(1, 0.95, 0.86), "sun_energy": 2.0, "top": Color(0.2, 0.42, 0.78),
		"horizon": Color(0.74, 0.82, 0.9), "cloud": Color(1, 1, 1), "shade": Color(0.64, 0.7, 0.78), "cover": 0.5,
		"ambient": Color(0.76, 0.8, 0.86), "ambient_energy": 0.95, "fog": 0.0007, "glow": 0.3,
		"saturation": 1.14, "contrast": 1.06, "exposure": 1.1, "lamps": 0.0, "windows": 0.0},
	{"name": "Sunset", "sun_dir": Vector3(-11, 160, 0), "sun": Color(1, 0.69, 0.43), "sun_energy": 2.2, "top": Color(0.25, 0.34, 0.58),
		"horizon": Color(0.95, 0.74, 0.58), "cloud": Color(1, 0.79, 0.62), "shade": Color(0.5, 0.42, 0.52), "cover": 0.58,
		"ambient": Color(0.62, 0.67, 0.84), "ambient_energy": 0.95, "fog": 0.0008, "glow": 0.45,
		"saturation": 1.1, "contrast": 1.06, "exposure": 1.12, "lamps": 0.7, "windows": 0.3},
	{"name": "Night", "sun_dir": Vector3(-38, 60, 0), "sun": Color(0.62, 0.7, 0.95), "sun_energy": 0.3, "top": Color(0.012, 0.018, 0.045),
		"horizon": Color(0.07, 0.09, 0.17), "cloud": Color(0.13, 0.15, 0.22), "shade": Color(0.04, 0.05, 0.09), "cover": 0.45,
		"ambient": Color(0.42, 0.48, 0.68), "ambient_energy": 0.75, "fog": 0.0016, "glow": 0.9,
		"saturation": 1.0, "contrast": 1.06, "exposure": 1.2, "lamps": 1.0, "windows": 0.42},
]
var _sun := DirectionalLight3D.new()
var _env := Environment.new()
var _sky := _shader("sky", {"noise": _tex("Noise")})
var _finish := finishes()     # what the models are made of; their lights follow the time of day
var _rotors: Array[Node3D] = []  # of the wind turbines
var centre := Vector3.ZERO   # middle of the track, and how far its road reaches from there
var extent := 0.0
var _land := Rect2()                  # the fine grid of the land, its size in points and each point's distance from the road
var _land_size := Vector2i.ZERO
var _from_road := PackedFloat32Array()
const CELL := 14.0
const FAR_CELL := 90.0
var curve := Curve3D.new()
var length := 0.0
var city_end := 0.0
var cars: Array[Dictionary] = []


func _ready() -> void:
	curve.bake_interval = 1.0
	var pts: Array = TRACKS[id].points
	var n := pts.size()
	for i in n + 1:  # closed Catmull-Rom loop as Bezier handles
		var t := (_point((i + 1) % n) - _point((i - 1 + n) % n)) / 6.0
		curve.add_point(_point(i % n), -t, t)
	length = curve.get_baked_length()
	city_end = curve.get_closest_offset(_point(TRACKS[id].city_end))
	var box := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		box = box.expand(q)
	centre = Vector3(box.get_center().x, 0, box.get_center().y)
	for i in n:
		extent = maxf(extent, _point(i).distance_to(centre))
	_build_lighting()
	_build_road()
	_build_city()
	_build_countryside()
	_build_start()
	_build_traffic()
	set_time(tod)


func _point(i: int) -> Vector3:
	var q: Vector2 = TRACKS[id].points[i]
	return Vector3(q.x, 0, q.y)


## [position, forward, right] on the centre line, d metres into the lap.
func frame(d: float) -> Array:
	d = fposmod(d, length)
	var p := curve.sample_baked(d)
	var f := (curve.sample_baked(fposmod(d + 0.5, length)) - p).normalized()
	return [p, f, f.cross(Vector3.UP)]


static func yaw_of(forward: Vector3) -> float:
	return atan2(-forward.z, forward.x)  # rotation.y that turns +X (every model's front) to forward


## Distance into the lap (x) and signed distance right of the centre line (y) of a point.
func along(p: Vector3) -> Vector2:
	var flat := Vector3(p.x, 0, p.z)
	var d := curve.get_closest_offset(flat)
	var fr := frame(d)
	return Vector2(d, (flat - fr[0]).dot(fr[2]))


## Distance from the centre line to the barrier: pavements and buildings in town, guard rails outside.
func wall_at(d: float) -> float:
	return HALF + 1.6  # for the middle of the bike; the railings and guard rails stand 0.4 m beyond. Buildings stay 5 m+ off


## Starting grid behind the line, three abreast (one per lane).
func grid_slot(slot: int) -> Transform3D:
	var fr := frame(0.0)
	var pos: Vector3 = fr[0] - fr[1] * (12.0 + int(slot / 3) * 9.0) + fr[2] * ((slot % 3 - 1) * LANE_WIDTH)
	return Transform3D(Basis(Vector3.UP, yaw_of(fr[1])), pos)


func point_at(d: float) -> Transform3D:
	var fr := frame(d)
	return Transform3D(Basis(Vector3.UP, yaw_of(fr[1])), fr[0])


# ---------------------------------------------------------------- building helpers
static func _xf(pos: Vector3, scale := Vector3.ONE, yaw := 0.0, pitch := 0.0, roll := 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(roll, yaw, pitch)) * Basis.from_scale(scale), pos)  # scale in the object's own axes


static func _mat(c: Color, rough := 0.8, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if glow > 0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


static func _tex(texture: String) -> Texture2D:
	return load("res://assets/world/T_%s.webp" % texture)


static func _shader(file: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % file)
	for p in params:
		m.set_shader_parameter(p, params[p])
	return m


## Many copies of one mesh, one draw call per CHUNK of the map, so the parts behind the camera cost nothing.
## Copies further than reach metres (0 = any distance), or nearer than from, are not drawn at all.
func _batch(mesh: Mesh, xforms: Array, reach := 0.0, shadows := true, from := 0.0) -> void:
	var cells := {}
	for xf: Transform3D in xforms:
		cells.get_or_add(Vector2i((xf.origin.x / CHUNK) as int, (xf.origin.z / CHUNK) as int), []).append(xf)
	for cell in cells:
		var here: Array = cells[cell]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = here.size()
		for i in here.size():
			mm.set_instance_transform(i, here[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if reach > 0:
			mi.visibility_range_end = reach + CHUNK * 0.7  # measured to the middle of the chunk
		if from > 0:
			mi.visibility_range_begin = from + CHUNK * 0.7
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## What the surfaces of the models from tools/mesh_kit.gd are made of, by name.
static func finishes() -> Dictionary:
	var out := {"Prop": _shader("prop", {"noise": _tex("Noise")}), "Shop": _shader("shop", {"shops": _tex("Shops")}),
		"Sign": _shader("sign", {"signs": _tex("Signs")}), "Leaf": _shader("leaf", {"leaves": _tex("Leaves")}), "Wheel": _shader("wheel"), "Shade": _shader("shade"),
		"Glare": _shader("glare"), "Pool": _shader("pool")}
	for style: String in STYLES:
		out[style] = _shader("facade", {"picture": _tex(style), "surface": _tex(style + "_N"), "panes": 8.0 if style == "Glass" else 4.0})
	return out


## A model made by tools/make_buildings.gd, make_props.gd or make_cars.gd, in its finishes.
static func model(what: String, finish: Dictionary) -> Mesh:
	var mesh: Mesh = load("res://assets/world/SM_%s.res" % what)
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, finish.get(mesh.call("surface_get_name", i)))
	return mesh


func _clear(p: Vector3, need: float) -> bool:
	return absf(along(p).y) >= need


## Models at many places: {model name: [Transform3D, ...]}.
func _place(things: Dictionary, reach := 0.0, shadows := true) -> void:
	for what: String in things:
		_batch(model(what, _finish), things[what], reach, shadows)


## Models that have a simpler version for the distance.
func _place_far(things: Dictionary, shadows := true) -> void:
	_place(things, FAR, shadows)
	for what: String in things:
		_batch(model(what + "Far", _finish), things[what], 0.0, false, FAR)


## A spot beside the road d metres into the lap, off metres from its middle on side s (1 right, -1 left), turned to face the road.
func _beside(d: float, s: float, off: float, height := KERB, turn := 0.0) -> Transform3D:
	var fr := frame(d)
	return Transform3D(Basis(Vector3.UP, yaw_of(fr[1]) + turn + (0.0 if s > 0 else PI)), fr[0] + fr[2] * s * off + Vector3.UP * height)


## The next place along that line at least wide metres from d as the crow flies, so things set end to end meet in bends too.
func _step(d: float, s: float, off: float, wide: float) -> float:
	var from := _beside(d, s, off).origin
	var to := d
	while to < d + wide * 3.0 and _beside(to, s, off).origin.distance_to(from) < wide:
		to += 0.4
	return to


## Height of the ground outside town, on the verge or beyond it.
func _ground(p: Vector3) -> float:
	var off := absf(along(p).y) - HALF
	return maxf(ground_at(p), -0.05 * off) if off < 6.5 else ground_at(p)


## Sweep a cross-section along the road from d0 to d1. The profile lists [metres right of the centre line, height, colour]
## from left to right; UVs are metres (across, along).
func _sweep(profile: Array, d0: float, d1: float, mat: Material) -> void:
	var d := d0
	while d < d1:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var stop := minf(d + CHUNK, d1)
		var prev := []
		while true:
			var fr := frame(d)
			var row := []
			for q: Array in profile:
				row.append(fr[0] + fr[2] * q[0] + Vector3(0, q[1], 0))
			if not prev.is_empty():
				for i in profile.size() - 1:
					var a: Array = profile[i]
					var b: Array = profile[i + 1]
					var n: Vector3 = (fr[2] * (a[1] - b[1]) + Vector3.UP * (b[0] - a[0])).normalized()
					st.set_normal(n)
					st.set_tangent(Plane(n.cross(fr[1]).normalized(), 1.0))
					for v in [[prev, i, a, prev[-1]], [row, i, a, d], [prev, i + 1, b, prev[-1]], [prev, i + 1, b, prev[-1]], [row, i, a, d], [row, i + 1, b, d]]:  # clockwise seen from above: Godot's front face
						st.set_color(v[2][2] if (v[2] as Array).size() > 2 else Color.WHITE)
						st.set_uv(Vector2(v[2][0] + v[2][1], v[3]))  # height counts too, so upright faces aren't smeared
						st.add_vertex(v[0][v[1]])
			row.append(d)
			prev = row
			if d >= stop:
				break
			d = minf(d + 3.0, stop)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # flat on the ground: nothing to shade
		mi.material_override = mat
		add_child(mi)


## The same cross-section on both sides of the road; give it for the right-hand side.
func _sweep_sides(profile: Array, d0: float, d1: float, mat: Material) -> void:
	_sweep(profile, d0, d1, mat)
	var left := []
	for q: Array in profile:
		left.push_front([-q[0]] + q.slice(1))
	_sweep(left, d0, d1, mat)


# ---------------------------------------------------------------- world
func _build_lighting() -> void:
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 120.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.14
	_sun.directional_shadow_pancake_size = 60.0  # taller than any building: at less, the web's renderer loses some of their shadows
	if OS.has_feature("web") or OS.has_feature("mobile"):  # phones: shadows near the rider only
		_sun.directional_shadow_max_distance = 60.0
		_sun.directional_shadow_split_1 = 0.22
	add_child(_sun)
	_env.sky = Sky.new()
	_env.sky.sky_material = _sky
	_env.sky.radiance_size = Sky.RADIANCE_SIZE_128  # only mirrored in glass and paint; half the default
	_env.background_mode = Environment.BG_SKY
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR  # neutral fill: sky fill turned shade blue
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.glow_enabled = true
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.0  # the sky paints its own haze
	_env.adjustment_enabled = true
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)


## Day, sunset or night: sun (or moon), sky, fill light, fog, grading and how bright the street lamps glow.
func set_time(t: int) -> void:
	tod = t
	var p: Dictionary = TIMES[t]
	_sun.rotation_degrees = p.sun_dir
	_sun.light_color = p.sun
	# The web's renderer adds sunlight and lamp pools to colours already encoded for the screen, which lifts the sun and
	# sinks the pools; these factors bring it closest to the others (measured on nine views).
	var web := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_sun.light_energy = p.sun_energy * (0.3 if web else 1.0)
	var sky := {"top": p.top, "horizon": p.horizon, "cloud_lit": p.cloud, "cloud_shade": p.shade, "cover": p.cover,
		"night": float(t == 2), "sun_dir": _sun.basis.z, "sun_color": p.sun}
	for k in sky:
		var v = sky[k]
		if v is Color:  # as a plain vector: some renderers decode every Color they are handed, some none
			v = v.srgb_to_linear()
			v = Vector3(v.r, v.g, v.b)
		_sky.set_shader_parameter(k, v)
	_env.ambient_light_color = p.ambient
	_env.ambient_light_energy = p.ambient_energy
	_env.fog_light_color = p.horizon
	_env.fog_density = p.fog
	_env.glow_intensity = p.glow
	_env.glow_hdr_threshold = 0.8 if t == 2 else 1.0  # at night the lamps and headlights bloom
	_env.adjustment_saturation = p.saturation
	_env.adjustment_contrast = p.contrast
	_env.tonemap_exposure = p.exposure
	_finish.Prop.set_shader_parameter("night", p.lamps)
	_finish.Shop.set_shader_parameter("lamps", [0.45, 0.8, 1.1][t])
	_finish.Sign.set_shader_parameter("glow", [0.0, 0.3, 0.8][t])
	for style: String in STYLES:
		_finish[style].set_shader_parameter("night", p.windows)
	_finish.Glare.set_shader_parameter("power", p.lamps)
	_finish.Pool.set_shader_parameter("power", p.lamps * (0.68 if web else 0.34))


func _build_road() -> void:
	var noise := _tex("Noise")
	var asphalt := _tex("Asphalt")
	var road := _shader("road", {"surface": asphalt, "wear": _tex("RoadWear"), "noise": noise, "city_end": city_end, "half_width": HALF})
	_sweep([[-HALF, 0.0], [HALF, 0.0]], 0.0, length, road)
	var ground := _shader("ground", {"grass": _tex("Grass"), "surface": asphalt, "noise": noise})
	_sweep_sides([[HALF, 0.0, Color.RED], [HALF + 1.6, -0.02, Color(0.8, 0, 0)], [HALF + 3.4, -0.05, Color(0.3, 0, 0)], [HALF + 6.5, -0.3, Color.BLACK]],
		city_end, length, ground)  # verges: worn to earth beside the tarmac
	var paving := _tex("Paving")
	_sweep_sides([[HALF, -0.05], [HALF, KERB], [HALF + 0.28, KERB]], 0.0, city_end, _shader("paving", {"surface": asphalt, "noise": noise, "tint": Color(0.62, 0.61, 0.59)}))
	_sweep_sides([[HALF + 0.28, KERB], [HALF + 7.6, KERB + 0.03], [HALF + 7.6, -0.3]], 0.0, city_end, _shader("paving", {"surface": paving, "noise": noise, "tint": Color(0.64, 0.61, 0.57)}))
	_sweep_sides([[HALF + 7.6, -0.05], [HALF + 27.0, -0.08]], 0.0, city_end, _shader("paving", {"surface": asphalt, "noise": noise, "tint": Color(0.4, 0.39, 0.37)}))  # yards behind the shops
	_build_land(ground)


## The land: level beside the road and under the town, rolling further out, rising to hills round the rim.
## A fine grid near the track, a coarse one beyond it.
func _build_land(mat: Material) -> void:
	var pts: Array = TRACKS[id].points
	var box := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		box = box.expand(q)
	box = box.grow(240.0)
	_land = box
	_land_size = Vector2i((box.size / CELL).ceil()) + Vector2i.ONE
	_from_road.resize(_land_size.x * _land_size.y)
	_from_road.fill(200.0)
	var d := 0.0
	while d < length:  # how far each point is from the road, found by walking the road once
		var p: Vector3 = frame(d)[0]
		var spare := 34.0 if d < city_end + 20.0 or d > length - 60.0 else 8.0  # level ground for the buildings
		var at := Vector2i(((Vector2(p.x, p.z) - box.position) / CELL).round())
		for y in range(maxi(at.y - 8, 0), mini(at.y + 9, _land_size.y)):
			for x in range(maxi(at.x - 8, 0), mini(at.x + 9, _land_size.x)):
				var i := y * _land_size.x + x
				_from_road[i] = minf(_from_road[i], Vector2(box.position.x + x * CELL - p.x, box.position.y + y * CELL - p.z).length() - spare)
		d += CELL * 0.6
	_grid(mat, box, CELL, func(p: Vector2, i: int) -> float: return _rolling(p, _from_road[i]))
	if TRACKS[id].has("river"):
		var water := MeshInstance3D.new()
		water.mesh = PlaneMesh.new()
		(water.mesh as PlaneMesh).size = Vector2(box.size.x - 20.0, 90.0)
		water.position = Vector3(box.get_center().x, -1.7, TRACKS[id].river.x)
		water.material_override = _shader("water", {"noise": _tex("Noise")})
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(water)
	var far := Rect2(centre.x - extent - 1500.0, centre.z - extent - 1500.0, (extent + 1500.0) * 2, (extent + 1500.0) * 2)
	var hole := box.grow(-FAR_CELL * 1.5)
	_grid(mat, far, FAR_CELL, func(p: Vector2, _i: int) -> float: return -60.0 if hole.has_point(p) else _rolling(p, 200.0) - 1.0)


func _rolling(p: Vector2, from_road: float) -> float:
	var roll := sin(p.x * 0.021 + 1.6 * sin(p.y * 0.012)) * cos(p.y * 0.017 + 0.8 * sin(p.x * 0.009)) + 0.45 * sin(p.x * 0.05 + p.y * 0.037) + 0.35
	var rim := smoothstep(extent + 160.0, extent + 1100.0, p.distance_to(Vector2(centre.x, centre.z)))
	var h: float = -0.14 + TRACKS[id].hills * roll * smoothstep(4.0, 80.0, from_road) + rim * (95.0 + 70.0 * sin(p.x * 0.004 + 2.0) * cos(p.y * 0.005) + 25.0 * roll)
	if TRACKS[id].has("river"):
		var out := absf(p.y - _river(p.x))
		h = lerpf(h, -0.3, 1.0 - smoothstep(34.0, 90.0, out)) - 3.6 * (1.0 - smoothstep(10.0, 32.0, out))
	return h


## Where the middle of the river is (z) at x.
func _river(x: float) -> float:
	var r: Vector2 = TRACKS[id].river
	return r.x + r.y * sin(x * 0.011)


## Height of the land under a point near the track.
func ground_at(p: Vector3) -> float:
	var q := ((Vector2(p.x, p.z) - _land.position) / CELL).clamp(Vector2.ZERO, Vector2(_land_size) - Vector2(1.001, 1.001))
	var i := Vector2i(q)
	var f := q - Vector2(i)
	var k := i.y * _land_size.x + i.x
	var from := lerpf(lerpf(_from_road[k], _from_road[k + 1], f.x), lerpf(_from_road[k + _land_size.x], _from_road[k + _land_size.x + 1], f.x), f.y)
	return _rolling(Vector2(p.x, p.z), from)


func _grid(mat: Material, box: Rect2, cell: float, height: Callable) -> void:
	var size := Vector2i((box.size / cell).ceil()) + Vector2i.ONE
	var verts := PackedVector3Array()
	for y in size.y:
		for x in size.x:
			var p := box.position + Vector2(x, y) * cell
			verts.append(Vector3(p.x, height.call(p, y * size.x + x), p.y))
	var normals := PackedVector3Array()
	for y in size.y:
		for x in size.x:
			var l := verts[y * size.x + maxi(x - 1, 0)]
			var r := verts[y * size.x + mini(x + 1, size.x - 1)]
			var u := verts[maxi(y - 1, 0) * size.x + x]
			var b := verts[mini(y + 1, size.y - 1) * size.x + x]
			normals.append(Vector3((l.y - r.y) / (r.x - l.x), 1.0, (u.y - b.y) / (b.z - u.z)).normalized())
	var step := maxi(int(CHUNK * 6.0 / cell), 1)  # drawn in pieces; big ones, as each costs memory and few triangles are in it
	for y0 in range(0, size.y - 1, step):
		for x0 in range(0, size.x - 1, step):
			var index := PackedInt32Array()
			for y in range(y0, mini(y0 + step, size.y - 1)):
				for x in range(x0, mini(x0 + step, size.x - 1)):
					var i := y * size.x + x
					index.append_array([i, i + 1, i + size.x, i + 1, i + size.x + 1, i + size.x])
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var used := {}
			for i in index:
				if not used.has(i):
					used[i] = used.size()
					st.set_normal(normals[i])
					st.set_color(Color.BLACK)
					st.add_vertex(verts[i])
				st.add_index(used[i])
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)


func _build_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	# Pedestrian railings along the kerb keep riders off the pavement, well clear of the buildings.
	var railings := []
	var d := 0.0
	while d < city_end + 2.0:
		for s: float in [-1.0, 1.0]:
			var post := _beside(d if s > 0 else d + 3.0, s, HALF + 2.0)
			if _clear(post.origin, HALF + 1.2) and _to_crossing(d) > 5.0:
				railings.append(post)  # a 3 m section from this post on, its modelled side to the road
		d += 3.0
	_place({"Railing": railings}, 150.0, false)

	# Shops with flats and offices over them, wall to wall down both sides, now and then a little square between.
	var lots := {}
	var things := {}  # street furniture
	for s: float in [-1.0, 1.0]:
		var last := ""
		d = 6.0
		while d < city_end - 12.0:
			var style: String = STYLES[rng.randi_range(0, 3)]
			if style == last:
				style = STYLES[(STYLES.find(style) + 1) % 4]
			var size: String = ["Low", "Mid", "Mid", "High"][rng.randi_range(0, 3)]
			var end := _step(d, s, HALF + 7.0, SIZES[size])
			var a := _beside(d, s, HALF + 7.0).origin
			var b := _beside(end, s, HALF + 7.0).origin
			var square := rng.randf() < 0.1 and last != ""
			var out: Vector3 = frame((d + end) / 2.0)[2] * s
			if square or not _clear((a + b) / 2.0 + out * 8.0, HALF + 13.0) or not _clear((a + b) / 2.0 + out * 16.0, HALF + 7.0):
				end = _step(d, s, HALF + 7.0, 11.0)
				for i in 4:
					_add(things, "TreeStreet", _beside(d + 3.0 + (i % 2) * 5.5, s, HALF + 10.0 + (i / 2) * 5.0))
				_add(things, "Bench", _beside(d + 5.7, s, HALF + 9.0))
				_add(things, "Planter", _beside(d + 5.7, s, HALF + 12.0))
				_add(things, "People%d" % rng.randi_range(0, 2), _beside(d + 4.0, s, HALF + 8.4))
				last = ""
			else:
				_add(lots, "Building_" + style + size, Transform3D(Basis(Vector3.UP, yaw_of((b - a).normalized()) + (0.0 if s > 0 else PI)), (a + b) / 2.0))
				last = style
			d = end
		d = 20.0
		while d < city_end - 20.0:  # taller blocks in the street behind show over the roofs
			var spot := _beside(d, s, HALF + rng.randf_range(30.0, 52.0), -0.1)
			if _clear(spot.origin, HALF + 29.0) and _clear(spot.origin + spot.basis.z * 16.0, HALF + 8.0):
				_add(lots, "Building_" + ["Glass", "Stone", "Modern", "Brick"][rng.randi_range(0, 3)] + "High", spot)
			d += rng.randf_range(26.0, 48.0)
	_place_far(lots, false)
	var ends := {}  # the first houses turn a bare side wall to the starting grid: adverts on it
	for s: float in [-1.0, 1.0]:
		var wall := _beside(6.0, s, HALF + 15.0, 9.0)
		_add(ends, "Advert%d" % int(s > 0), Transform3D(Basis(Vector3.UP, yaw_of(frame(6.0)[1])), wall.origin - (frame(6.0)[1] as Vector3) * 0.1))
	_place(ends, 0.0, false)
	var bulk := []  # plain blocks cast the buildings' shadows: the sun can't tell, and it saves most of the work
	for what: String in lots:
		var size := (model(what, _finish) as Mesh).get_aabb().size
		for lot: Transform3D in lots[what]:
			bulk.append(lot * Transform3D(Basis.from_scale(Vector3(size.x - 1.6, size.y - 1.4, 15.4)), Vector3(0, size.y / 2.0 - 0.7, 8.1)))
	_batch(BoxMesh.new(), bulk)
	for mi: MultiMeshInstance3D in find_children("*", "MultiMeshInstance3D", false, false).filter(func(m: MultiMeshInstance3D) -> bool: return m.multimesh.mesh is BoxMesh):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

	# On the pavement: lamps, trees and, between them, whatever a street has.
	var lamps := []
	var pools := []
	var stock := [["Bench", 5.9], ["Planter", 3.1], ["Bin", 2.7], ["PostBox", 2.8], ["Hydrant", 2.5], ["Cafe", 5.2], ["Kiosk", 4.4], ["BusStop", 3.9], ["Cafe", 5.2], ["Bench", 5.9], ["Planter", 3.1]]
	for s: float in [-1.0, 1.0]:
		d = 12.0
		var n := 3 if s > 0 else 0
		while d < city_end:
			lamps.append(_beside(d, s, HALF + 2.5))  # its arm reaches over the road
			pools.append(_beside(d, s, HALF - 0.3, 0.17))
			for tree: float in [d + 6.5, d + 18.5]:
				if tree < city_end - 4.0 and _to_crossing(tree) > 6.0:
					_add(things, "TreeStreet", _beside(tree, s, HALF + 3.5, KERB, rng.randf() * TAU).scaled_local(Vector3.ONE * rng.randf_range(0.85, 1.1)))
			var item: Array = stock[n % stock.size()]
			if d + 12.5 < city_end - 6.0 and _to_crossing(d + 12.5) > 5.0:
				_add(things, item[0], _beside(d + 12.5, s, HALF + item[1]))
				if item[0] in ["Bench", "Cafe"]:
					_add(things, "Bin", _beside(d + 9.6, s, HALF + 5.9))
			for i in 2:
				_add(things, "People%d" % rng.randi_range(0, 2), _beside(d + rng.randf_range(2.0, 22.0), s, HALF + rng.randf_range(4.3, 5.4), KERB, rng.randf_range(-0.7, 0.7)))
			n += 1
			d += 25.0
	_place({"StreetLamp": lamps})
	var people := {}
	for what: String in things.keys():
		if what.begins_with("People"):
			people[what] = things[what]
			things.erase(what)
	_place(people, 90.0, false)
	_place_far({"TreeStreet": things.TreeStreet})
	things.erase("TreeStreet")
	_place(things, 100.0)
	_place({"LampPool": pools}, 260.0, false)
	# Crossings: lights on a mast over the road and a short post opposite, facing the riders.
	var masts := []
	var posts := []
	d = 30.0
	while d < city_end - 10:
		var yaw := Basis(Vector3.UP, yaw_of(frame(d)[1]))
		masts.append(Transform3D(yaw, _beside(d - 3.6, 1.0, HALF + 2.0).origin))
		posts.append(Transform3D(yaw, _beside(d - 3.6, -1.0, HALF + 2.0).origin))
		for s: float in [-1.0, 1.0]:
			for x: float in [-2.6, 2.6]:
				_add(things, "Bollard", _beside(d + x, s, HALF + 2.0))
		d += 65.0
	_place({"TrafficMast": masts, "TrafficLight": posts, "Bollard": things.get("Bollard", [])}, 260.0)


static func _add(things: Dictionary, what: String, at: Transform3D) -> void:
	things.get_or_add(what, []).append(at)


## Metres to the nearest zebra crossing in town: the first is at 30 m, then every 65 m.
func _to_crossing(d: float) -> float:
	return absf(fposmod(d - 30.0 + 32.5, 65.0) - 32.5)


func _build_countryside() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4321
	var home := length - 46.0  # the stands and flags of the start begin here
	var rails := []
	var d := city_end + 2.0
	while d < length - 3:  # guard rails keep riders on the road
		var fr := frame(d)
		var yaw := yaw_of(fr[1])
		for s: float in [-1.0, 1.0]:
			var post: Vector3 = fr[0] + fr[2] * s * (HALF + 2.0) + Vector3(0, -0.05, 0)
			if _clear(post, HALF + 1.2):  # a 4 m section, beam on the road side (the model's -Z): turned round on the left
				rails.append(_xf(post, Vector3.ONE, yaw) if s > 0 else _xf(post + fr[1] * 4.0, Vector3.ONE, yaw + PI))
		d += 4.0
	_place({"GuardRail": rails}, 280.0, false)

	# Farms: a house, a barn, bales and a fence, in clear spots level enough to stand on.
	var things := {}
	var farms: Array[Vector3] = []
	d = city_end + 70.0
	while d < home - 40.0 and farms.size() < 5:
		var s := 1.0 if farms.size() % 2 == 0 else -1.0
		var house := _beside(d, s, HALF + 27.0, 0.0)
		var barn := _beside(d + 21.0, s, HALF + 33.0, 0.0, -0.35)
		if _dry(house.origin) and _dry(barn.origin) and _clear(house.origin + house.basis.z * 12.0, HALF + 22.0) and _clear(barn.origin + barn.basis.z * 12.0, HALF + 22.0):
			for at: Array in [["Farmhouse", house, 9.0], ["Barn", barn, 9.0]]:
				var xf: Transform3D = at[1]
				xf.origin.y = minf(minf(ground_at(xf.origin + xf.basis.x * at[2]), ground_at(xf.origin - xf.basis.x * at[2])), ground_at(xf.origin)) + 0.1
				_add(things, at[0], xf)
			var x := d - 22.0
			while x < d + 40.0:
				var to := _step(x, s, HALF + 7.5, 3.0)
				_add(things, "Fence", _between(_beside(x, s, HALF + 7.5).origin, _beside(to, s, HALF + 7.5).origin, 3.0))
				x = to
			for i in 7:
				var bale := _beside(d + rng.randf_range(-25.0, 45.0), s, HALF + rng.randf_range(12.0, 20.0), 0.0, rng.randf() * TAU)
				bale.origin.y = _ground(bale.origin)
				_add(things, "Hay", bale)
			farms.append(house.origin)
			farms.append(barn.origin)
			d += 260.0
		else:
			d += 25.0
	_place(things, 600.0)

	# Woods and hedgerows: thick in some stretches, open fields in others.
	var plants := {}
	d = city_end + 4.0
	while d < home:
		var wood := 0.5 + 0.5 * sin(d * 0.013 + 1.0) * cos(d * 0.0047)
		for s: float in [-1.0, 1.0]:
			for i in (3 if rng.randf() < wood else 1):
				var off := HALF + 5.0 + 62.0 * pow(rng.randf(), 1.5)
				var spot := _beside(d + rng.randf_range(-2.5, 2.5), s, off, 0.0, rng.randf() * TAU)
				if _clear(spot.origin, HALF + 4.6) and _dry(spot.origin) and farms.all(func(f: Vector3) -> bool: return f.distance_to(spot.origin) > 17.0):
					spot.origin.y = _ground(spot.origin)
					var pine := rng.randf() < 0.2 + 0.6 * absf(sin(d * 0.006 + s))
					_add(plants, (["PineTall", "PineSmall"] if pine else ["TreeOak", "TreeAsh"])[rng.randi_range(0, 1)], spot.scaled_local(Vector3.ONE * rng.randf_range(0.75, 1.3)))
		d += 6.0
	for i in 420:  # and further out, over the hills
		var a := rng.randf() * TAU
		var p := centre + Vector3(cos(a), 0, sin(a)) * extent * rng.randf_range(0.1, 1.25)
		if _clear(p, HALF + 60.0) and _dry(p):
			p.y = ground_at(p) - 0.1
			_add(plants, ["TreeOak", "PineTall", "TreeAsh"][rng.randi_range(0, 2)], _xf(p, Vector3.ONE * rng.randf_range(0.9, 1.6), rng.randf() * TAU))
	_place_far(plants)

	# Along the verge: grass, flowers, bushes, rocks.
	var small := {}
	d = city_end + 3.0
	while d < home:
		for s: float in [-1.0, 1.0]:
			var pick := rng.randf()
			var what: String = "Grass" if pick < 0.62 else ("Bush" if pick < 0.8 else ("Flowers" if pick < 0.93 else ["RockA", "RockB"][rng.randi_range(0, 1)]))
			var spot := _beside(d + rng.randf_range(-1.0, 1.0), s, HALF + (rng.randf_range(2.6, 4.2) if pick < 0.93 else rng.randf_range(4.0, 9.0)), 0.0, rng.randf() * TAU)
			if _clear(spot.origin, HALF + 2.4):
				spot.origin.y = _ground(spot.origin)
				_add(small, what, spot.scaled_local(Vector3.ONE * rng.randf_range(0.75, 1.25)))
		d += 2.2
	if TRACKS[id].has("river"):
		for i in 260:
			var x := rng.randf_range(centre.x - extent, centre.x + extent)
			var p := Vector3(x, 0, _river(x) + (1.0 if i % 2 else -1.0) * rng.randf_range(20.5, 24.0))
			p.y = maxf(ground_at(p), -2.0)
			_add(small, "Reeds", _xf(p, Vector3.ONE * rng.randf_range(0.8, 1.4), rng.randf() * TAU))
	_place(small, 110.0, false)

	# Marker boards on the outside of bends, with tyres behind the rail.
	var signs := {}
	d = city_end + 10.0
	while d < home:
		var turn: float = (frame(d + 4.0)[1] as Vector3).signed_angle_to(frame(d + 24.0)[1], Vector3.UP)
		if absf(turn) > 0.17:
			var s := signf(turn)  # turning left (positive): the outside is on the right
			var board := _beside(d + 12.0, s, HALF + 2.5, -0.05)
			board.basis = Basis(Vector3.UP, yaw_of(frame(d + 6.0)[1]))
			if _clear(board.origin, HALF + 2.2):
				_add(signs, "ChevronLeft" if turn > 0 else "ChevronRight", board)
				_add(signs, "Tyres", _beside(d + 5.0, s, HALF + 2.5, -0.05))
			d += 11.0
		else:
			d += 5.0
	d = city_end + 90.0
	var n := 0
	while d < home - 30.0:
		var board := _beside(d, 1.0 if n % 3 else -1.0, HALF + 10.5, 0.0)
		board.basis = Basis(Vector3.UP, yaw_of(frame(d - 25.0)[1]))
		if _clear(board.origin, HALF + 9.5) and _dry(board.origin):
			board.origin.y = _ground(board.origin) - 0.2
			_add(signs, "Billboard%d" % (n % 2), board)
		n += 1
		d += 230.0
	_place(signs, 420.0)

	# A power line keeps the road company; its wires sag from pole to pole.
	var poles := []
	d = city_end + 30.0
	while d < home - 60.0:
		var to := _step(d, -1.0, HALF + 13.0, 40.0)
		var a := _beside(d, -1.0, HALF + 13.0).origin
		var b := _beside(to, -1.0, HALF + 13.0).origin
		if _clear(a, HALF + 11.0) and _clear(b, HALF + 11.0) and _dry(a) and _dry(b):
			a.y = ground_at(a)
			b.y = ground_at(b)
			poles.append(_between(a, b, 40.0))
		d = to
	_place({"PowerPole": poles}, 330.0, false)

	# Wind turbines on the hills.
	for i in 5:
		var a := i * TAU / 5 + 0.5 + id
		var p := centre + Vector3(cos(a), 0, sin(a)) * (extent + 150.0 + 60.0 * (i % 2))
		p.y = ground_at(p)
		var tower := MeshInstance3D.new()
		tower.mesh = model("Turbine", _finish)
		tower.transform = _xf(p, Vector3.ONE, 0.6)
		add_child(tower)
		var rotor := MeshInstance3D.new()
		rotor.mesh = model("Rotor", _finish)
		rotor.position = Vector3(3.6, 53.0, 0)
		rotor.rotation.x = i * 1.7
		tower.add_child(rotor)
		_rotors.append(rotor)


## Not in the river.
func _dry(p: Vector3) -> bool:
	return not TRACKS[id].has("river") or absf(p.z - _river(p.x)) > 29.0


## A piece wide metres long from a to b: it stays upright and slopes with the ground.
static func _between(a: Vector3, b: Vector3, wide: float) -> Transform3D:
	var x := (b - a) / wide
	return Transform3D(Basis(x, Vector3.UP, Vector3(x.x, 0, x.z).cross(Vector3.UP).normalized()), a)


func _build_start() -> void:
	var gate := point_at(0.0)
	_place({"Gantry": [gate]})  # lattice towers HALF + 1.2 m each side, a truss over the top, a chequered banner
	for text: Array in [[TRACKS[id].name.to_upper(), 0.24, 120], ["START  •  FINISH", -0.4, 56]]:
		var words := Label3D.new()
		words.text = text[0]
		words.font = load("res://assets/fonts/BebasNeue-Regular.ttf")
		words.font_size = text[2]
		words.pixel_size = 0.0066
		words.outline_size = 0
		words.modulate = Color(1, 0.76, 0.12) if text[2] < 100 else Color(0.96, 0.96, 0.94)
		words.transform = gate * Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-0.57, 5.95 + text[1], 0))
		words.shaded = false
		add_child(words)
	var things := {}
	for s: float in [-1.0, 1.0]:
		for d: float in [-16.0, -30.5]:
			_add(things, "Stand", _beside(d, s, HALF + 5.4, -0.15))
		for d: float in [-6.5, -23.2, -39.0]:
			_add(things, "Flag", _beside(d, s, HALF + 2.6, -0.05, PI / 2.0 * s))
		_add(things, "People1", _beside(-7.8, s, HALF + 3.6, -0.1))
		_add(things, "People0", _beside(-4.6, s, HALF + 3.4, -0.1))
		_add(things, "Tyres", _beside(-1.6, s, HALF + 2.6, -0.05))
	_place(things, 330.0, false)


# ---------------------------------------------------------------- traffic
func _build_traffic() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var colors := [Color(0.62, 0.64, 0.66), Color(0.035, 0.037, 0.042), Color(0.46, 0.035, 0.03), Color(0.04, 0.12, 0.3), Color(0.8, 0.8, 0.78),
		Color(0.07, 0.2, 0.15), Color(0.2, 0.21, 0.23), Color(0.5, 0.42, 0.32), Color(0.05, 0.3, 0.42)]
	var buses := [Color(0.62, 0.05, 0.04), Color(0.06, 0.24, 0.42), Color(0.08, 0.32, 0.2)]
	var hum: AudioStreamWAV = load("res://assets/sounds/S_Car.wav")
	_loop(hum)
	var num_cars := maxi(int(length / CAR_EVERY), 6)
	for i in num_cars:
		var lane := i % 3
		var nth := int(i / 3)
		var in_lane := int(num_cars / 3) + (1 if lane < num_cars % 3 else 0)
		var kind := (3 if nth % 4 == 1 else 2) if lane == 2 and nth % 2 == 1 else (1 if i % 4 == 1 else 0)  # sedan, hatch, van, bus
		var taxi := kind == 0 and nth % 3 == 2
		var node := MeshInstance3D.new()
		node.mesh = model("Car_Taxi" if taxi else "Car_" + CAR_KINDS[kind][0], _finish)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color(0.93, 0.62, 0.02) if taxi else (buses if kind == 3 else colors)[rng.randi_range(0, (buses if kind == 3 else colors).size() - 1)]
		paint.metallic = 0.25
		paint.roughness = 0.3
		var wheels := _shader("wheel")
		for surf in node.mesh.get_surface_count():
			match node.mesh.call("surface_get_name", surf):
				"Paint": node.set_surface_override_material(surf, paint)
				"Wheel": node.set_surface_override_material(surf, wheels)
		var sound := AudioStreamPlayer3D.new()
		sound.stream = hum
		sound.unit_size = 6.0
		sound.max_distance = 60.0
		sound.pitch_scale = (0.75 if kind >= 2 else 0.9) + LANE_SPEED[lane] / 40.0
		sound.volume_db = -4.0 if kind >= 2 else -8.0
		sound.autoplay = true
		node.add_child(sound)
		add_child(node)
		var start := (float(nth) / in_lane + lane * 0.11) * length
		cars.append({"node": node, "sound": sound, "wheels": wheels, "radius": WHEEL[kind], "lane": lane, "speed": LANE_SPEED[lane], "d": start, "v": LANE_SPEED[lane],  # evenly spaced: a lane never bunches up
			"half_len": CAR_KINDS[kind][1], "half_wid": CAR_KINDS[kind][2]})


static func _loop(w: AudioStreamWAV) -> void:
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(w.get_length() * w.mix_rate)


## Where a car is; clear is true in the traffic-free zone round the start (60 m before to 100 m after).
func car_at(car: Dictionary) -> Array:
	var d: float = car.d
	var fr := frame(d)
	return [Transform3D(Basis(Vector3.UP, yaw_of(fr[1])), fr[0] + fr[2] * ((car.lane - 1) * LANE_WIDTH)), d < 100 or d > length - 60]


## [push direction away from the car the point is inside (or Vector3.ZERO), rear_end (the car came up from
## behind: the rider is ahead of its middle), the car's velocity].
func traffic_push(p: Vector3) -> Array:
	for car in cars:
		var at := car_at(car)
		if at[1]:
			continue
		var local: Vector3 = (at[0] as Transform3D).affine_inverse() * p
		if absf(local.x) < car.half_len + 0.3 and absf(local.z) < car.half_wid + 0.4:
			var away: Vector3 = p - (at[0] as Transform3D).origin
			away.y = 0
			return [away.normalized(), local.x > 0, (at[0] as Transform3D).basis.x * float(car.v)]
	return [Vector3.ZERO, false, Vector3.ZERO]


## Host (or solo): drive the traffic. Each car keeps its lane speed but brakes, and stops if it has to,
## behind any rider in its lane, so riders are never mown down from behind.
func drive_traffic(dt: float) -> void:
	var spots := []  # [where along the road, rider speed]: found once per rider, not once per car
	for r: Dictionary in Net.riders.values():
		spots.append([along(r.pos), r.speed])
	for car in cars:
		var want: float = car.speed
		for spot in spots:
			var at: Vector2 = spot[0]
			var gap: float = fposmod(at.x - car.d + length * 0.5, length) - length * 0.5 - car.half_len  # metres to the rider ahead
			if gap > -1.0 and gap < 25.0 and absf(at.y - (car.lane - 1) * LANE_WIDTH) < car.half_wid + 1.0:
				want = minf(want, maxf(spot[1], 0.0) * 0.9 if gap > 6.0 else 0.0)
		for other: Dictionary in cars:  # queue behind a car that has stopped
			if other.lane == car.lane and not is_same(other, car):  # identity, not a field-by-field compare
				var gap: float = fposmod(other.d - car.d + length * 0.5, length) - length * 0.5 - car.half_len - other.half_len
				if gap > 0.0 and gap < 20.0:
					want = minf(want, other.v * 0.9 if gap > 4.0 else 0.0)
		car.v = move_toward(car.v, want, (9.0 if want < car.v else 3.0) * dt)
		car.d = fposmod(car.d + car.v * dt, length)


func car_distances() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for car in cars:
		out.append(car.d)
		out.append(car.v)
	return out


## Clients: take the host's traffic, then keep it moving smoothly until the next update.
func set_car_distances(data: PackedFloat32Array) -> void:
	for i in mini(cars.size(), data.size() / 2):
		var car: Dictionary = cars[i]
		var err := fposmod(data[i * 2] - car.d + length * 0.5, length) - length * 0.5
		car.d = data[i * 2] if absf(err) > 15.0 else car.d + err * 0.5
		car.v = data[i * 2 + 1]


func _process(dt: float) -> void:
	for rotor in _rotors:
		rotor.rotate_x(dt * 1.1)
	if not Net.home and multiplayer.is_server():
		drive_traffic(dt)
	elif Net.home:
		for car in cars:  # menu: just cruise
			car.d = fposmod(car.d + car.speed * dt, length)
	else:
		for car in cars:  # between host updates
			car.d = fposmod(car.d + car.v * dt, length)
	for car in cars:
		var at := car_at(car)
		var node: Node3D = car.node
		node.transform = at[0]
		(car.wheels as ShaderMaterial).set_shader_parameter("roll", car.d / car.radius)
		if node.visible == at[1]:  # only when a car enters or leaves the clear zone at the start
			node.visible = not at[1]
			(car.sound as AudioStreamPlayer3D).stream_paused = at[1]
