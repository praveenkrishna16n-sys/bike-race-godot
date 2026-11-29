class_name Bike
extends Node3D
## Arcade motorcycle with its rider. The local rider's bike runs the physics here; other riders' bikes
## glide to the positions their owners report. Models face +X with the ground at y = 0.

const TOP_SPEED := 30.56  # m/s, 110 km/h
const GRIP := 7.0  # m/s^2 of sideways grip (about a 35 degree lean): tightest turn radius = speed^2 / GRIP

var local := false
var model := -1
var speed := 0.0
var shake := 0.0
var invincible_until := 0.0  # after a crash: rides through traffic and can't crash again for 3 s
var knock := Vector3.ZERO      # sideways shove from a kick or a smash, fades out
var kick_side := 0.0           # -1/+1 while a kick is out (sent to the other riders), else 0
var throttle_in := 0.0         # our own rider's throttle, for the engine sound

const ENGINE_RPM := {"Four": [1700, 4600, 8200, 12000], "Twin": [1300, 3400, 5800, 8200]}  # tools/make_engine_sounds.py
const KICK_TIME := 0.45

var _lean := 0.0
var _steer := 0.0  # the handlebar: follows the input over a fraction of a second, not instantly
var _last_yaw := 0.0
var _front_angle := 0.0
var _rear_angle := 0.0
var _revs := 0.25
var _on_throttle := 0.0
var _last_speed := 0.0
var _lean_node := Node3D.new()
var _body := Node3D.new()
var _front := Node3D.new()
var _rear := Node3D.new()
var _layers: Array[AudioStreamPlayer3D] = []
var _engine_set := ""
var _gear := 0
var _shift_cut := 0.0
var _pop := AudioStreamPlayer3D.new()
var _kick_t := 0.0
var _remote_kick := 0.0
var _leg := Node3D.new()
var _wind := AudioStreamPlayer.new()
var _crash := AudioStreamPlayer3D.new()


func _ready() -> void:
	add_child(_lean_node)
	for n in [_body, _front, _rear]:
		_lean_node.add_child(n)
	for i in 4:
		var layer := AudioStreamPlayer3D.new()
		layer.unit_size = 8.0
		layer.max_distance = 90.0
		layer.volume_db = -80
		add_child(layer)
		_layers.append(layer)
	_pop.stream = load("res://assets/sounds/S_Pop.wav")
	_pop.unit_size = 8.0
	add_child(_pop)
	_build_leg()
	_wind.stream = _looped("S_Wind")
	_wind.volume_db = -80
	add_child(_wind)
	if local:
		_wind.play()
	_crash.stream = load("res://assets/sounds/S_Crash.wav")
	add_child(_crash)
	_last_yaw = rotation.y


static func _looped(sound: String) -> AudioStreamWAV:
	var w: AudioStreamWAV = load("res://assets/sounds/%s.wav" % sound)
	Track._loop(w)
	return w


func set_model(i: int) -> void:
	i = clampi(i, 0, Catalog.BIKES.size() - 1)
	if i == model:
		return
	model = i
	for holder in [_body, _front, _rear]:
		for c in holder.get_children():
			c.queue_free()
	_body.add_child(Catalog.scene("Bike", i).instantiate())
	_body.add_child(Catalog.scene("Rider", i).instantiate())
	_front.add_child(Catalog.scene("Bike", i, "_WheelF").instantiate())
	_rear.add_child(Catalog.scene("Bike", i, "_WheelR").instantiate())
	var b: Dictionary = Catalog.BIKES[i]
	_front.position = Vector3(b.front[0], b.front[1], 0)
	_rear.position = Vector3(b.rear[0], b.rear[1], 0)
	if b.engine != _engine_set:  # four-cylinder or twin recordings
		_engine_set = b.engine
		for j in 4:
			_layers[j].stream = _looped("S_%s%d" % [b.engine, j])
			_layers[j].play()


## A leather-clad leg with a boot that swings out sideways for a kick (the rider model itself is one pose).
func _build_leg() -> void:
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.16, 0.1, 0.07)
	leather.roughness = 0.6
	var shin := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.08
	capsule.height = 0.9
	shin.mesh = capsule
	shin.position = Vector3(0, -0.45, 0)
	shin.material_override = leather
	var boot := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.3, 0.12, 0.13)
	boot.mesh = box
	boot.position = Vector3(0.08, -0.88, 0)
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.03, 0.03, 0.03)
	boot.material_override = black
	_leg.add_child(shin)
	_leg.add_child(boot)
	_leg.position = Vector3(-0.15, 0.9, 0)  # hip, roughly where every rider sits
	_leg.visible = false
	_lean_node.add_child(_leg)


## Another rider's reported kick: start it once when it begins, not again while it is still being reported.
func remote_kick(side: float) -> void:
	if side != 0.0 and _remote_kick == 0.0:
		kick(side)
	_remote_kick = side


## Swing a leg out to one side (-1 left, +1 right). Plays whether or not anyone is there to hit.
func kick(side: float) -> void:
	if _kick_t > 0:
		return
	kick_side = signf(side) if side != 0 else 1.0
	_kick_t = KICK_TIME
	_pop.pitch_scale = 2.2  # a quick whoosh-thump
	_pop.volume_db = -8.0
	_pop.play()


func place(xf: Transform3D) -> void:
	transform = xf
	speed = 0.0
	_last_yaw = rotation.y


## Local rider: throttle and steer in -1..1.
func ride(dt: float, throttle: float, steer: float, track: Track) -> void:
	if not Net.can_ride():
		throttle = 0.0
		steer = 0.0
		speed = 0.0
	if Net.me().get("finish", -1.0) >= 0:
		throttle = -0.25 if speed > 0 else 0.0  # past the finish: no more throttle, brake gently to a stop
	var at := track.along(position)
	var max_speed := TOP_SPEED * 0.45 if absf(at.y) > Track.HALF + 1.0 else TOP_SPEED  # off the tarmac bleeds speed
	if throttle > 0:
		var x := clampf(speed / (TOP_SPEED * 1.03), 0, 1)
		speed += 3.6 * throttle * dt * (1.0 - x * x)  # a 150cc commuter: 0-60 in ~5 s, 0-100 in ~12 s, 110 after ~18 s

	elif throttle < 0:
		speed += (9.0 if speed > 0 else 4.0) * throttle * dt
	else:
		speed -= signf(speed) * minf(absf(speed), 3.5 * dt)
	speed = minf(speed, TOP_SPEED) if throttle >= 0 else speed
	if speed > max_speed:
		speed = maxf(max_speed, speed - 25.0 * dt)
	speed = maxf(speed, -6.0)
	var frac := absf(speed) / TOP_SPEED
	_steer = move_toward(_steer, steer, dt * (2.2 if absf(steer) > absf(_steer) else 3.5))  # ease in, settle back a bit quicker
	# Turning is limited by grip, like a real bike: the faster you go, the wider your tightest turn (brake for corners).
	var yaw_rate := _steer * minf(deg_to_rad(55.0), GRIP / maxf(absf(speed), 0.1)) * clampf(absf(speed) / 4.0, 0, 1) * (-1.0 if speed < 0 else 1.0)
	rotation.y -= yaw_rate * dt  # steering right turns towards +Z
	var fwd := global_basis.x
	position += fwd * speed * dt + knock * dt
	knock = knock.move_toward(Vector3.ZERO, 14.0 * dt)

	# Barriers: pavement and buildings in town, guard rails outside.
	at = track.along(position)
	var wall := track.wall_at(at.x)
	if absf(at.y) > wall:
		var out: Vector3 = track.frame(at.x)[2] * signf(at.y)
		position -= out * (absf(at.y) - wall)
		if absf(fwd.dot(out)) > 0.5:  # head-on: crash
			crash(clampf(absf(speed) / 15.0, 0.3, 1.0))
			speed *= -0.2
		else:  # glancing: scrape along it
			speed *= 0.92
	if _clock() >= invincible_until:
		var hit := track.traffic_push(position)
		var push: Vector3 = hit[0]
		if push != Vector3.ZERO and hit[1]:  # a car caught us from behind: shoved clear, no crash
			position += push * 0.3
		elif push != Vector3.ZERO:
			crash(clampf(absf(speed) / 15.0, 0.3, 1.0))
			speed *= 0.15
			position += push * 1.5
	shake = move_toward(shake, 0.0, dt * 1.5)


func crash(strength: float) -> void:
	if _clock() < invincible_until:
		return
	invincible_until = _clock() + 3.0
	shake = strength
	_crash.volume_db = linear_to_db(strength)
	_crash.play()


## Kicked or rammed by another rider: thrown sideways and slowed, unless still invincible.
func knocked(push: Vector3) -> void:
	if _clock() < invincible_until:
		return
	crash(0.7)
	speed *= 0.35
	knock = push


static func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0


## Other riders: placed where Net.sample says they were a moment ago (smoothly blended).
func follow(pos: Vector3, yaw: float, reported_speed: float) -> void:
	position = pos
	rotation.y = yaw
	speed = reported_speed


func animate(dt: float) -> void:
	# Lean into turns like a real bike: tan(lean) = v * yaw rate / g.
	var omega := angle_difference(_last_yaw, rotation.y) / maxf(dt, 1e-3)
	_last_yaw = rotation.y
	_lean = lerpf(_lean, clampf(atan(speed * omega / 9.8), -0.8, 0.8), clampf(dt * 8.0, 0, 1))
	var swing := 0.0
	if _kick_t > 0:
		_kick_t = maxf(_kick_t - dt, 0.0)
		swing = sin((1.0 - _kick_t / KICK_TIME) * PI)  # out and back
		if _kick_t == 0:
			kick_side = 0.0
	_leg.visible = swing > 0.02
	_leg.rotation.x = -kick_side * 1.5 * swing  # leg hangs down; rotating about the bike's length swings the foot out
	_lean_node.rotation.x = -_lean - 0.2 * kick_side * swing  # lean away to throw the kick
	if model >= 0:  # roll the wheels with the ground speed
		var b: Dictionary = Catalog.BIKES[model]
		_front_angle = fmod(_front_angle + speed * dt / b.front[1], TAU)
		_rear_angle = fmod(_rear_angle + speed * dt / b.rear[1], TAU)
		_front.rotation.z = -_front_angle
		_rear.rotation.z = -_rear_angle
	var t := _clock()
	_lean_node.visible = t >= invincible_until or fmod(t, 0.25) < 0.15  # blink while invincible
	_sound(dt)


func _sound(dt: float) -> void:
	# Five-speed box: revs climb through each speed band, then drop at the shift.
	var frac := clampf(absf(speed) / TOP_SPEED, 0, 1)
	var bands := [0.0, 0.16, 0.34, 0.54, 0.76, 1.01]
	var gear := 0
	while gear < 4 and frac > bands[gear + 1]:
		gear += 1
	var in_gear: float = (frac - bands[gear]) / (bands[gear + 1] - bands[gear])
	if gear > _gear:
		_shift_cut = 0.14  # the throttle is closed for a moment on an upshift
	_gear = gear
	# Throttle: the rider's input for our own bike, guessed from acceleration for everyone else's.
	var accel := (speed - _last_speed) / maxf(dt, 1e-3)
	_last_speed = speed
	var on := throttle_in if local else (1.0 if accel > 0.5 or frac > 0.97 else 0.0)
	_on_throttle = lerpf(_on_throttle, on, clampf(dt * 8.0, 0, 1))
	var target := (0.8 * in_gear if gear == 0 else 0.4 + 0.6 * in_gear)
	if absf(speed) < 1.0:
		target = maxf(target, 0.55 * _on_throttle)  # revving on the grid
	_revs = lerpf(_revs, target, clampf(dt * (10.0 if target > _revs else 5.0), 0, 1))
	_shift_cut = maxf(_shift_cut - dt, 0.0)

	# Crossfade the two layers recorded nearest these revs; each is only pitched a little.
	var b: Dictionary = Catalog.BIKES[maxi(model, 0)]
	var rpms: Array = ENGINE_RPM[b.engine]
	var rpm := lerpf(rpms[0], rpms[3], _revs)
	var seg := 0
	while seg < 2 and rpm > rpms[seg + 1]:
		seg += 1
	var t := clampf((rpm - rpms[seg]) / (rpms[seg + 1] - rpms[seg]), 0, 1)
	var loud := 0.8 * (0.4 + 0.35 * _on_throttle + 0.1 * frac) * (0.5 if _shift_cut > 0 else 1.0)  # even, unhurried
	for j in _layers.size():
		var w := cos(t * PI / 2) if j == seg else (sin(t * PI / 2) if j == seg + 1 else 0.0)
		_layers[j].volume_db = linear_to_db(maxf(w * loud, 0.0001))
		_layers[j].pitch_scale = clampf(rpm / rpms[j] * b.pitch, 0.3, 3.0)
	# Lifting off at high revs: the exhaust crackles and pops.
	if on < 0.5 and _revs > 0.55 and randf() < dt * 1.2:
		_pop.pitch_scale = randf_range(0.8, 1.3)
		_pop.volume_db = randf_range(-18.0, -11.0)
		_pop.play()
	if local:
		_wind.volume_db = linear_to_db(maxf(0.9 * frac * frac, 0.0001))
