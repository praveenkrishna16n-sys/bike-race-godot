class_name Bike
extends Node3D
## Arcade motorcycle with its rider. The local rider's bike runs the physics here; other riders' bikes
## glide to the positions their owners report. Models face +X with the ground at y = 0.

const TOP_SPEED := 30.56  # m/s, 110 km/h
const SOFT_HIT := 13.9  # m/s (50 km/h): hitting a car slower than this only bumps, faster crashes
const GRIP := 4.5  # m/s^2 of sideways grip: tightest turn radius = speed^2 / GRIP (about 210 m at top speed)

var local := false
var model := -1
var top_speed := TOP_SPEED  # this bike's own top speed, pull and grip (see Catalog stats)
var pull := 3.6
var grip := GRIP
var speed := 0.0
var shake := 0.0
var invincible_until := 0.0  # after a crash: rides through traffic and can't crash again for 3 s
var knock := Vector3.ZERO      # sideways shove from a kick or a smash, fades out
var kick_side := 0.0           # -1/+1 while a kick is out (sent to the other riders), else 0
var look := 0.0                # -1..1: which way the rider is looking (towards the nearest rider), set each frame
var throttle_in := 0.0         # our own rider's throttle, for the engine sound

## Rev of each recorded layer, per engine (tools/make_engine_sounds.py); every bike has its own engine.
const ENGINE_RPM := {"V4": [1800, 5000, 9000, 13500], "Four": [1700, 4600, 8200, 12500], "Triple": [1500, 4200, 7400, 10800],
	"Single": [1900, 4800, 7800, 10500], "Thumper": [1300, 3400, 6000, 9000], "Classic": [1200, 3200, 5600, 8600]}
const KICK_TIME := 0.55  # wind-up, snap out, pull back
const STRIKE := Vector3(-0.08, 0.76, 1.02)  # where the boot lands, from the middle of the bike
const SOLE := 0.14  # from ankle to sole

var _lean := 0.0
var _steer := 0.0  # the handlebar: follows the input over a fraction of a second, not instantly
var _last_yaw := 0.0
var _front_angle := 0.0
var _rear_angle := 0.0
var revs := 0.25
var _on_throttle := 0.0
var _last_speed := 0.0
var _lean_node := Node3D.new()
var _body := Node3D.new()
var _front := Node3D.new()
var _rear := Node3D.new()
var _layers: Array[AudioStreamPlayer3D] = []
var _engine_set := ""
var gear := 0
var _shift_cut := 0.0
var _pop := AudioStreamPlayer3D.new()
var _kick_t := 0.0
var _remote_kick := 0.0
var _head: Node3D            # turns at the neck; carries the helmet
var _head_basis := Basis()
var _suit: Array[ShaderMaterial] = []  # the rider's leathers, and the paint of their helmet: both in their own colour
var _paint := StandardMaterial3D.new()
var _number := -1
var _look := 0.0
var _headlight := SpotLight3D.new()  # on at night
var _lamp := MeshInstance3D.new()    # the glare of the headlight and of the tail light, which flares under braking
var _tail := MeshInstance3D.new()
var _braking := 0.0
var _speed_was := 0.0
var _sparks := CPUParticles3D.new()  # scraping a railing
var _smoke := CPUParticles3D.new()   # hard braking at speed
var _haze := StandardMaterial3D.new()
var silent := false  # the ghost: no engine, pops or headlight
var draft := 0.0  # 0..1: tucked in behind another rider (slipstream), set by main each frame
var _foot := Node3D.new()   # the boot's striking point
var _wind := AudioStreamPlayer.new()
var _crash := AudioStreamPlayer3D.new()


func _ready() -> void:
	var shade := MeshInstance3D.new()
	shade.mesh = Track.model("BikeShade", {"Shade": Track._shader("shade")})
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.visible = not silent
	add_child(shade)
	add_child(_lean_node)
	for n in [_body, _front, _rear, _lamp, _tail]:
		_lean_node.add_child(n)
	for part: Array in [[_lamp, "BikeLamp"], [_tail, "BikeTail"]]:
		part[0].mesh = load("res://assets/world/SM_%s.res" % part[1])
		part[0].material_override = Track._shader("glare")
		part[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part[0].visible = not silent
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
	_lean_node.add_child(_foot)
	_headlight.position = Vector3(0.85, 0.95, 0)
	_headlight.rotation_degrees = Vector3(-7, -90, 0)  # spotlights shine down -Z; turn it to the bike's +X, dipped onto the road
	_headlight.spot_range = 70.0
	_headlight.spot_attenuation = 0.6  # reaches down the road rather than flooding the ground in front of the wheel
	_headlight.spot_angle = 34.0
	_headlight.spot_angle_attenuation = 1.8
	_headlight.light_energy = 9.0
	_headlight.light_specular = 0.3  # a guard rail right beside it would burn white
	_headlight.light_color = Color(1, 0.95, 0.85)
	_headlight.visible = false
	add_child(_headlight)
	_setup_particles()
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


func tune(i: int) -> void:
	var st := Catalog.stats(i)
	top_speed = st.top / 3.6
	pull = 3.6 * st.torque
	grip = GRIP * st.handling


func set_model(i: int) -> void:
	i = clampi(i, 0, Catalog.BIKES.size() - 1)
	if i == model:
		return
	model = i
	tune(i)
	for holder in [_body, _front, _rear]:
		for c in holder.get_children():
			c.queue_free()
	_body.add_child(Catalog.scene("Bike", i).instantiate())
	var rider: Node3D = Catalog.scene("Rider", i).instantiate()
	_body.add_child(rider)
	_head = rider.find_child("Head", true, false)
	_head_basis = _head.basis
	_dress(rider, i)
	_front.add_child(Catalog.scene("Bike", i, "_WheelF").instantiate())
	_rear.add_child(Catalog.scene("Bike", i, "_WheelR").instantiate())
	for holder in [_body, _front, _rear]:
		for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shadow := MeshInstance3D.new()  # a far simpler copy casts the shadow
	shadow.mesh = load("res://assets/world/SM_Shadow_%s.res" % Catalog.BIKES[i].id)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_body.add_child(shadow)
	var b: Dictionary = Catalog.BIKES[i]
	_lamp.position = b.lamp
	_tail.position = b.tail
	_front.position = Vector3(b.front[0], b.front[1], 0)
	_rear.position = Vector3(b.rear[0], b.rear[1], 0)
	if b.engine != _engine_set:  # this bike's own engine recordings
		_engine_set = b.engine
		for j in 4:
			_layers[j].stream = _looped("S_%s%d" % [b.engine, j])
			if not silent:
				_layers[j].play()


## Racing leathers and a full-face helmet for the rider model (a man in a jacket, jeans and trainers).
func _dress(rider: Node3D, i: int) -> void:
	_suit.clear()
	var digits := Track._tex("Digits")
	for mi: MeshInstance3D in rider.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
			var part := ["lambert19", "lambert18", "lambert15", "lambert21"].find(m.resource_name)  # jacket, trousers, skin, shoes
			if part >= 0:
				var leather := Track._shader("suit", {"cloth": m.albedo_texture, "creases": m.normal_texture, "digits": digits, "part": part, "neck": Catalog.JOINTS[i][0], "hips": Catalog.JOINTS[i][1]})
				mi.set_surface_override_material(s, leather)
				_suit.append(leather)
	var plain := {"Prop": Track._shader("prop", {"noise": Track._tex("Noise")})}
	var collar := MeshInstance3D.new()  # stays with the shoulders when the head turns
	collar.mesh = Track.model("Collar", plain)
	collar.position = _head.position
	_head.get_parent().add_child(collar)
	var helmet := MeshInstance3D.new()
	helmet.mesh = Track.model("Helmet", plain)
	for s in helmet.mesh.get_surface_count():
		if helmet.mesh.call("surface_get_name", s) == "Paint":
			helmet.set_surface_override_material(s, _paint)
	_head.add_child(helmet)
	_number = -1


## Put the rider in the colour and number of their entry.
func wear(number: int) -> void:
	if number == _number:
		return
	_number = number
	_paint.albedo_color = Catalog.color(number)
	_paint.roughness = 0.22
	_paint.metallic = 0.1
	for m in _suit:
		m.set_shader_parameter("colour", Catalog.color(number))
		m.set_shader_parameter("number", number)


## Sparks off railings and tyre smoke: cheap CPU particles, so they work in phone browsers too.
func _setup_particles() -> void:
	var streak := BoxMesh.new()
	streak.size = Vector3(0.009, 0.24, 0.009)
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hot.vertex_color_use_as_albedo = true
	hot.albedo_color = Color(2.0, 1.6, 1.0)  # past white: it blooms
	streak.material = hot
	_sparks.mesh = streak
	_sparks.particle_flag_align_y = true  # each one points the way it flies
	_sparks.amount = 48
	_sparks.lifetime = 0.45
	_sparks.emitting = false
	_sparks.direction = Vector3(-1, 0.6, 0)
	_sparks.spread = 35.0
	_sparks.initial_velocity_min = 3.0
	_sparks.initial_velocity_max = 10.0
	_sparks.scale_amount_min = 0.4
	_sparks.scale_amount_max = 1.2
	_sparks.gravity = Vector3(0, -12, 0)
	_sparks.color_ramp = _ramp(Color(1, 0.85, 0.5), Color(1, 0.2, 0.03, 0.0))
	add_child(_sparks)
	var puff := QuadMesh.new()
	puff.center_offset = Vector3(0, 0.42, 0)  # standing on the road, not cut in half by it
	var soft := GradientTexture2D.new()
	soft.gradient = _ramp(Color.WHITE, Color(1, 1, 1, 0))
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	_haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_haze.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_haze.billboard_keep_scale = true
	_haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_haze.vertex_color_use_as_albedo = true
	_haze.albedo_texture = soft
	puff.material = _haze
	_smoke.mesh = puff
	_smoke.amount = 60
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_smoke.emission_sphere_radius = 0.15
	_smoke.lifetime = 1.1
	_smoke.emitting = false
	_smoke.local_coords = false  # the smoke stays where it was made as the bike rides away
	_smoke.direction = Vector3(0, 1, 0)
	_smoke.initial_velocity_min = 0.4
	_smoke.initial_velocity_max = 1.2
	_smoke.gravity = Vector3(0, 0.5, 0)
	_smoke.scale_amount_min = 1.2
	_smoke.scale_amount_max = 2.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1))
	_smoke.scale_amount_curve = grow
	_smoke.color_ramp = _ramp(Color(0.86, 0.86, 0.87, 0.4), Color(0.86, 0.86, 0.87, 0.0))
	_smoke.position = Vector3(-0.7, 0.15, 0)
	add_child(_smoke)


static func _ramp(from: Color, to: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	return g


## Bend the rider's leg on the kicking side until the ankle is at a point (all in the bike's space). bent: 0 with the knee
## where it is while riding, 1 with it raised. The suit's shader moves the leg.
func _swing(joints: Array, ankle: Vector3, bent: float) -> void:
	var hip: Vector3 = joints[2]
	var upper: Vector3 = joints[3] - hip
	var lower: Vector3 = joints[4] - joints[3]
	var a := upper.length()
	var b := lower.length()
	var way := (ankle - hip).normalized()
	var far := minf(hip.distance_to(ankle), (a + b) * 0.998)
	var along := (a * a - b * b + far * far) / (2.0 * far)
	var knee := hip + way * along + upper.lerp(Vector3(0.6, 1, 0), bent).slide(way).normalized() * sqrt(maxf(a * a - along * along, 0.0))
	var thigh := knee - hip
	var shin := hip + way * far - knee
	var hinge := upper.cross(lower).normalized()
	var turned := thigh.cross(shin).normalized()
	var carry := func(old: Vector3, new: Vector3, from: Vector3, to: Vector3) -> Transform3D:
		var was := Basis(old.normalized(), hinge.cross(old.normalized()), hinge)
		var turn := Basis(new.normalized(), turned.cross(new.normalized()), turned) * was.transposed()
		return Transform3D(turn, to - turn * from)
	for m in _suit:
		m.set_shader_parameter("thigh", carry.call(upper, thigh, hip, hip))
		m.set_shader_parameter("shin", carry.call(lower, shin, joints[3], knee))


## True during the strike, when the leg is out and the boot can land.
func striking() -> bool:
	var k := 1.0 - _kick_t / KICK_TIME
	return _kick_t > 0 and k > 0.32 and k < 0.62


func foot_position() -> Vector3:
	return _foot.global_position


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
	var max_speed := top_speed * 0.45 if absf(at.y) > Track.HALF + 1.0 else top_speed  # off the tarmac bleeds speed
	if throttle > 0:
		var x := clampf(speed / (top_speed * (1.03 + 0.07 * draft)), 0, 1)  # a slipstream lifts the top speed a little
		speed += pull * (1.0 + 0.35 * draft) * throttle * dt * (1.0 - x * x)  # a 150cc commuter: 0-60 in ~5 s, 0-100 in ~12 s, 110 after ~18 s

	elif throttle < 0:
		speed += (9.0 if speed > 0 else 4.0) * throttle * dt
	else:
		speed -= signf(speed) * minf(absf(speed), 3.5 * dt)
	speed = minf(speed, top_speed * (1.0 + 0.07 * draft)) if throttle >= 0 else speed
	if speed > max_speed:
		speed = maxf(max_speed, speed - 25.0 * dt)
	speed = maxf(speed, -6.0)
	var frac_now := clampf(absf(speed) / top_speed, 0, 1)
	_steer = move_toward(_steer, steer, dt * (2.2 * (1.0 - 0.6 * frac_now) if absf(steer) > absf(_steer) else 3.5))  # slower to tip in at speed
	# Turning is limited by grip, like a real bike: the faster you go, the wider your tightest turn (brake for corners).
	var yaw_rate := _steer * minf(deg_to_rad(55.0), grip / maxf(absf(speed), 0.1)) * clampf(absf(speed) / 4.0, 0, 1) * (-1.0 if speed < 0 else 1.0)
	rotation.y -= yaw_rate * dt  # steering right turns towards +Z
	var fwd := global_basis.x
	position += fwd * speed * dt + knock * dt
	knock = knock.move_toward(Vector3.ZERO, 14.0 * dt)

	# Barriers: railings in town, guard rails outside.
	var scraping := false
	at = track.along(position)
	position.y = move_toward(position.y, Track.KERB if absf(at.y) > Track.HALF and at.x < track.city_end else 0.0, dt * 2.0)  # up the kerb
	var wall := track.wall_at(at.x)
	if absf(at.y) > wall:
		var out: Vector3 = track.frame(at.x)[2] * signf(at.y)
		position -= out * (absf(at.y) - wall)
		if absf(fwd.dot(out)) > 0.5:  # head-on: crash
			crash(clampf(absf(speed) / 15.0, 0.3, 1.0))
			speed *= -0.2
		else:  # glancing: scrape along it, sparks flying
			speed *= 0.92
			scraping = absf(speed) > 6.0
			_sparks.position = Vector3(0, 0.3, 0.35 * signf(at.y))
	if _clock() >= invincible_until:
		var hit := track.traffic_push(position)
		var push: Vector3 = hit[0]
		var closing: float = (fwd * speed - (hit[2] as Vector3)).length()  # how fast we meet the car
		if push != Vector3.ZERO and hit[1]:  # a car caught us from behind: shoved clear, no crash
			position += push * 0.3
		elif push != Vector3.ZERO and closing < SOFT_HIT:  # a slow knock: bounce off and slow down, no crash
			position += push * 0.4
			speed *= 0.5
			bump(clampf(closing / SOFT_HIT, 0.3, 1.0))
		elif push != Vector3.ZERO:
			crash(clampf(absf(speed) / 15.0, 0.3, 1.0))
			speed *= 0.15
			position += push * 1.5
	shake = move_toward(shake, 0.0, dt * 1.5)
	_sparks.emitting = scraping
	_smoke.emitting = throttle < -0.5 and speed > 12.0  # hard on the brakes at speed: the rear tyre smokes


func crash(strength: float) -> void:
	if _clock() < invincible_until:
		return
	invincible_until = _clock() + 3.0
	shake = strength
	_crash.volume_db = linear_to_db(strength)
	_crash.play()


## Touched another bike: a jolt and a soft thump, no crash.
func bump(strength: float) -> void:
	shake = maxf(shake, 0.12 * strength)
	_crash.volume_db = linear_to_db(0.25 * strength)
	_crash.play()


## Kicked by another rider: thrown sideways and slowed, unless still invincible.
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
	# Kick: chamber (knee up, boot tucked in), snap (leg straightens out to the side), recover (back to the peg).
	var body := 0.0
	if _kick_t > 0:
		_kick_t = maxf(_kick_t - dt, 0.0)
		var k := 1.0 - _kick_t / KICK_TIME
		var joints: Array = Catalog.JOINTS[model].map(func(j: Vector3) -> Vector3: return j * Vector3(1, 1, kick_side))
		var hip: Vector3 = joints[2]
		var ankle: Vector3 = joints[4]
		var tucked := hip + Vector3(0.3, -0.12, 0.2 * kick_side)
		var strike := STRIKE * Vector3(1, 1, kick_side)
		var out := strike - (strike - hip).normalized() * SOLE
		var bent := 1.0
		if k < 0.3:
			bent = smoothstep(0.0, 0.3, k)
			ankle = ankle.lerp(tucked, bent)
			body = 0.1 * bent  # gather towards the target
		elif k < 0.6:
			var c := smoothstep(0.3, 0.45, k)
			ankle = tucked.lerp(out, c)
			body = lerpf(0.1, -0.25, c)  # throw the body away to drive the leg out
		else:
			bent = 1.0 - smoothstep(0.6, 1.0, k)
			ankle = ankle.lerp(out, bent)
			body = -0.25 * bent
		_foot.position = ankle + (ankle - hip).normalized() * SOLE
		_swing(joints, ankle, bent)
		if _kick_t == 0:
			kick_side = 0.0
		for m in _suit:
			m.set_shader_parameter("kick", kick_side)
	_lean_node.rotation.x = -_lean + kick_side * body
	if model >= 0:  # roll the wheels with the ground speed
		var b: Dictionary = Catalog.BIKES[model]
		_front_angle = fmod(_front_angle + speed * dt / b.front[1], TAU)
		_rear_angle = fmod(_rear_angle + speed * dt / b.rear[1], TAU)
		_front.rotation.z = -_front_angle
		_rear.rotation.z = -_rear_angle
	var t := _clock()
	_headlight.visible = Net.tod == 2 and not silent
	_braking = move_toward(_braking, float(_speed_was - speed > 4.5 * dt and speed > 1.0), dt * 7.0)  # harder than rolling to a stop
	_speed_was = speed
	(_lamp.material_override as ShaderMaterial).set_shader_parameter("power", [0.0, 0.6, 1.0][Net.tod])
	(_tail.material_override as ShaderMaterial).set_shader_parameter("power", [0.12, 0.45, 0.5][Net.tod] + 1.0 * _braking)
	_haze.albedo_color = [Color.WHITE, Color(0.8, 0.66, 0.58), Color(0.2, 0.22, 0.28)][Net.tod]
	_look = lerpf(_look, look, clampf(dt * 6.0, 0, 1))
	if _head:  # turn the head towards the other rider (positive yaw turns the face left)
		_head.basis = Basis(Vector3.UP, -_look * 1.2) * _head_basis  # up to ~70 degrees: a clear look over the shoulder
	_lean_node.visible = t >= invincible_until or fmod(t, 0.25) < 0.15  # blink while invincible
	_sound(dt)


func _sound(dt: float) -> void:
	if silent:
		return
	# Five-speed box: revs climb through each speed band, then drop at the shift.
	var frac := clampf(absf(speed) / TOP_SPEED, 0, 1)
	var bands := [0.0, 0.16, 0.34, 0.54, 0.76, 1.01]
	var g := 0
	while g < 4 and frac > bands[g + 1]:
		g += 1
	var in_gear: float = (frac - bands[g]) / (bands[g + 1] - bands[g])
	if g > gear:
		_shift_cut = 0.14  # the throttle is closed for a moment on an upshift
	gear = g
	# Throttle: the rider's input for our own bike, guessed from acceleration for everyone else's.
	var accel := (speed - _last_speed) / maxf(dt, 1e-3)
	_last_speed = speed
	var on := throttle_in if local else (1.0 if accel > 0.5 or frac > 0.97 else 0.0)
	_on_throttle = lerpf(_on_throttle, on, clampf(dt * 8.0, 0, 1))
	var target := (0.8 * in_gear if g == 0 else 0.4 + 0.6 * in_gear)
	if absf(speed) < 1.0:
		target = maxf(target, 0.55 * _on_throttle)  # revving on the grid
	revs = lerpf(revs, target, clampf(dt * (10.0 if target > revs else 5.0), 0, 1))
	_shift_cut = maxf(_shift_cut - dt, 0.0)

	# Crossfade the two layers recorded nearest these revs; each is only pitched a little.
	var b: Dictionary = Catalog.BIKES[maxi(model, 0)]
	var rpms: Array = ENGINE_RPM[b.engine]
	var rpm := lerpf(rpms[0], rpms[3], revs)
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
	if on < 0.5 and revs > 0.55 and randf() < dt * 1.2:
		_pop.pitch_scale = randf_range(0.8, 1.3)
		_pop.volume_db = randf_range(-18.0, -11.0)
		_pop.play()
	if local:
		_wind.volume_db = linear_to_db(maxf(0.9 * frac * frac, 0.0001))
