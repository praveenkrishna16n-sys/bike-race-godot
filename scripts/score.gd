class_name Score
extends Node
## Points during a race: near misses with traffic, overtakes, clean laps, chained into a combo. Banked into the
## Profile when you finish. The HUD draws points, combo and the pop-ups.

const NEAR_MISS := 50
const OVERTAKE := 100
const CLEAN_LAP := 200
const COMBO_WINDOW := 4.0  # seconds to chain the next event
const MAX_COMBO := 5
const PASS_GAP := 5.0  # metres: side-by-side riders swap places every frame; only a clear pass counts

var points := 0
var combo := 1
var popups: Array = []  # {text, t, big}: shown for a moment, rising
var banked := false

var _combo_until := 0.0
var _near := {}  # car index -> true while we are alongside it
var _behind := {}  # rider id -> true once they led us by more than PASS_GAP
var _last_lap := 0
var _crashed_lap := false
var _seen_crash := 0.0


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func reset() -> void:
	points = 0
	combo = 1
	popups.clear()
	banked = false
	_near.clear()
	_behind.clear()
	_last_lap = 0
	_crashed_lap = false


func award(what: String, pts: int) -> void:
	var t := _now()
	combo = mini(combo + 1, MAX_COMBO) if t < _combo_until else 1
	_combo_until = t + COMBO_WINDOW
	points += pts * combo
	popups.append({"text": "%s  +%d%s" % [what, pts * combo, ("  x%d" % combo) if combo > 1 else ""], "t": t, "big": false})


func note(text: String) -> void:  # a message with no points
	popups.append({"text": text, "t": _now(), "big": true})


func update(bike: Bike, track: Track) -> void:
	var t := _now()
	popups = popups.filter(func(p): return t - p.t < 1.6)
	if t > _combo_until:
		combo = 1
	var me := Net.me()
	if Net.home or me.is_empty():
		return
	if me.finish >= 0:  # checked before the phase: a solo race is FINISHED the moment you cross the line
		if not banked:  # once, at the line
			banked = true
			Profile.add_points(points)
			if Profile.offer_lap(Net.track_id, me.best):
				note("NEW BEST LAP  " + _clock(me.best))
		return
	if Net.phase != Net.Phase.RACING:
		return
	if bike.invincible_until > _seen_crash:  # crashed: the lap isn't clean and the combo breaks
		_seen_crash = bike.invincible_until
		_crashed_lap = true
		combo = 1
		_combo_until = 0.0

	# Near misses: riding past a car close alongside, clearly faster, without hitting it.
	for i in track.cars.size():
		var car: Dictionary = track.cars[i]
		var at: Array = track.car_at(car)
		if at[1]:
			continue
		var local: Vector3 = (at[0] as Transform3D).affine_inverse() * bike.position
		var alongside: bool = absf(local.x) < car.half_len + 1.0 and absf(local.z) > car.half_wid + 0.3 and absf(local.z) < car.half_wid + 1.8
		if alongside and not _near.has(i) and bike.speed - car.v > 4.0 and t >= bike.invincible_until:
			_near[i] = true
			award("NEAR MISS", NEAR_MISS)
		elif absf(local.x) > car.half_len + 4.0 or absf(local.z) > car.half_wid + 4.0:
			_near.erase(i)

	# Overtakes: a rider who was clearly ahead is now clearly behind.
	for id in Net.riders:
		if id == Net.my_id():
			continue
		var gap: float = me.progress - Net.riders[id].progress
		if gap < -PASS_GAP:
			_behind[id] = true
		elif gap > PASS_GAP and _behind.has(id):
			_behind.erase(id)
			award("OVERTAKE", OVERTAKE)

	# Clean laps: a whole lap without crashing (the first crossing only starts lap 1).
	if me.lap > _last_lap:
		if _last_lap >= 1 and not _crashed_lap:
			award("CLEAN LAP", CLEAN_LAP)
		_crashed_lap = false
		_last_lap = me.lap


static func _clock(sec: float) -> String:
	var m := int(sec / 60.0)
	return "%d:%05.2f" % [m, sec - m * 60]
