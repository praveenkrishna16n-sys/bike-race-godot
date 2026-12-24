class_name Ghost
extends Node3D
## Solo races: every lap is recorded (10 samples a second); the fastest lap on each track is kept on the device and
## replayed by a see-through, silent bike on later laps, to race against.

const RATE := 0.1  # seconds between samples
const FIELDS := 5  # t, x, z, yaw, speed

var best := PackedFloat32Array()  # the saved lap, FIELDS values per sample
var _track := -1
var _rec := PackedFloat32Array()
var _rec_lap := 0
var _next := 0.0
var _bike: Bike


static func path(track: int) -> String:
	return "user://ghost_%d.dat" % track


static func load_lap(track: int) -> PackedFloat32Array:
	var f := FileAccess.open(path(track), FileAccess.READ)
	if f == null:
		return PackedFloat32Array()
	var data = f.get_var()
	return data if data is PackedFloat32Array else PackedFloat32Array()


static func save_lap(track: int, data: PackedFloat32Array) -> void:
	var f := FileAccess.open(path(track), FileAccess.WRITE)
	if f:
		f.store_var(data)


static func lap_time(data: PackedFloat32Array) -> float:
	return data[data.size() - FIELDS] if data.size() >= FIELDS else -1.0


## Where the recorded rider was t seconds into the lap: [position, yaw, speed], blended between samples.
static func sample(data: PackedFloat32Array, t: float) -> Array:
	var n := data.size() / FIELDS
	var i := clampi(int(t / RATE), 0, n - 2)
	while i > 0 and data[i * FIELDS] > t:  # samples are close to, not exactly, RATE apart
		i -= 1
	while i < n - 2 and data[(i + 1) * FIELDS] < t:
		i += 1
	var a := i * FIELDS
	var b := (i + 1) * FIELDS
	var k := clampf((t - data[a]) / maxf(data[b] - data[a], 1e-4), 0, 1)
	var pos := Vector3(lerpf(data[a + 1], data[b + 1], k), 0, lerpf(data[a + 2], data[b + 2], k))
	return [pos, lerp_angle(data[a + 3], data[b + 3], k), lerpf(data[a + 4], data[b + 4], k)]


func update(dt: float, me_bike: Bike) -> void:
	var me := Net.me()
	var racing: bool = Net.solo and Net.phase == Net.Phase.RACING and not me.is_empty() and me.finish < 0
	if Net.track_id != _track:
		_track = Net.track_id
		best = load_lap(_track)
	if not racing:
		_rec_lap = 0
		_show(false)
		return
	var t: float = Net.now() - me.lap_start
	if me.lap != _rec_lap:  # crossed the line
		if _rec_lap >= 1 and _rec.size() >= FIELDS * 10:  # a whole lap was recorded
			var lt := lap_time(_rec)
			if best.is_empty() or lt < lap_time(best):
				best = _rec.duplicate()
				save_lap(_track, best)
		_rec = PackedFloat32Array()
		_rec_lap = me.lap
		_next = 0.0
	if _rec_lap >= 1 and t >= _next:
		_next = t + RATE
		_rec.append_array([t, me_bike.position.x, me_bike.position.z, me_bike.rotation.y, me_bike.speed])
	if _rec_lap < 1 or best.size() < FIELDS * 2 or t > lap_time(best):
		_show(false)
		return
	_show(true, me_bike.model)
	var s := sample(best, t)
	_bike.follow(s[0], s[1], s[2])
	_bike.animate(dt)


func _show(on: bool, model := 0) -> void:
	if not on:
		if _bike:
			_bike.visible = false
		return
	if _bike == null:
		_bike = Bike.new()
		_bike.silent = true
		add_child(_bike)
	if _bike.model != model:
		_bike.set_model(model)
		for g in _bike.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).material_override = Track._shader("ghost")
			if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				(g as GeometryInstance3D).visible = false
	_bike.visible = true
