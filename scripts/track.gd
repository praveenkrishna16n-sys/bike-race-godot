class_name Track
extends Node3D
## The whole world for one of TRACKS: a closed road from town out to the countryside, its scenery, lighting and
## traffic. Every machine builds the same copy from fixed seeds; the host drives the traffic and sends it out
## with the race state. Units are metres; the ground is y = 0.

## Each track: a closed loop of points (metres, x/z) starting with downtown, and the point where town ends.
const TRACKS := [
	{"name": "Downtown Loop", "city_end": 7, "points": [Vector2(0, 0), Vector2(240, 0), Vector2(360, 0), Vector2(440, 60),
		Vector2(440, 240), Vector2(400, 320), Vector2(240, 340), Vector2(120, 340), Vector2(0, 400), Vector2(-160, 560),
		Vector2(-360, 520), Vector2(-480, 360), Vector2(-400, 200), Vector2(-520, 40), Vector2(-360, -100), Vector2(-160, 0)]},
	{"name": "Riverside Sprint", "city_end": 5, "points": [Vector2(0, 0), Vector2(260, 0), Vector2(380, 40), Vector2(420, 160),
		Vector2(360, 280), Vector2(200, 320), Vector2(0, 300), Vector2(-180, 320), Vector2(-320, 260), Vector2(-360, 140),
		Vector2(-300, 30), Vector2(-160, 0)]},
	{"name": "Hill Country", "city_end": 2, "points": [Vector2(0, 0), Vector2(200, 0), Vector2(320, 0), Vector2(460, 80),
		Vector2(560, 240), Vector2(520, 420), Vector2(380, 520), Vector2(200, 500), Vector2(80, 600), Vector2(-100, 640),
		Vector2(-300, 560), Vector2(-420, 400), Vector2(-560, 260), Vector2(-540, 80), Vector2(-400, -60), Vector2(-200, -40)]},
]
const ROAD_WIDTH := 10.5           # one-way, three 3.5 m lanes
const LANE_WIDTH := ROAD_WIDTH / 3.0
const HALF := ROAD_WIDTH / 2.0
const LANE_SPEED := [16.0, 13.0, 10.0]  # m/s, left to right; one speed per lane so cars never catch each other
const CAR_EVERY := 90.0  # metres of road per car: busy enough to weave through

var id := 0                  # which of TRACKS; set before adding to the tree
var tod := 0                 # which of TIMES; set_time() changes it on the fly
## Time of day: sun direction, colours and grading. Sunset is low, warm and long-shadowed; night is moonlit with
## glowing street lamps (riders get headlights, see Bike).
const TIMES := [
	{"name": "Day", "sun_dir": Vector3(-62, 140, 0), "sun": Color(1, 0.92, 0.8), "sun_energy": 1.3, "top": Color(0.22, 0.45, 0.85),
		"horizon": Color(0.68, 0.8, 0.92), "ambient": Color(0.8, 0.8, 0.82), "ambient_energy": 0.7, "fog": 0.0006, "glow": 0.4,
		"saturation": 1.3, "contrast": 1.12, "lamps": 4.0},
	{"name": "Sunset", "sun_dir": Vector3(-11, 160, 0), "sun": Color(1, 0.55, 0.28), "sun_energy": 1.5, "top": Color(0.2, 0.22, 0.48),
		"horizon": Color(1, 0.56, 0.36), "ambient": Color(0.78, 0.6, 0.58), "ambient_energy": 0.55, "fog": 0.0009, "glow": 0.7,
		"saturation": 1.35, "contrast": 1.18, "lamps": 6.0},
	{"name": "Night", "sun_dir": Vector3(-38, 60, 0), "sun": Color(0.55, 0.65, 1), "sun_energy": 0.22, "top": Color(0.008, 0.012, 0.035),
		"horizon": Color(0.05, 0.07, 0.16), "ambient": Color(0.4, 0.47, 0.72), "ambient_energy": 0.85, "fog": 0.0012, "glow": 1.1,
		"saturation": 1.2, "contrast": 1.2, "lamps": 14.0},
]
var _sun := DirectionalLight3D.new()
var _env := Environment.new()
var _sky := ProceduralSkyMaterial.new()
var _lamp_mat: StandardMaterial3D
var centre := Vector3.ZERO   # middle of the track, and how far its road reaches from there
var extent := 0.0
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
	set_time(tod)  # last: needs the street lamps' material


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
	return HALF + 1.6  # town: a pedestrian railing on the kerb; country: guard rails. Buildings stay 5 m+ beyond it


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


## Many copies of one mesh in a single draw call.
func _batch(mesh: Mesh, mat: Material, xforms: Array) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if mat:
		mi.material_override = mat
	add_child(mi)


static func _card(card: String) -> Mesh:
	var s: Node = load("res://assets/cards/%s.glb" % card).instantiate()
	var mesh: Mesh = (s.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	s.free()
	return mesh


func _clear(p: Vector3, need: float) -> bool:
	return absf(along(p).y) >= need


## A flat strip following the road, half_width each side of the centre line.
func _ribbon(half_width: float, y: float, d0: float, d1: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev: Array = []
	var d := d0
	while true:
		var fr := frame(d)
		var row := [fr[0] - fr[2] * half_width + Vector3(0, y, 0), fr[0] + fr[2] * half_width + Vector3(0, y, 0)]
		if not prev.is_empty():
			for v in [prev[0], row[0], prev[1], prev[1], row[0], row[1]]:  # clockwise seen from above: Godot's front face
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		prev = row
		if d >= d1:
			break
		d = minf(d + 3.0, d1)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # flat on the ground: nothing to shade
	mi.material_override = mat
	add_child(mi)


# ---------------------------------------------------------------- world
func _build_lighting() -> void:
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 120.0
	if OS.has_feature("web") or OS.has_feature("mobile"):  # phones: shadows near the rider only, in 2 zones not 4
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_max_distance = 60.0
	add_child(_sun)
	_env.sky = Sky.new()
	_env.sky.sky_material = _sky
	_env.background_mode = Environment.BG_SKY
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR  # neutral fill: sky fill turned shade blue
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.fog_enabled = true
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
	_sun.light_energy = p.sun_energy
	_sky.sky_top_color = p.top
	_sky.sky_horizon_color = p.horizon
	_sky.ground_horizon_color = p.horizon
	_env.ambient_light_color = p.ambient
	_env.ambient_light_energy = p.ambient_energy
	_env.fog_light_color = p.horizon
	_env.fog_density = p.fog
	_env.glow_intensity = p.glow
	_env.glow_hdr_threshold = 0.8 if t == 2 else 1.0  # at night the lamps and headlights bloom
	_env.adjustment_saturation = p.saturation
	_env.adjustment_contrast = p.contrast
	_lamp_mat.emission_energy_multiplier = p.lamps


func _build_road() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	ground.mesh = plane
	ground.position = centre
	ground.material_override = _mat(Color(0.2, 0.42, 0.1), 0.95)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	_ribbon(HALF + 6.0, 0.03, 0.0, city_end, _mat(Color(0.62, 0.6, 0.57), 0.85))      # pavements
	_ribbon(HALF + 2.5, 0.02, city_end, length, _mat(Color(0.42, 0.33, 0.22), 0.95))   # dirt shoulders
	_ribbon(HALF, 0.06, 0.0, length, _mat(Color(0.16, 0.16, 0.17), 0.75))              # tarmac
	var box := BoxMesh.new()
	var lines := []
	var d := 0.0
	while d < length:
		var fr := frame(d)
		var yaw := yaw_of(fr[1])
		for s in [-1.0, 1.0]:
			if fmod(d, 12.0) < 1.0:  # dashed lane dividers
				lines.append(_xf(fr[0] + fr[2] * s * LANE_WIDTH * 0.5 + Vector3(0, 0.08, 0), Vector3(3, 0.02, 0.12), yaw))
			lines.append(_xf(fr[0] + fr[2] * s * (HALF - 0.4) + Vector3(0, 0.08, 0), Vector3(6, 0.02, 0.15), yaw))
		d += 6.0
	_batch(box, _mat(Color(0.9, 0.9, 0.86), 0.5), lines)


func _build_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var box := BoxMesh.new()
	var curbs := []
	var d := 0.0
	while d < city_end:
		var fr := frame(d)
		for s in [-1.0, 1.0]:
			curbs.append(_xf(fr[0] + fr[2] * s * (HALF + 0.12) + Vector3(0, 0.09, 0), Vector3(6.2, 0.15, 0.25), yaw_of(fr[1])))
		d += 6.0
	_batch(box, _mat(Color(0.55, 0.55, 0.53), 0.7), curbs)
	# Pedestrian railings along the kerb keep riders off the pavement, well clear of the buildings.
	var posts := []
	var rails := []
	d = 0.0
	while d < city_end + 2.0:
		var fr := frame(d)
		var yaw := yaw_of(fr[1])
		for s in [-1.0, 1.0]:
			var post: Vector3 = fr[0] + fr[2] * s * (HALF + 1.7)
			if _clear(post, HALF + 1.2) and absf(fposmod(d - 30.0 + 32.5, 65.0) - 32.5) > 5.0:  # gaps at the zebra crossings (30 m, then every 65 m)
				posts.append(_xf(post + Vector3(0, 0.5, 0), Vector3(0.06, 1.0, 0.06)))
				rails.append(_xf(post + fr[1] * 1.5 + Vector3(0, 0.95, 0), Vector3(3.05, 0.06, 0.06), yaw))
				rails.append(_xf(post + fr[1] * 1.5 + Vector3(0, 0.45, 0), Vector3(3.05, 0.05, 0.05), yaw))
		d += 3.0
	_batch(box, _mat(Color(0.12, 0.3, 0.22), 0.5, 0.6), posts + rails)  # painted dark green, like city railings

	# Buildings are cards: a 16 x 20 m box wearing a facade baked from a detailed model (make_cards.py).
	var styles := ["Stone", "Brick", "Glass"]
	var sizes := ["Low", "Mid", "High"]
	var lots := {}
	d = 6.0
	while d < city_end:
		var fr := frame(d)
		for s in [-1.0, 1.0]:
			var key := "SM_Building_%s%s" % [styles[rng.randi_range(0, 2)], sizes[rng.randi_range(0, 2)]]
			var off := HALF + 7.0 + 10.0
			var c: Vector3 = fr[0] + fr[2] * s * off
			if _clear(c, off - 0.5):  # else it would sit on another stretch of road
				lots.get_or_add(key, []).append(_xf(c, Vector3.ONE, yaw_of(fr[1])))
		d += rng.randf_range(17.0, 22.0)
	for key in lots:
		_batch(_card(key), null, lots[key])

	var dark := _mat(Color(0.05, 0.05, 0.06), 0.4, 0.8)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 8  # posts and poles are thin: 8 sides look round (the default 64 cost 700k triangles)
	cyl.rings = 0
	var poles := []
	var arms := []
	var lamps := []
	d = 12.0
	while d < city_end:
		var fr := frame(d)
		var yaw := yaw_of(fr[1])
		for s in [-1.0, 1.0]:
			var base: Vector3 = fr[0] + fr[2] * s * (HALF + 2.5)
			poles.append(_xf(base + Vector3(0, 4, 0), Vector3(0.14, 8, 0.14)))
			arms.append(_xf(base - fr[2] * s * 0.8 + Vector3(0, 7.95, 0), Vector3(0.1, 0.1, 1.7), yaw))
			lamps.append(_xf(base - fr[2] * s * 1.5 + Vector3(0, 7.8, 0), Vector3(0.6, 0.08, 0.3), yaw))
		d += 25.0
	# Crossings with zebra stripes and traffic lights
	var zebra := []
	var housings := []
	var reds := []
	d = 30.0
	while d < city_end - 10:
		var fr := frame(d)
		var yaw := yaw_of(fr[1])
		for k in 9:
			zebra.append(_xf(fr[0] + fr[2] * ((k - 4) * 1.1) + Vector3(0, 0.09, 0), Vector3(0.5, 0.02, 3.0), yaw + PI / 2))
		for s in [-1.0, 1.0]:
			var base: Vector3 = fr[0] + fr[2] * s * (HALF + 1.2) - fr[1] * s * 2.5
			poles.append(_xf(base + Vector3(0, 2.8, 0), Vector3(0.12, 5.6, 0.12)))
			housings.append(_xf(base + Vector3(0, 6.1, 0), Vector3(0.3, 1.0, 0.35), yaw))
			reds.append(_xf(base - fr[1] * s * 0.16 + Vector3(0, 6.4, 0), Vector3(0.2, 0.2, 0.2)))
		d += 65.0
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 12  # bushes, rocks, hills and lamps: smooth enough (the default cost ~8k triangles each)
	sphere.rings = 6
	_batch(cyl, dark, poles)
	_batch(box, dark, arms + housings)
	_lamp_mat = _mat(Color(1, 0.85, 0.6), 0.3, 0, 4.0)
	_batch(box, _lamp_mat, lamps)
	_batch(box, _mat(Color(0.9, 0.9, 0.86), 0.5), zebra)
	_batch(sphere, _mat(Color(1, 0.05, 0), 0.3, 0, 6.0), reds)


func _build_countryside() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4321
	var box := BoxMesh.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 8  # posts and poles are thin: 8 sides look round (the default 64 cost 700k triangles)
	cyl.rings = 0
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 12  # bushes, rocks, hills and lamps: smooth enough (the default cost ~8k triangles each)
	sphere.rings = 6
	var posts := []
	var rails := []
	var d := city_end + 2.0
	while d < length - 15:  # guard rails keep riders on the road
		var fr := frame(d)
		for s in [-1.0, 1.0]:
			var post: Vector3 = fr[0] + fr[2] * s * (HALF + 1.7)
			if _clear(post, HALF + 1.2):
				posts.append(_xf(post + Vector3(0, 0.4, 0), Vector3(0.1, 0.8, 0.1)))
				rails.append(_xf(post + fr[1] * 2.0 + Vector3(0, 0.6, 0), Vector3(4.05, 0.3, 0.06), yaw_of(fr[1])))
		d += 4.0
	_batch(cyl, _mat(Color(0.55, 0.55, 0.57), 0.4, 0.8), posts)
	_batch(box, _mat(Color(0.62, 0.62, 0.64), 0.3, 0.9), rails)

	# Trees are cards: baked detailed trees on two crossed cut-outs (make_cards.py).
	var trees := []
	var pines := []
	d = city_end + 4.0
	while d < length - 8:
		var fr := frame(d)
		var off := rng.randf_range(HALF + 5, HALF + 60)
		var c: Vector3 = fr[0] + fr[2] * (off if rng.randf() < 0.5 else -off)
		var size := rng.randf_range(3.0, 5.5)
		var pine := rng.randf() < 0.45
		if _clear(c, HALF + 4):
			(pines if pine else trees).append(_xf(c, Vector3.ONE * size / 4.0, rng.randf_range(0, TAU)))
		d += rng.randf_range(3.0, 7.0)
	_batch(_card("SM_TreeCard"), null, trees)
	_batch(_card("SM_PineCard"), null, pines)

	var bushes := []
	var rocks := []
	d = city_end + 3.0
	while d < length - 8:
		var fr := frame(d)
		var s := -1.0 if rng.randf() < 0.5 else 1.0
		var bush: Vector3 = fr[0] + fr[2] * s * rng.randf_range(HALF + 2.6, HALF + 4.8)
		if _clear(bush, HALF + 2.2):
			bushes.append(_xf(bush + Vector3(0, 0.3, 0), Vector3(rng.randf_range(1, 1.8), 0.8, rng.randf_range(1, 1.8))))
		var rock: Vector3 = fr[0] - fr[2] * s * rng.randf_range(HALF + 6, HALF + 30)
		if _clear(rock, HALF + 5):
			rocks.append(_xf(rock, Vector3(rng.randf_range(1, 3), rng.randf_range(0.6, 1.4), rng.randf_range(1, 2.5)), rng.randf_range(0, TAU)))
		d += rng.randf_range(5.0, 11.0)
	_batch(sphere, _mat(Color(0.14, 0.34, 0.08), 0.9), bushes)
	_batch(sphere, _mat(Color(0.45, 0.43, 0.4), 0.9), rocks)

	var hills := []
	for i in 14:
		var a := i * TAU / 14 + rng.randf_range(-0.2, 0.2)
		var r := extent + rng.randf_range(350, 500)  # hills stay clear of the road on every track
		var size := rng.randf_range(300, 600)
		hills.append(_xf(centre + Vector3(cos(a) * r, -size * 0.3, sin(a) * r), Vector3.ONE * size))
	_batch(sphere, _mat(Color(0.16, 0.38, 0.1), 0.95), hills)
	# A ring of baked mountain-range cards (400 x 100 m each) round the world, overlapping in two rows.
	var mountains := []
	for i in 18:
		var a := i * TAU / 18
		var r := extent + (1100.0 if i % 2 else 900.0)
		mountains.append(_xf(centre + Vector3(cos(a) * r, -20, sin(a) * r), Vector3.ONE * rng.randf_range(2.2, 2.8), -a - PI / 2))
	_batch(_card("SM_Mountains"), null, mountains)


func _build_start() -> void:
	var fr := frame(0.0)
	var yaw := yaw_of(fr[1])
	var box := BoxMesh.new()
	var white := []
	var black := []
	for row in 2:
		for col in 10:
			var side: Vector3 = fr[2] * (col * 1.05 - HALF + 0.525)
			((white if (row + col) % 2 else black) as Array).append(_xf(fr[0] + fr[1] * (row - 0.5) + side + Vector3(0, 0.09, 0), Vector3(1, 0.02, 1.05), yaw))
			((black if (row + col) % 2 else white) as Array).append(_xf(fr[0] + fr[1] * 0.04 + side + Vector3(0, 6.4 + row * 0.5, 0), Vector3(0.05, 0.5, 1.05), yaw))
	_batch(box, _mat(Color(0.92, 0.92, 0.92), 0.5), white)
	_batch(box, _mat(Color(0.03, 0.03, 0.03), 0.5), black)
	var gantry := []
	for s in [-1.0, 1.0]:
		gantry.append(_xf(fr[0] + fr[2] * s * (HALF + 1) + Vector3(0, 3.8, 0), Vector3(0.5, 7.6, 0.5), yaw))
	gantry.append(_xf(fr[0] + Vector3(0, 7.6, 0), Vector3(0.6, 0.6, ROAD_WIDTH + 3), yaw))
	_batch(box, _mat(Color(0.75, 0.05, 0.04), 0.35, 0.1), gantry)


# ---------------------------------------------------------------- traffic
func _build_traffic() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var colors := [Color(0.7, 0.7, 0.72), Color(0.03, 0.03, 0.035), Color(0.5, 0.02, 0.02), Color(0.02, 0.12, 0.4),
		Color(0.85, 0.65, 0.05), Color(0.9, 0.9, 0.9), Color(0.05, 0.25, 0.12)]
	var hum: AudioStreamWAV = load("res://assets/sounds/S_Car.wav")
	_loop(hum)
	var num_cars := maxi(int(length / CAR_EVERY), 6)
	for i in num_cars:
		var lane := i % 3
		var nth := int(i / 3)
		var in_lane := int(num_cars / 3) + (1 if lane < num_cars % 3 else 0)
		var kind := 2 if lane == 2 and nth % 2 == 1 else (1 if i % 4 == 1 else 0)  # 0 sedan, 1 SUV, 2 box truck
		var node: Node3D = load("res://assets/cars/%s.fbx" % ["SM_Sedan", "SM_SUV", "SM_Truck"][kind]).instantiate()
		var paint := _mat(colors[rng.randi_range(0, colors.size() - 1)], 0.3, 0.1)
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			for surf in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(surf)
				if m and m.resource_name.begins_with("Paint"):
					mi.set_surface_override_material(surf, paint)
		var sound := AudioStreamPlayer3D.new()
		sound.stream = hum
		sound.unit_size = 6.0
		sound.max_distance = 60.0
		sound.pitch_scale = (0.75 if kind == 2 else 0.9) + LANE_SPEED[lane] / 40.0
		sound.volume_db = -4.0 if kind == 2 else -8.0
		sound.autoplay = true
		node.add_child(sound)
		add_child(node)
		var start := (float(nth) / in_lane + lane * 0.11) * length
		cars.append({"node": node, "sound": sound, "lane": lane, "speed": LANE_SPEED[lane], "d": start, "v": LANE_SPEED[lane],  # evenly spaced: a lane never bunches up
			"half_len": 3.0 if kind == 2 else 2.3, "half_wid": 1.25 if kind == 2 else 1.0})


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
		if node.visible == at[1]:  # only when a car enters or leaves the clear zone at the start
			node.visible = not at[1]
			(car.sound as AudioStreamPlayer3D).stream_paused = at[1]
