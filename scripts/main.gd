extends Node3D
## Builds the world, rides the local bike, shows everyone else's, and runs the chase camera.
## Test helpers after `--`: --solo --host --find --autojoin --autostart=S --laps=N --track=N --autoride --autokick --touch --bike=N --startat=M
## --name=X --shot=S --shotname=F (saves shots/F.png, default shot, in the project folder after S seconds, then quits).

var track := Track.new()
var bike := Bike.new()
var hud: Control = preload("res://scripts/hud.gd").new()
var camera := Camera3D.new()
var others := {}  # peer id -> Bike
var _seen := {}   # peer id -> where their bike is drawn this frame
var music := AudioStreamPlayer.new()

var _args := OS.get_cmdline_user_args()
var _autostart := -1.0
var _shot := -1.0
var _started := 0.0
var _kick_ready := 0.0
var _cam_yaw := 0.0  # the camera swings round after the bike instead of snapping with it


func _arg(key: String, fallback := "") -> String:
	for a in _args:
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return fallback


func _ready() -> void:
	track.id = Net.track_id
	add_child(track)
	Net.track = track
	bike.local = true
	add_child(bike)
	Net.bike_model = clampi(_arg("--bike", "0").to_int(), 0, Catalog.BIKES.size() - 1)
	bike.set_model(Net.bike_model)
	bike.place(track.grid_slot(0))
	camera.far = 6000.0
	camera.current = true
	add_child(camera)
	_snap_camera()
	var song: AudioStreamWAV = load("res://assets/sounds/S_Music.wav")
	Track._loop(song)
	music.stream = song
	music.volume_db = -60
	add_child(music)
	music.play()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud.bike = bike
	hud._touch_device = hud._touch_device or "--touch" in _args
	hud.track = track
	layer.add_child(hud)
	Net.entered_room.connect(func(): _switch_track(); bike.place(track.grid_slot(0)); _snap_camera())
	Net.got_knocked.connect(bike.knocked)
	Net.race_started.connect(func(): bike.place(track.grid_slot(maxi(Net.me().get("grid", 1) - 1, 0))); _snap_camera())

	if _arg("--name") != "":
		Net.player_name = _arg("--name")
	Net.laps = clampi(_arg("--laps", "3").to_int(), 1, Net.MAX_LAPS)
	Net.track_id = clampi(_arg("--track", "0").to_int(), 0, Track.TRACKS.size() - 1)
	_autostart = _arg("--autostart", "-1").to_float()
	_shot = _arg("--shot", "-1").to_float()
	if "--solo" in _args:
		Net.play_solo()
	elif "--host" in _args:
		Net.host()
	elif "--find" in _args or "--autojoin" in _args:
		Net.find_rooms()
	if _arg("--startat") != "":
		bike.place(track.point_at(_arg("--startat").to_float()))
		_snap_camera()


## Phones keep apps alive in the background (engine still running): leaving the game closes it for good.
func _notification(what: int) -> void:
	if OS.has_feature("mobile") and what == NOTIFICATION_APPLICATION_PAUSED:
		get_tree().quit()


func _process(dt: float) -> void:
	_started += dt
	if Engine.get_process_frames() % 600 == 0:  # fps in the logs (adb logcat on phones)
		print("fps ", Engine.get_frames_per_second())
	if _autostart >= 0 and _started >= _autostart and Net.is_host():
		_autostart = -1.0
		Net.start_race()
	if "--autojoin" in _args and Net.home and not Net.searching and not (multiplayer.multiplayer_peer is ENetMultiplayerPeer):  # test helper: keep looking until the host is up
		Net.find_rooms()
	if _shot >= 0 and _started >= _shot:
		_shot = -1.0
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(("res://shots/%s.png" if OS.has_feature("editor") else "user://%s.png") % _arg("--shotname", "shot")))  # packaged apps can't write into res://
		for id in Net.standings():
			var r: Dictionary = Net.riders[id]
			print("rider #%d %s lap %d progress %.0f finish %.1f best %.1f" % [r.number, r.name, r.lap, r.progress, r.finish, r.best])
		print("fps ", Engine.get_frames_per_second(), " shot saved; lap ", track.length, " m, city ends ", track.city_end, " m")
		get_tree().quit()

	if track.id != Net.track_id:
		_switch_track()
		bike.place(track.grid_slot(0))
		_snap_camera()

	# Calm music on the menus, faded out from the start lights until the race is over.
	var menus := Net.home or Net.phase == Net.Phase.LOBBY or Net.phase == Net.Phase.FINISHED
	music.volume_db = move_toward(music.volume_db, -11.0 if menus else -60.0, dt * (12.0 if menus else 30.0))

	# Local rider
	var throttle := 0.0
	var steer := 0.0
	if not Net.home:
		throttle = Input.get_axis("ui_down", "ui_up") + float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)) \
			+ Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) + hud.touch_throttle
		steer = Input.get_axis("ui_left", "ui_right") + float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)) \
			+ Input.get_joy_axis(0, JOY_AXIS_LEFT_X) * float(absf(Input.get_joy_axis(0, JOY_AXIS_LEFT_X)) > 0.15) + hud.touch_steer
		if "--autoride" in _args:
			var ahead := track.along(bike.position).x + 25.0
			var target: Vector3 = track.frame(ahead)[0]
			var to := (target - bike.position).normalized()
			steer = clampf(bike.global_basis.x.cross(to).y * -4.0, -1, 1)
			throttle = -0.7 if absf(steer) > 0.9 and bike.speed > 14.0 else 1.0  # brake when the bend is tighter than the bike can turn
	bike.set_model(Net.bike_model)
	bike.ride(dt, clampf(throttle, -1, 1), clampf(steer, -1, 1), track)
	bike.throttle_in = clampf(throttle, 0, 1)
	_brawl(dt, steer)
	bike.animate(dt)
	Net.report(bike.position, bike.rotation.y, bike.speed, bike.model, bike.kick_side)

	# Other riders
	for id in others.keys():
		if not Net.riders.has(id) or Net.home:
			others[id].queue_free()
			others.erase(id)
			_seen.erase(id)
	if not Net.home:
		for id in Net.riders:
			if id == Net.my_id():
				continue
			var r: Dictionary = Net.riders[id]
			if not others.has(id):
				var b := Bike.new()
				add_child(b)
				b.position = r.pos
				others[id] = b
			var other: Bike = others[id]
			other.set_model(r.model)
			var seen: Array = Net.sample(id, dt)
			_seen[id] = seen[0]
			other.follow(seen[0], seen[1], seen[2])
			other.remote_kick(r.get("kick", 0.0))
			other.animate(dt)

	_follow_camera(dt)


## Smash into riders side by side (the slower one goes flying) and kick the nearest one with SPACE.
func _brawl(dt: float, steer: float) -> void:
	_kick_ready -= dt
	var want_kick: bool = (Input.is_key_pressed(KEY_SPACE) or Input.is_joy_button_pressed(0, JOY_BUTTON_X) or hud.touch_kick or "--autokick" in _args) and not Net.home and Net.can_ride()
	hud.touch_kick = false
	var fwd := bike.global_basis.x
	var right := fwd.cross(Vector3.UP)
	var target := 0
	var target_side := 0.0
	var best := 2.6  # kick reach in metres
	for id in Net.riders:
		if id == Net.my_id():
			continue
		var r: Dictionary = Net.riders[id]
		var rel: Vector3 = (_seen.get(id, r.pos) as Vector3) - bike.position  # hit what you see
		var ahead := rel.dot(fwd)
		var side := rel.dot(right)
		if absf(ahead) < 1.6 and absf(side) < 0.9:  # bikes touching: shove apart, the slower rider is the one hit
			bike.position -= right * signf(side) * (0.9 - absf(side))
			if r.speed > bike.speed + 1.5:
				bike.knocked(-right * signf(side) * 6.0)
		if absf(ahead) < 1.8 and absf(side) < best:
			best = absf(side)
			target = id
			target_side = signf(side)
	if want_kick and _kick_ready <= 0:
		_kick_ready = 0.8
		bike.kick(target_side if target else (signf(steer) if steer != 0 else 1.0))  # always shown, even with nobody in reach
		if target:
			print("kick ", target)
			Net.kick(target, right * target_side * 8.0)


## Build the chosen track in place of the current one (the host picks it in the lobby).
func _switch_track() -> void:
	if track.id == Net.track_id:
		return
	track.queue_free()
	track = Track.new()
	track.id = Net.track_id
	add_child(track)
	Net.track = track
	hud.track = track


func _camera_target() -> Transform3D:
	var fwd := Basis(Vector3.UP, _cam_yaw).x
	var eye := bike.position - fwd * 3.4 + Vector3.UP * 2.3  # close to the bike, but high enough to see traffic over the rider
	return Transform3D(Basis(), eye).looking_at(bike.position + fwd * 9.0 + Vector3.UP * 0.2)  # aim down the road: bike sits low in the frame


func _snap_camera() -> void:
	_cam_yaw = bike.rotation.y
	camera.transform = _camera_target()


func _follow_camera(dt: float) -> void:
	_cam_yaw = lerp_angle(_cam_yaw, bike.rotation.y, clampf(dt * 4.0, 0, 1))
	var goal := _camera_target()
	var k := clampf(dt * 22.0, 0, 1)  # tight follow: the bike stays big on screen at speed
	camera.transform = camera.transform.interpolate_with(goal, k)
	camera.position.y = lerpf(camera.position.y, goal.origin.y, k)
	if bike.shake > 0:
		camera.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * bike.shake * 0.25
	camera.fov = 66.0 + 8.0 * clampf(absf(bike.speed) / Bike.TOP_SPEED, 0, 1)
