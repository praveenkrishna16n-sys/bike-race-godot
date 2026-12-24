extends Node3D
## Builds the world, rides the local bike, shows everyone else's, and runs the chase camera.
## Test helpers after `--`: --solo --host --find --autojoin --autostart=S --laps=N --track=N --autoride --autokick --touch --hostonline --joinonline --server=URL --bike=N --startat=M --screen=S --time=N
## --cam=F,U,R (camera F m ahead, U m above and R m right of the bike, looking at it) --nohud
## --name=X --shot=S --shotname=F (saves shots/F.png, default shot, in the project folder after S seconds, then quits).

var track := Track.new()
var bike := Bike.new()
var hud: Control = preload("res://scripts/hud.gd").new()
var camera := Camera3D.new()
var others := {}  # peer id -> Bike
var _seen := {}   # peer id -> where their bike is drawn this frame
var music := AudioStreamPlayer.new()
var score := Score.new()
var ghost := Ghost.new()

var _args := OS.get_cmdline_user_args()
var _cam := _arg("--cam").split_floats(",", false)
var _autostart := -1.0
var _shot := -1.0
var _started := 0.0
var _kick_ready := 0.0
var _kick_landed := false
var _lobby_slot := -1
var _contact := {}  # riders we are touching right now (the bump happens once, on first contact)
var _seen_yaw := {}
const BIKE_LENGTH := 2.0  # centre-to-centre distance at which two bikes touch, nose to tail
const BIKE_WIDTH := 0.85  # ...and side by side
const LOOK_RANGE := 12.0  # riders look at (and kick towards) the nearest rider within this distance
var _finish_cam_until := 0.0  # real time: the trackside camera at the line until then
var _finish_cam := Vector3.ZERO
var _finish_seen := false
var _cam_yaw := 0.0  # the camera swings round after the bike instead of snapping with it


func _arg(key: String, fallback := "") -> String:
	for a in _args:
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return fallback


func _ready() -> void:
	Net.track_id = clampi(_arg("--track", "0").to_int(), 0, Track.TRACKS.size() - 1)
	track.id = Net.track_id
	add_child(track)
	Net.track = track
	bike.local = true
	add_child(bike)
	Net.bike_model = clampi(_arg("--bike", str(Profile.rider("bike", 0))).to_int(), 0, Catalog.BIKES.size() - 1)
	if Profile.rider("name", "") == "":  # first launch: keep the random name from now on
		Profile.set_rider("name", Net.player_name)
	Net.player_name = Profile.rider("name", Net.player_name)
	bike.set_model(Net.bike_model)
	bike.place(track.grid_slot(0))
	camera.far = 6000.0
	camera.current = true
	add_child(camera)
	_snap_camera()
	if OS.has_feature("web") and hud._touch_device:  # phone browsers draw at up to 3x density: render 3D at 75%, UI stays sharp
		get_viewport().scaling_3d_scale = 0.75
	if OS.has_feature("web"):  # phone browsers: the first tap goes full screen and locks landscape (Android Chrome allows it)
		JavaScriptBridge.eval("""if (matchMedia('(pointer: coarse)').matches) {
			const go = () => { const el = document.documentElement;
				(el.requestFullscreen ? el.requestFullscreen({navigationUI: 'hide'}) : Promise.resolve())
					.then(() => screen.orientation && screen.orientation.lock && screen.orientation.lock('landscape')).catch(() => {}); };
			document.addEventListener('pointerup', go, {once: true}); }""")
	var song: AudioStreamWAV = load("res://assets/sounds/S_Music.wav")
	Track._loop(song)
	music.stream = song
	music.volume_db = -60
	add_child(music)
	music.play()
	var layer := CanvasLayer.new()
	add_child(layer)
	add_child(score)
	add_child(ghost)
	hud.score = score
	hud.bike = bike
	hud._touch_device = hud._touch_device or "--touch" in _args
	hud.track = track
	layer.add_child(hud)
	Net.entered_room.connect(func(): _switch_track(); bike.place(track.grid_slot(0)); _snap_camera())
	Net.got_knocked.connect(bike.knocked)
	Net.race_started.connect(score.reset)
	Net.race_started.connect(func(): _finish_seen = false)
	Net.race_started.connect(func(): bike.place(track.grid_slot(maxi(Net.me().get("grid", 1) - 1, 0)) if _arg("--startat") == "" else track.point_at(_arg("--startat").to_float())); _snap_camera())

	if _arg("--name") != "":
		Net.player_name = _arg("--name")
	Net.laps = clampi(_arg("--laps", "3").to_int(), 1, Net.MAX_LAPS)
	Net.tod = clampi(_arg("--time", "0").to_int(), 0, Track.TIMES.size() - 1)
	_autostart = _arg("--autostart", "-1").to_float()
	_shot = _arg("--shot", "-1").to_float()
	hud.screen = _arg("--screen", hud.screen)  # test helper: open a menu screen
	hud.visible = not "--nohud" in _args
	if "--solo" in _args:
		Net.play_solo()
	elif "--host" in _args:
		Net.host()
	elif "--find" in _args or "--autojoin" in _args:
		Net.find_rooms()
	elif "--hostonline" in _args:
		Net.host_online()
	elif "--joinonline" in _args:
		Net.find_online()
	if _arg("--startat") != "":
		bike.place(track.point_at(_arg("--startat").to_float()))
		_snap_camera()


## Phones keep apps alive in the background (engine still running). Leaving from the menu or a solo race closes
## the game for good; in a Wi-Fi room it keeps running silently, so switching apps doesn't end the race for all.
func _notification(what: int) -> void:
	if not OS.has_feature("mobile"):
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if Net.home or Net.solo:
			get_tree().quit()
		else:
			AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		AudioServer.set_bus_mute(0, false)


func _process(dt: float) -> void:
	_started += dt
	if Engine.get_process_frames() % 600 == 0:  # fps in the logs (adb logcat on phones)
		print("fps ", Engine.get_frames_per_second())
	if _autostart >= 0 and _started >= _autostart and Net.is_host():
		_autostart = -1.0
		Net.start_race()
	if "--autojoin" in _args and Net.home and not Net.searching and not (multiplayer.multiplayer_peer is WebSocketMultiplayerPeer):  # test helper: keep looking until the host is up
		Net.find_rooms()
	if "--joinonline" in _args and Net.home and not Net.searching_online and not (multiplayer.multiplayer_peer is RelayPeer):
		if Net.online_rooms.is_empty():
			Net.find_online()  # test helper: keep looking until the host's room is listed
		else:
			Net.join_online(str(Net.online_rooms[0].code))
	if _shot >= 0 and _started >= _shot:
		_shot = -1.0
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(("res://shots/%s.png" if OS.has_feature("editor") else "user://%s.png") % _arg("--shotname", "shot")))  # packaged apps can't write into res://
		for id in Net.standings():
			var r: Dictionary = Net.riders[id]
			print("rider #%d %s lap %d progress %.0f finish %.1f best %.1f" % [r.number, r.name, r.lap, r.progress, r.finish, r.best])
		print("fps ", Engine.get_frames_per_second(), " shot saved; lap ", track.length, " m, city ends ", track.city_end, " m; points ", score.points, " combo ", score.combo, "; triangles ", get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), " + shadows ", get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), "; draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		get_tree().quit()

	if track.tod != Net.tod:
		track.set_time(Net.tod)
	if track.id != Net.track_id:
		_switch_track()
		bike.place(track.grid_slot(0))
		_snap_camera()

	# Lobby: everyone waits on the grid in race-number order (the real grid is drawn when the race starts).
	if not Net.home and Net.phase == Net.Phase.LOBBY and Net.riders.has(Net.my_id()):
		var ids := Net.riders.keys()
		ids.sort_custom(func(x, y): return Net.riders[x].number < Net.riders[y].number)
		var slot := ids.find(Net.my_id())
		if slot != _lobby_slot:
			_lobby_slot = slot
			bike.place(track.grid_slot(slot))
			_snap_camera()
	else:
		_lobby_slot = -1

	# Calm music on the menus, faded out from the start lights until the race is over.
	var menus := Net.home or Net.phase == Net.Phase.LOBBY or Net.phase == Net.Phase.FINISHED
	music.volume_db = move_toward(music.volume_db, -13.0 if menus else -60.0, dt * (12.0 if menus else 30.0))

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
	score.update(bike, track)
	_finish_moment()
	ghost.update(dt, bike)
	bike.wear(Net.me().get("number", Net.NUMBERS[0]))
	bike.animate(dt)
	Net.report(bike.position, bike.rotation.y, bike.speed, bike.model, bike.kick_side)

	# Other riders
	for id in others.keys():
		if not Net.riders.has(id) or Net.home:
			others[id].queue_free()
			others.erase(id)
			_seen.erase(id)
			_seen_yaw.erase(id)
			_contact.erase(id)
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
			other.wear(r.number)
			var seen: Array = Net.sample(id, dt)
			_seen[id] = seen[0]
			_seen_yaw[id] = seen[1]
			other.follow(seen[0], seen[1], seen[2])
			other.remote_kick(r.get("kick", 0.0))
			other.look = _look_towards(other, id)
			other.animate(dt)

	_follow_camera(dt)


## -1..1: which side (and how keenly) bike b looks, towards the nearest other bike within LOOK_RANGE.
func _look_towards(b: Bike, self_id: int) -> float:
	var best := LOOK_RANGE
	var side := 0.0
	var right := b.global_basis.x.cross(Vector3.UP)
	var spots := [bike.position]
	for id in _seen:
		if id != self_id:
			spots.append(_seen[id])
	for p: Vector3 in spots:
		var rel := p - b.position
		rel.y = 0
		if rel.length() > 0.1 and rel.length() < best:
			best = rel.length()
			side = signf(rel.dot(right)) * clampf(1.5 - best / LOOK_RANGE, 0, 1)
	return side


## Bikes touching bump instead of crashing: nose-to-tail the bike behind loses most speed and the one in front a
## little; side by side both lose the same. Kicks aim at the nearest rider's side and only land if the boot
## actually reaches their bike. Each game handles its own bike; the other rider's game does the mirror image.
func _brawl(dt: float, steer: float) -> void:
	_kick_ready -= dt
	var want_kick: bool = (Input.is_key_pressed(KEY_SPACE) or Input.is_joy_button_pressed(0, JOY_BUTTON_X) or hud.touch_kick or "--autokick" in _args) and not Net.home and Net.can_ride()
	hud.touch_kick = false
	var fwd := bike.global_basis.x
	var right := fwd.cross(Vector3.UP)
	var nearest := 0
	var nearest_d := LOOK_RANGE
	var drafting := false
	for id in Net.riders:
		if id == Net.my_id() or not _seen.has(id):
			continue
		var r: Dictionary = Net.riders[id]
		var rel: Vector3 = (_seen[id] as Vector3) - bike.position  # what you see is what you hit
		rel.y = 0
		var ahead := rel.dot(fwd)
		var side := rel.dot(right)
		if rel.length() < nearest_d:
			nearest_d = rel.length()
			nearest = id
		drafting = drafting or (ahead > 3.0 and ahead < 18.0 and absf(side) < 1.4)  # tucked in behind them: slipstream
		var touching := absf(ahead) < BIKE_LENGTH and absf(side) < BIKE_WIDTH
		if touching and not _contact.has(id):  # the moment of impact
			if absf(ahead) > BIKE_LENGTH * 0.65:
				bike.speed *= 0.55 if ahead > 0 else 0.88  # ran into them / they ran into us
			else:
				bike.speed *= 0.8
			bike.bump(clampf(absf(bike.speed - r.speed) / 6.0, 0.4, 1.0))
		if touching:  # keep the bikes apart: behind backs off, side by side both step aside
			_contact[id] = true
			if absf(ahead) > BIKE_LENGTH * 0.65:
				if ahead > 0:
					bike.position -= fwd * (BIKE_LENGTH - ahead)
			else:
				bike.position -= right * signf(side) * (BIKE_WIDTH - absf(side)) * 0.5
		else:
			_contact.erase(id)
	bike.draft = move_toward(bike.draft, 1.0 if drafting and Net.can_ride() else 0.0, dt * 1.5)
	var look_side := 0.0
	if nearest:
		look_side = signf(((_seen[nearest] as Vector3) - bike.position).dot(right)) * clampf(1.5 - nearest_d / LOOK_RANGE, 0, 1)
	bike.look = look_side
	if want_kick and _kick_ready <= 0:
		_kick_ready = 0.8
		_kick_landed = false
		bike.kick(signf(look_side) if look_side != 0 else (signf(steer) if steer != 0 else 1.0))
	if bike.striking() and not _kick_landed:  # does the boot reach a bike?
		var foot := bike.foot_position()
		for id in Net.riders:
			if id == Net.my_id() or not _seen.has(id):
				continue
			var their := Transform3D(Basis(Vector3.UP, _seen_yaw.get(id, 0.0)), _seen[id])
			var at := their.affine_inverse() * foot
			if absf(at.x) < BIKE_LENGTH * 0.5 and absf(at.z) < 0.45 and at.y < 1.4:
				_kick_landed = true
				print("kick ", id)
				Net.kick(id, right * bike.kick_side * 7.0)
				bike.bump(0.6)
				break


## Build the chosen track in place of the current one (the host picks it in the lobby).
func _switch_track() -> void:
	if track.id == Net.track_id:
		return
	track.queue_free()
	track = Track.new()
	track.id = Net.track_id
	track.tod = Net.tod
	add_child(track)
	Net.track = track
	hud.track = track


## Crossing the line: cut to a trackside camera for a moment (in slow motion when racing alone).
func _finish_moment() -> void:
	var real := Time.get_ticks_msec() / 1000.0
	var me := Net.me()
	if not _finish_seen and not Net.home and not me.is_empty() and me.finish >= 0:
		_finish_seen = true
		_finish_cam_until = real + 3.5
		var fr := track.frame(track.along(bike.position).x + 14.0)
		_finish_cam = fr[0] + (fr[2] as Vector3) * 5.5 + Vector3.UP * 1.3  # roadside, just past the line
		if Net.solo:
			Engine.time_scale = 0.35
	if real >= _finish_cam_until and Engine.time_scale != 1.0:
		Engine.time_scale = 1.0


func _camera_target() -> Transform3D:
	var up := Vector3.UP
	if _cam.size() == 3:  # test helper: a fixed view of the bike
		var side := bike.global_basis.x.cross(up)
		return Transform3D(Basis(), bike.position + bike.global_basis.x * _cam[0] + up * _cam[1] + side * _cam[2]).looking_at(bike.position + up * 0.9)
	var me := Net.me()
	if not Net.home and Net.phase == Net.Phase.COUNTDOWN:  # start lights: sweep from in front of the bike round to behind it
		var e := smoothstep(0.0, 1.0, (Net.now() - (Net.start_time - 3.0)) / 3.0)
		var f := bike.global_basis.x
		var eye := bike.position + Basis(up, (1.0 - e) * 2.6) * (-f * lerpf(9.0, 3.4, e)) + up * lerpf(4.5, 2.3, e)
		return Transform3D(Basis(), eye).looking_at((bike.position + up).lerp(bike.position + f * 9.0 + up * 0.2, e))
	if Time.get_ticks_msec() / 1000.0 < _finish_cam_until:  # the trackside camera follows the bike past
		return Transform3D(Basis(), _finish_cam).looking_at(bike.position + up * 0.9)
	if _showing():  # a slow orbit round the bike
		var a := bike.rotation.y + 0.9 + Time.get_ticks_msec() / 1000.0 * 0.16
		return Transform3D(Basis(), bike.position + Vector3(cos(a), 0, sin(a)) * 6.0 + up * 1.35).looking_at(bike.position + up * 0.85)
	var fwd := Basis(Vector3.UP, _cam_yaw).x
	var eye := bike.position - fwd * 3.4 + Vector3.UP * 2.3  # close to the bike, but high enough to see traffic over the rider
	return Transform3D(Basis(), eye).looking_at(bike.position + fwd * 9.0 + Vector3.UP * 0.2)  # aim down the road: bike sits low in the frame


## Menus, garage and results: the bike is on show, to the right of what there is to read.
func _showing() -> bool:
	return Net.home or hud.screen == "garage" or Net.me().get("finish", -1.0) >= 0


func _snap_camera() -> void:
	_cam_yaw = bike.rotation.y
	camera.transform = _camera_target()
	camera.h_offset = -1.15 if _showing() else 0.0


func _follow_camera(dt: float) -> void:
	_cam_yaw = lerp_angle(_cam_yaw, bike.rotation.y, clampf(dt * 4.0, 0, 1))
	var goal := _camera_target()
	var k := clampf(dt * 22.0, 0, 1)  # tight follow: the bike stays big on screen at speed
	camera.transform = camera.transform.interpolate_with(goal, k)
	camera.position.y = lerpf(camera.position.y, goal.origin.y, k)
	var at := track.along(camera.position)  # never let the camera swing out over the pavement into a building
	var limit := track.wall_at(at.x) - 0.3  # inside the railings: the camera never ends up on the pavement
	if absf(at.y) > limit:
		camera.position -= (track.frame(at.x)[2] as Vector3) * signf(at.y) * (absf(at.y) - limit)
	if bike.shake > 0:
		camera.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * bike.shake * 0.25
	var show := _showing() and Time.get_ticks_msec() / 1000.0 >= _finish_cam_until
	camera.h_offset = lerpf(camera.h_offset, -1.15 if show else 0.0, clampf(dt * 5.0, 0, 1))
	camera.fov = lerpf(camera.fov, 40.0 if show else 66.0 + 8.0 * clampf(absf(bike.speed) / Bike.TOP_SPEED, 0, 1), clampf(dt * (5.0 if show or camera.fov < 60.0 else 22.0), 0, 1))
