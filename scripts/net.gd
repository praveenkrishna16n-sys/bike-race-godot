extends Node
## Menu flow, rooms on the Wi-Fi and the race. The host (peer 1) referees: race numbers, grid, laps and
## results. Every rider simulates their own bike and streams it to the host, which relays the whole
## race 30 times a second (fine on a trusted LAN, and no prediction fights). Solo play runs the same
## referee offline.

var view_delay := 0.08      # other riders play this far behind their newest update (longer online, where lag varies)
## The online-rooms relay (server/). --server=URL overrides it for testing against a local copy.
const ONLINE_SERVER := ""  # no host yet: online rooms stay hidden (server/ is ready to deploy)

signal race_started   # a new race: put your bike on its grid slot
signal entered_room   # hosting, joining or playing solo began
signal got_knocked(push: Vector3)  # another rider kicked us

const PORT := 7071  # WebSocket race; not 7000, which macOS AirPlay Receiver holds
const BEACON_PORT := 7001
const PROTOCOL := 3  # in the room announcement; 1.1.0 sent none and speaks 2. 3 adds time of day to the race state
const MAX_RIDERS := 8
var laps := 3                 # chosen by the host in the lobby (--laps=N for tests)
var track_id := 0             # index into Track.TRACKS, chosen by the host
var tod := 0                  # time of day, index into Track.TIMES, chosen by the host
const MAX_LAPS := 10
const NUMBERS := [7, 12, 21, 33, 46, 58, 72, 91]
enum Phase { LOBBY, COUNTDOWN, RACING, FINISHED }

var home := true              # on the home page
var solo := false
var player_name := "RIDER %d" % randi_range(10, 99)
var bike_model := 0
var status := ""
var rooms: Array[Dictionary] = []   # {name, ip, players, max, seen}
var searching := false
var online := false             # in an online room (relay) rather than on the Wi-Fi
var online_rooms: Array = []    # {code, name, players, max} from the relay's list
var searching_online := false
var _list_request := HTTPRequest.new()
var web_host := WebHost.new()   # serves the browser version while hosting on Wi-Fi
var wifi_host := ""             # browser only: the Wi-Fi host this page was loaded from
var _describe_timer := 0.0
var room_name := ""
var phase := Phase.LOBBY
var start_time := 0.0
var race_id := 0
## id -> {name, number, model, lap, progress, finish, best, grid, pos, yaw, speed}; the host also keeps
## last_dist, lap_start and timed_lap for its referee work.
var riders := {}
var track: Track

var _clock_offset := 0.0      # host clock minus ours
var _seen_race := 0
var _send_timer := 0.0
var _beacon_timer := 0.0
var _beacon := PacketPeerUDP.new()
var _listen: PacketPeerUDP
var _search_until := 0.0


func _ready() -> void:
	add_child(_list_request)
	add_child(web_host)
	if OS.has_feature("web") and str(JavaScriptBridge.eval("location.port")) == str(WebHost.PORT):
		wifi_host = str(JavaScriptBridge.eval("location.hostname"))  # opened from a host's address: join its race
	_list_request.timeout = 8.0
	_list_request.request_completed.connect(_got_online_rooms)
	multiplayer.peer_disconnected.connect(func(id: int): print("net: peer_disconnected ", id); riders.erase(id))
	multiplayer.peer_connected.connect(func(id: int): print("net: peer_connected ", id))
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _fail("Could not join - is everyone on version 1.2 or newer?"))
	multiplayer.server_disconnected.connect(func(): _fail("Lost the connection (the host left, or the room is full)"))


func now() -> float:
	return Time.get_ticks_msec() / 1000.0 + _clock_offset


func my_id() -> int:
	return multiplayer.get_unique_id()


func me() -> Dictionary:
	return riders.get(my_id(), {})


func is_host() -> bool:
	return not home and multiplayer.is_server()


## Bikes stay on the grid in the lobby and through the start lights; riding is for races only.
func can_ride() -> bool:
	return phase == Phase.RACING or phase == Phase.FINISHED or (phase == Phase.COUNTDOWN and now() >= start_time)


func _fix_name() -> void:
	player_name = player_name.strip_edges()
	if player_name.is_empty():
		player_name = "RIDER"  # a blank name would leave rooms and rows unnamed


# ---------------------------------------------------------------- menu actions
func play_solo() -> void:
	_fix_name()
	_set_peer(OfflineMultiplayerPeer.new())
	solo = true
	_open_room("Solo race")


func host() -> void:
	_fix_name()
	var peer := WebSocketMultiplayerPeer.new()  # WebSockets so browsers can join the Wi-Fi race too
	var err := peer.create_server(PORT)
	if err != OK:
		status = "Could not open a room (%s)" % error_string(err)
		return
	_set_peer(peer)
	solo = false
	_open_room(player_name + "'s race")
	web_host.start()


func _open_room(room: String) -> void:
	home = false
	status = ""
	room_name = room
	phase = Phase.LOBBY
	riders.clear()
	_clock_offset = 0.0
	_add_rider(1, player_name, bike_model)
	entered_room.emit()


func find_rooms() -> void:
	_fix_name()
	if searching:
		return
	rooms.clear()  # old rows would point at rooms that may be gone
	_listen = PacketPeerUDP.new()
	var err := _listen.bind(BEACON_PORT)
	if err != OK:
		status = "Can't listen for races (%s)" % error_string(err)
		_listen = null
		return
	searching = true
	status = "Looking for races on this Wi-Fi..."
	_search_until = Time.get_ticks_msec() / 1000.0 + 3.0


func join_room(i: int) -> void:
	if i >= 0 and i < rooms.size():
		join_ip(rooms[i].ip, rooms[i].name)


func join_ip(ip: String, what := "the race") -> void:
	_fix_name()
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_client("ws://%s:%d" % [ip, PORT])
	if err != OK:
		status = "Could not join (%s)" % error_string(err)
		return
	_set_peer(peer)
	status = "Joining %s..." % what


func leave() -> void:
	web_host.stop()
	_set_peer(OfflineMultiplayerPeer.new())
	home = true
	solo = false
	status = ""
	riders.clear()
	phase = Phase.LOBBY
	_clock_offset = 0.0


func _set_peer(peer: MultiplayerPeer) -> void:
	if not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = peer
	online = peer is RelayPeer
	view_delay = 0.15 if online else 0.08


# ---------------------------------------------------------------- online rooms (over the internet, via the relay)
func server_url() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--server="):
			return a.substr(9)
	return ONLINE_SERVER


func online_ready() -> bool:
	return not server_url().is_empty()


func host_online() -> void:
	_fix_name()
	var peer := RelayPeer.new()
	if peer.host(server_url().replace("http", "ws")) != OK:
		status = "Couldn't reach the online rooms"
		return
	_set_peer(peer)
	solo = false
	_open_room(player_name + "'s race")
	status = "Opening an online room..."
	peer.room_code.connect(func(code: String):
		status = "Online room %s" % code  # friends see it under FIND ONLINE
		peer.describe(room_name, riders.size()))


func find_online() -> void:
	_fix_name()
	if searching_online:
		return
	searching_online = true
	status = "Looking for online races..."
	_list_request.request(server_url() + "/rooms")


func _got_online_rooms(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	searching_online = false
	var list = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
	if not list is Array:
		status = "Couldn't reach the online rooms"
		return
	online_rooms = list.filter(func(r): return r is Dictionary and r.has("code"))
	status = "" if not online_rooms.is_empty() else "No online races right now - host one!"


func join_online(code: String) -> void:
	var peer := RelayPeer.new()
	if peer.join(server_url().replace("http", "ws"), code) != OK:
		status = "Couldn't reach the online rooms"
		return
	_set_peer(peer)
	status = "Joining online room %s..." % code


## The home page's room list: Wi-Fi rooms first, then online ones.
func all_rooms() -> Array:
	var out: Array = []
	for r in rooms:
		out.append(r.merged({"online": false}))
	for r in online_rooms:
		out.append(r.merged({"online": true}))
	return out


func join_listed(i: int) -> void:
	if i < rooms.size():
		join_room(i)
	elif i - rooms.size() < online_rooms.size():
		join_online(str(online_rooms[i - rooms.size()].code))


func _fail(why: String) -> void:
	print("net: ", why)
	leave()
	status = why


func _on_connected() -> void:
	print("net: connected_to_server as ", my_id())
	home = false
	solo = false
	status = ""
	riders.clear()
	entered_room.emit()
	_hello.rpc_id(1, player_name, bike_model)


# ---------------------------------------------------------------- referee (host or solo)
func _add_rider(id: int, rider_name: String, model: int) -> void:
	var taken := riders.values().map(func(r): return r.number)
	var number := 0
	for n in NUMBERS:  # race numbers like a real entry list: the first one not taken
		if n not in taken:
			number = n
			break
	riders[id] = {"name": rider_name.left(14), "number": number, "model": clampi(model, 0, Catalog.BIKES.size() - 1),
		"lap": 0, "progress": 0.0, "finish": -1.0, "best": -1.0, "grid": 0, "yaw": 0.0, "speed": 0.0, "kick": 0.0,
		"pos": track.grid_slot(0).origin if track else Vector3.ZERO,  # zero is on the line: from there to the grid would cost a lap
		"last_dist": -1.0, "lap_start": 0.0, "timed_lap": 0}


## Host or solo, between races: pick the track (wraps round the list) and the number of laps.
func set_track(i: int) -> void:
	if multiplayer.is_server() and not home and phase != Phase.COUNTDOWN and phase != Phase.RACING:
		track_id = posmod(i, Track.TRACKS.size())


func set_tod(i: int) -> void:
	if multiplayer.is_server() and not home and phase != Phase.COUNTDOWN and phase != Phase.RACING:
		tod = posmod(i, Track.TIMES.size())


func set_laps(n: int) -> void:
	if multiplayer.is_server() and not home and phase != Phase.COUNTDOWN and phase != Phase.RACING:
		laps = clampi(n, 1, MAX_LAPS)


func start_race() -> void:
	if not multiplayer.is_server() or home:
		return
	# Grid: the previous race's finishing order if there was one, otherwise a random draw.
	var ids := riders.keys()
	if riders.values().any(func(r): return r.grid > 0):
		ids.sort_custom(func(a, b): return _ahead(riders[a], riders[b]))
	else:
		ids.shuffle()
	for slot in ids.size():
		var r: Dictionary = riders[ids[slot]]
		r.merge({"grid": slot + 1, "lap": 0, "progress": 0.0, "finish": -1.0, "best": -1.0, "last_dist": -1.0, "lap_start": 0.0, "timed_lap": 0}, true)
	start_time = now() + 3.0
	phase = Phase.COUNTDOWN
	race_id += 1


## Finishers by time, then everyone else by distance covered.
static func _ahead(a: Dictionary, b: Dictionary) -> bool:
	var ta: float = a.finish if a.finish >= 0 else 1e9
	var tb: float = b.finish if b.finish >= 0 else 1e9
	return ta < tb if ta != tb else a.progress > b.progress


func standings() -> Array:
	var list := riders.keys()
	list.sort_custom(func(a, b): return _ahead(riders[a], riders[b]))
	return list


## +1 when progress wraps forwards over the line, -1 backwards, else 0.
static func lap_delta(last: float, d: float, length: float) -> int:
	if last < 0:
		return 0
	if last > 0.8 * length and d < 0.2 * length:
		return 1
	if last < 0.2 * length and d > 0.8 * length:
		return -1
	return 0


func _referee() -> void:
	var t := now()
	if phase == Phase.COUNTDOWN and t >= start_time:
		phase = Phase.RACING
	if phase != Phase.RACING or not track:
		return
	var length := track.length
	var all_done := true
	for r: Dictionary in riders.values():
		var d := track.along(r.pos).x
		var crossed := lap_delta(r.last_dist, d, length)  # the grid is behind the line, so the first crossing starts lap 1
		r.lap += crossed
		if crossed > 0 and r.lap > r.timed_lap:  # riding back over the line can't time a fake lap
			r.timed_lap = r.lap
			var lap_time: float = t - r.lap_start
			if r.lap >= 2 and (r.best < 0 or lap_time < r.best):
				r.best = lap_time
			r.lap_start = t
		r.last_dist = d
		r.progress = r.lap * length + d
		if r.finish < 0 and r.lap > laps:
			r.finish = t - start_time
		all_done = all_done and r.finish >= 0
	if all_done:
		phase = Phase.FINISHED


# ---------------------------------------------------------------- sync
## The local bike reports itself every frame; it is relayed at 30 Hz.
func report(pos: Vector3, yaw: float, speed: float, model: int, kick_side: float) -> void:
	var r: Dictionary = riders.get(my_id(), {})
	if r.is_empty():
		return
	r.merge({"pos": pos, "yaw": yaw, "speed": speed, "model": model, "kick": kick_side, "t": now()}, true)


func _process(dt: float) -> void:
	_discover()
	if home:
		return
	if multiplayer.is_server():
		_referee()
		if race_id != _seen_race:  # before the send gate below, so solo races (no ENet) get it too
			_seen_race = race_id
			race_started.emit()
	_send_timer += dt
	if online and multiplayer.is_server():
		if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
			_fail("Lost the connection to the online room")
			return
		_describe_timer -= dt
		if _describe_timer <= 0:  # keep the room on the list, with its rider count
			_describe_timer = 5.0
			(multiplayer.multiplayer_peer as RelayPeer).describe(room_name, riders.size())
	if _send_timer < 1.0 / 30.0 or multiplayer.multiplayer_peer is OfflineMultiplayerPeer \
			or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:  # online: until the room opens
		return
	_send_timer = 0.0
	if multiplayer.is_server():
		var packed := {}
		for id in riders:
			var r: Dictionary = riders[id]
			packed[id] = [r.name, r.number, r.model, r.lap, r.progress, r.finish, r.best, r.grid, r.pos, r.yaw, r.speed, r.kick, r.get("t", now())]
		_state.rpc(now(), phase, start_time, race_id, room_name, packed, track.car_distances() if track else PackedFloat32Array(), track_id, laps, tod)
	elif not me().is_empty():
		var r := me()
		_bike.rpc_id(1, r.pos, r.yaw, r.speed, r.model, r.get("kick", 0.0), r.get("t", now()))


@rpc("any_peer", "call_remote", "reliable")
func _hello(rider_name: String, model: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if riders.size() < MAX_RIDERS:
		_add_rider(id, str(rider_name), int(model))
	else:  # room full: send them back to the home page instead of leaving them in a lobby nobody sees
		multiplayer.multiplayer_peer.disconnect_peer(id)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _bike(pos: Vector3, yaw: float, speed: float, model: int, kick_side: float, t: float) -> void:
	var r: Dictionary = riders.get(multiplayer.get_remote_sender_id(), {})
	if multiplayer.is_server() and not r.is_empty():
		r.merge({"pos": pos, "yaw": yaw, "speed": speed, "model": clampi(model, 0, Catalog.BIKES.size() - 1), "kick": clampf(kick_side, -1, 1), "t": t}, true)
		_snap(r, t, pos, yaw, speed)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _state(host_now: float, host_phase: int, host_start: float, host_race: int, room: String, packed: Dictionary, cars: PackedFloat32Array, host_track: int, host_laps: int, host_tod: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	var offset := host_now - Time.get_ticks_msec() / 1000.0
	_clock_offset = offset if absf(offset - _clock_offset) > 0.5 else lerpf(_clock_offset, offset, 0.05)  # steady clock, not packet jitter
	phase = host_phase as Phase
	start_time = host_start
	track_id = clampi(host_track, 0, Track.TRACKS.size() - 1)
	laps = clampi(host_laps, 1, MAX_LAPS)
	tod = clampi(host_tod, 0, Track.TIMES.size() - 1)
	room_name = room
	if track:
		track.set_car_distances(cars)
	var mine := my_id()
	for id in riders.keys():
		if not packed.has(id):
			riders.erase(id)
	for id in packed:
		var p: Array = packed[id]
		var r: Dictionary = riders.get_or_add(id, {})
		r.merge({"name": p[0], "number": p[1], "lap": p[3], "progress": p[4], "finish": p[5], "best": p[6], "grid": p[7]}, true)
		if id != mine or not r.has("pos"):  # our own bike is simulated here
			r.merge({"model": p[2], "pos": p[8], "yaw": p[9], "speed": p[10], "kick": p[11]}, true)
			if id != mine:
				_snap(r, p[12], p[8], p[9], p[10])
	if host_race != _seen_race:
		_seen_race = host_race
		race_started.emit()


## Keep a short, time-ordered history of where another rider was, stamped with the race clock when they sent it.
static func _snap(r: Dictionary, t: float, pos: Vector3, yaw: float, speed: float) -> void:
	var snaps: Array = r.get_or_add("snaps", [])
	if not snaps.is_empty() and t <= snaps[-1][0]:
		return  # late or repeated packet
	snaps.append([t, pos, yaw, speed])
	if snaps.size() > 20:
		snaps.pop_front()


## Where to draw another rider this frame. Each rider has a playback clock that runs at real time just behind
## their newest update, only nudged gently to stay in step, so uneven packet arrival and clock corrections never
## show up as jerks. The position is blended between the two snapshots around that clock.
func sample(id: int, dt: float) -> Array:
	var r: Dictionary = riders.get(id, {})
	var snaps: Array = r.get("snaps", [])
	if snaps.is_empty():
		return [r.get("pos", Vector3.ZERO), r.get("yaw", 0.0), r.get("speed", 0.0)]
	var target: float = snaps[-1][0] - view_delay
	var play: float = r.get("play", target) + dt
	play = target if absf(play - target) > 0.3 else play + (target - play) * minf(dt * 0.8, 1.0)  # far off: jump; near: drift
	r.play = play
	var t := play
	if t <= snaps[0][0]:
		return [snaps[0][1], snaps[0][2], snaps[0][3]]
	for i in range(snaps.size() - 1, 0, -1):
		var a: Array = snaps[i - 1]
		var b: Array = snaps[i]
		if t >= a[0] and t <= b[0]:
			var k: float = (t - a[0]) / maxf(b[0] - a[0], 1e-4)
			return [(a[1] as Vector3).lerp(b[1], k), lerp_angle(a[2], b[2], k), lerpf(a[3], b[3], k)]
	var last: Array = snaps[-1]
	var ahead := minf(t - last[0], 0.15)
	return [last[1] + Basis(Vector3.UP, last[2]).x * last[3] * ahead, last[2], last[3]]


## Kick rider id. Goes straight to their game (the host relays it); they apply it to their own bike.
func kick(id: int, push: Vector3) -> void:
	if riders.has(id) and id != my_id():
		_kicked.rpc_id(id, push)


@rpc("any_peer", "call_remote", "reliable")
func _kicked(push: Vector3) -> void:
	if riders.has(multiplayer.get_remote_sender_id()) and phase != Phase.COUNTDOWN:
		print("net: kicked by ", multiplayer.get_remote_sender_id())
		got_knocked.emit(push.limit_length(10.0))  # a modded client can't fling us across the map


# ---------------------------------------------------------------- rooms on the Wi-Fi
func _discover() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if not home and not solo and multiplayer.is_server() and multiplayer.multiplayer_peer is WebSocketMultiplayerPeer:
		_beacon_timer -= get_process_delta_time()
		if _beacon_timer <= 0:  # announce the room once a second
			_beacon_timer = 1.0
			_beacon.set_broadcast_enabled(true)
			_beacon.set_dest_address("255.255.255.255", BEACON_PORT)
			_beacon.put_packet(JSON.stringify({"game": "bikerace", "v": PROTOCOL, "room": room_name, "players": riders.size(), "max": MAX_RIDERS}).to_utf8_buffer())
	if not _listen:
		return
	while _listen.get_available_packet_count() > 0:
		var data = JSON.parse_string(_listen.get_packet().get_string_from_utf8())
		var ip := _listen.get_packet_ip()
		if data is Dictionary and data.get("game") == "bikerace" and int(data.get("v", 2)) == PROTOCOL:
			var room := {"name": str(data.room), "ip": ip, "players": int(data.players), "max": int(data.max), "seen": t}
			var i := rooms.find_custom(func(r): return r.ip == ip)
			if i < 0:
				rooms.append(room)
			else:
				rooms[i] = room
	if t > _search_until:
		_listen.close()
		_listen = null
		searching = false
		status = "" if not rooms.is_empty() else "No races found - is the host on this Wi-Fi?"
		if not rooms.is_empty() and "--autojoin" in OS.get_cmdline_user_args():  # test helper
			join_room(0)
