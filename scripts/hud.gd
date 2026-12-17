extends Control
## Everything on screen, drawn directly: home page and room browser, lobby, bike picker, race panel and
## leaderboard, start lights with the starting grid, results, minimap, speedometer and phone touch pads.

const ACCENT := Color(1, 0.72, 0)
const MUTED := Color(0.72, 0.72, 0.74)
const PURPLE := Color(0.75, 0.35, 1)

var bike: Bike
var score: Score
var track: Track
var touch_throttle := 0.0
var touch_steer := 0.0
var screen := "main"  # which menu screen: main, play, join, garage, profile at home; "" or garage in a room
var _was_home := true
var _quit_armed_until := 0.0  # QUIT RACE was tapped once; a second tap before this time quits
var _paused_at := 0.0  # solo pause began at this real time; the race clock skips the paused stretch
var touch_kick := false  # the KICK pad was tapped this frame; main clears it

var s := 1.0  # UI scale for the current screen height
var _font: Font
var _hits: Array = []  # [Rect2, id]
var _cards: Array[Texture2D] = []
var _outline := PackedVector2Array()
var _outline_of: Track  # the track the minimap outline was traced from
var _bounds := Rect2()
var _lights_heard := 0
var _beep := AudioStreamPlayer.new()
var _go := AudioStreamPlayer.new()
var _touches := {}  # finger index -> position
var _touch_device := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")  # phone apps and phone browsers


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS  # the pause menu works while the solo race is frozen
	_font = ThemeDB.fallback_font
	for b in Catalog.BIKES:
		_cards.append(load("res://assets/ui/T_Bike_%s.png" % b.id))
	_beep.stream = load("res://assets/sounds/S_Beep.wav")
	_go.stream = load("res://assets/sounds/S_Go.wav")
	add_child(_beep)
	add_child(_go)


func _process(_dt: float) -> void:
	queue_redraw()


static func _clock(sec: float) -> String:
	var m := int(sec / 60.0)
	return "%d:%05.2f" % [m, sec - m * 60]


# ---------------------------------------------------------------- drawing kit
func _panel(x: float, y: float, w: float, h: float, a := 0.55) -> void:
	draw_rect(Rect2(x, y, w, h), Color(0.02, 0.025, 0.035, a))
	draw_rect(Rect2(x, y, 4 * s, h), ACCENT)


func _label(t: String, x: float, y: float, k := 1.0, c := Color.WHITE) -> void:
	var fs := int(18 * k * s)
	draw_string(_font, Vector2(x + 2 * s, y + fs + 2 * s), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.7))
	draw_string(_font, Vector2(x, y + fs), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


func _small_button(id: String, t: String, x: float, y: float) -> void:
	var r := Rect2(x, y, 38 * s, 38 * s)
	draw_rect(r, Color(1, 1, 1, 0.12))
	draw_rect(Rect2(x, y + 35 * s, 38 * s, 3 * s), ACCENT)
	_label(t, x + 12 * s, y + 6 * s, 0.9)
	_hits.append([r.grow(6 * s), id])  # a little extra room for fingers


func _button(id: String, t: String, x: float, y: float, w: float) -> void:
	var h := 50 * s
	draw_rect(Rect2(x, y, w, h), Color(0.02, 0.025, 0.035, 0.75))
	draw_rect(Rect2(x, y + h - 4 * s, w, 4 * s), ACCENT)
	_label(t, x + 18 * s, y + 13 * s, 0.9)
	_hits.append([Rect2(x, y, w, h), id])


# ---------------------------------------------------------------- screens
func _draw() -> void:
	s = size.y / 720.0
	_hits.clear()
	if s <= 0.05:  # before the first layout pass
		return
	_sync_pause()
	if OS.has_feature("web") and _touch_device and size.y > size.x:  # a phone browser held upright: the game needs landscape
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.025, 0.035))
		var k := size.x / 720.0
		var c := size * 0.5
		draw_rect(Rect2(c.x - 70 * k, c.y - 180 * k, 140 * k, 240 * k), Color(1, 1, 1, 0.9), false, 8 * k)  # phone outline
		draw_arc(c + Vector2(0, -60 * k), 170 * k, -PI * 0.15, PI * 0.35, 24, ACCENT, 10 * k)  # turn arrow
		for line in [["Turn your phone sideways", 1.0, Color.WHITE], ["The race needs landscape", 0.7, MUTED]]:
			var fs := int(34 * line[1] * k * 1.6)
			var w := _font.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(_font, Vector2(c.x - w * 0.5, c.y + (150 if line[1] == 1.0 else 215) * k), line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, line[2])
		return
	if Net.home != _was_home:  # entered or left a room
		_was_home = Net.home
		screen = "main" if Net.home else ""
	if Net.home:
		_draw_home()
		return
	if screen == "garage":
		if Net.phase == Net.Phase.COUNTDOWN or Net.phase == Net.Phase.RACING:
			screen = ""  # the host started: straight to the race
		else:
			_draw_garage()
			return
	var vw := size.x
	var vh := size.y
	var order := Net.standings()
	var me := Net.me()
	var t := Net.now()
	var race_on := Net.phase != Net.Phase.LOBBY
	if race_on:
		_draw_speed(vw, vh)

	# ---- Top-left: race panel and live leaderboard, or the lobby's entry list
	if race_on and not me.is_empty():
		var elapsed: float = me.finish if me.finish >= 0 else maxf(0, t - Net.start_time)
		_panel(20 * s, 20 * s, 330 * s, 110 * s)
		_label("LAP", 40 * s, 30 * s, 0.75, MUTED)
		_label("%d/%d" % [clampi(me.lap, 1, Net.laps), Net.laps], 40 * s, 52 * s, 1.6)
		_label("POS", 150 * s, 30 * s, 0.75, MUTED)
		_label("%d/%d" % [order.find(Net.my_id()) + 1, order.size()], 150 * s, 52 * s, 1.6, ACCENT)
		_label("TIME", 250 * s, 30 * s, 0.75, MUTED)
		_label(_clock(elapsed), 250 * s, 60 * s, 0.9)
		var y := 140 * s
		for i in order.size():
			var r: Dictionary = Net.riders[order[i]]
			var mine: bool = order[i] == Net.my_id()
			_panel(20 * s, y, 330 * s, 26 * s, 0.8 if mine else 0.45)
			draw_rect(Rect2(30 * s, y + 6 * s, 14 * s, 14 * s), Catalog.color(r.number))
			_label("%d  #%d %s" % [i + 1, r.number, r.name], 54 * s, y + 3 * s, 0.65, ACCENT if mine else Color.WHITE)
			if r.finish >= 0:
				_label(_clock(r.finish), 270 * s, y + 3 * s, 0.65, MUTED)
			y += 30 * s
	else:
		var entries := Net.riders.keys()
		entries.sort_custom(func(a, b): return Net.riders[a].number < Net.riders[b].number)
		var web_link := WebHost.address() if Net.web_host._server.is_listening() else ""
		_panel(20 * s, 20 * s, 520 * s, (190 + 30 * entries.size() + (34 if web_link else 0)) * s)
		_label("RACE LOBBY", 40 * s, 28 * s, 1.1, ACCENT)
		_label("%s  -  %d/%d riders" % [Net.room_name.left(22), entries.size(), Net.MAX_RIDERS], 40 * s, 62 * s, 0.65, MUTED)
		# Track and laps: the host (or solo rider) chooses, everyone else sees the choice.
		var pick: bool = Net.is_host() or Net.solo
		var ty := 92 * s
		_label("TRACK", 40 * s, ty + 10 * s, 0.6, MUTED)
		if pick:
			_small_button("TrackPrev", "<", 100 * s, ty)
			_small_button("TrackNext", ">", 312 * s, ty)
		_label(Track.TRACKS[Net.track_id].name, 146 * s, ty + 8 * s, 0.75)
		_label("LAPS", 368 * s, ty + 10 * s, 0.6, MUTED)
		if pick:
			_small_button("LapsDown", "-", 420 * s, ty)
			_small_button("LapsUp", "+", 494 * s, ty)
		_label(str(Net.laps), 466 * s, ty + 6 * s, 0.9, ACCENT)
		ty += 44 * s
		_label("TIME", 40 * s, ty + 10 * s, 0.6, MUTED)
		if pick:
			_small_button("TimePrev", "<", 100 * s, ty)
			_small_button("TimeNext", ">", 312 * s, ty)
		_label(Track.TIMES[Net.tod].name, 146 * s, ty + 8 * s, 0.75)
		for i in entries.size():
			var r: Dictionary = Net.riders[entries[i]]
			var y := (190 + 30 * i) * s
			var mine: bool = entries[i] == Net.my_id()
			draw_rect(Rect2(40 * s, y + 5 * s, 14 * s, 14 * s), Catalog.color(r.number))
			_label("#%d  %s%s" % [r.number, r.name, "  (you)" if mine else ""], 64 * s, y, 0.7, ACCENT if mine else Color.WHITE)
			_label(Catalog.BIKES[r.get("model", 0)].name, 300 * s, y + 2 * s, 0.6, MUTED)
		if web_link:  # friends without the app join from any browser on this Wi-Fi
			_label("In a browser: " + web_link, 40 * s, (190 + 30 * entries.size() + 4) * s, 0.7, ACCENT)

	# ---- Centre: start lights with the starting grid, then results
	var cx := vw * 0.5
	var cy := vh * 0.25
	var to_go := Net.start_time - t
	if Net.phase == Net.Phase.COUNTDOWN and to_go > 0:
		var lit := int(to_go <= 3.0) + int(to_go <= 2.0) + int(to_go <= 1.0)
		if lit > _lights_heard:
			_beep.play()
		_lights_heard = lit
		_panel(cx - 130 * s, cy - 50 * s, 260 * s, 100 * s, 0.75)
		for i in 3:
			draw_circle(Vector2(cx + (i - 1) * 80 * s, cy), 30 * s, Color(1, 0.08, 0.02) if to_go <= 3.0 - i else Color(0.15, 0.03, 0.03))
		var grid := Net.riders.keys()
		grid.sort_custom(func(a, b): return Net.riders[a].grid < Net.riders[b].grid)
		var gy := cy + 64 * s
		_panel(cx - 170 * s, gy, 340 * s, (44 + 28 * grid.size()) * s, 0.75)
		_label("STARTING GRID", cx - 150 * s, gy + 8 * s, 0.8, ACCENT)
		for i in grid.size():
			var r: Dictionary = Net.riders[grid[i]]
			_label("P%d   #%d  %s" % [r.grid, r.number, r.name], cx - 150 * s, gy + (38 + 28 * i) * s, 0.7, ACCENT if grid[i] == Net.my_id() else Color.WHITE)
	elif Net.phase == Net.Phase.RACING and -to_go < 1.2:
		if _lights_heard < 4:
			_go.play()
		_lights_heard = 4
		_panel(cx - 130 * s, cy - 50 * s, 260 * s, 100 * s, 0.75)
		for i in 3:
			draw_circle(Vector2(cx + (i - 1) * 80 * s, cy), 30 * s, Color(0.1, 1, 0.2))
		_label("GO!", cx - 60 * s, cy + 60 * s, 3.0, Color(0.2, 1, 0.3))
	if Net.phase != Net.Phase.COUNTDOWN and Net.phase != Net.Phase.RACING:
		_lights_heard = 0
	if Net.phase == Net.Phase.FINISHED or (not me.is_empty() and me.finish >= 0):
		_draw_results(order, cx, vh)
	elif Net.phase == Net.Phase.RACING and score:  # not during the start lights
		_draw_score(cx, vh)

	# ---- Top-right: buttons, then minimap
	var bw := 280 * s
	var bx := vw - bw - 20 * s
	var by := 20 * s
	var between := Net.phase == Net.Phase.LOBBY or Net.phase == Net.Phase.FINISHED
	if Net.is_host() and between:
		_button("Start", "RESTART RACE" if race_on else "START RACE", bx, by, bw)
		by += 58 * s
	elif between:
		_panel(bx, by, bw, 40 * s)
		_label("Waiting for the host to start", bx + 16 * s, by + 10 * s, 0.65)
		by += 48 * s
	if Net.phase != Net.Phase.COUNTDOWN and Net.phase != Net.Phase.RACING:
		_button("Nav:garage", "GARAGE  -  CHANGE BIKE", bx, by, bw)
		by += 58 * s
		_button("Leave", "MENU  -  RACE FRIENDS" if Net.solo else ("CLOSE ROOM" if Net.is_host() else "LEAVE ROOM"), bx, by, bw)
		by += 58 * s
	else:  # mid-race: a small pause button; restart and quit live in the pause menu
		_button("Pause", "II   PAUSE", bx + bw - 150 * s, by, 150 * s)
		by += 58 * s
	if not Net.status.is_empty():
		_label(Net.status, bx, by, 0.75, MUTED)
		by += 30 * s
	_draw_minimap(order, bx + bw - 200 * s, by + 6 * s, 200 * s)

	# ---- Bottom: speedometer, hints, bike picker (only while stopped between races), touch pads
	var kmh := absf(bike.speed) * 3.6
	_draw_speedometer(kmh, Vector2(cx, vh - 110 * s) if _touch_device else Vector2(vw - 130 * s, vh - 120 * s), 90 * s)
	if Net.phase == Net.Phase.LOBBY:
		var tip := ("Press START RACE when you're ready" if Net.solo else "Press START RACE when everyone is in") if Net.is_host() else "Waiting for the host to start"
		if not _touch_device:
			tip += "      W / S  throttle & brake    A / D  steer    SPACE  kick"
		_label(tip, 24 * s, vh * 0.55 if _touch_device else vh - 50 * s, 0.8, MUTED)  # phones: clear of the buttons
	if _touch_device:  # always there once you're in a room, so phone riders know their controls; dimmed until they work
		var pads := _pads()
		var ready := Net.can_ride()
		for i in 5:
			var down := ready and _touches.values().any(func(p): return pads[i].has_point(p))
			_draw_pad(i, pads[i].get_center(), pads[i].size.x * 0.5, down, ready)
	if screen == "pause":
		_draw_pause()


# ---------------------------------------------------------------- menu screens
## Home: MAIN -> RACE (solo, host, find) -> RACES TO JOIN, plus GARAGE and PROFILE. In a room, GARAGE opens from the
## lobby. BACK (button, Esc, phone back gesture) goes up one screen.
func _draw_home() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.02, 0.3 if screen == "garage" else 0.55))  # the world idles behind
	match screen:
		"play": _draw_play()
		"join": _draw_join()
		"garage": _draw_garage()
		"profile": _draw_profile()
		_: _draw_main()
	if not Net.status.is_empty():
		_label(Net.status, 80 * s, size.y - 50 * s, 0.7, MUTED)


func _header(title: String) -> void:
	_button("Back", "<  BACK", 40 * s, 30 * s, 150 * s)
	_label(title, 220 * s, 34 * s, 1.6, ACCENT)


func _draw_main() -> void:
	var x := 80 * s
	var w := 360 * s
	var y := 80 * s
	_label("LAN BIKE RACE", x, y, 2.4, ACCENT)
	y += 70 * s
	_label("A motorcycle race for friends on the same Wi-Fi", x, y, 0.9, MUTED)
	y += 70 * s
	for item in [["Nav:play", "RACE"], ["Nav:garage", "GARAGE"], ["Nav:profile", "PROFILE"]]:
		_button(item[0], item[1], x, y, w)
		y += 62 * s
	if not OS.has_feature("web"):  # a browser tab is closed by the browser
		_button("Exit", "QUIT GAME", x, y, w)
	# Rider card on the right: who you are and what you ride.
	var cx := size.x - 420 * s
	var cy := 220 * s
	_panel(cx, cy, 340 * s, 150 * s, 0.7)
	_label(Net.player_name, cx + 24 * s, cy + 16 * s, 1.3)
	_label(Catalog.BIKES[Net.bike_model].name, cx + 24 * s, cy + 62 * s, 0.85, ACCENT)
	_label("Career points  %d" % Profile.total_points(), cx + 24 * s, cy + 100 * s, 0.75, MUTED)


func _draw_play() -> void:
	_header("RACE")
	var x := 80 * s
	var w := 400 * s
	var y := 130 * s
	var rows := [["Solo", "PLAY SOLO", "Ride alone: tracks, records and your ghost lap"]]
	if not OS.has_feature("web"):
		rows.append(["HostRoom", "HOST ON WI-FI", "Start a race; friends on this Wi-Fi join it"])
		rows.append(["FindRooms", "FIND ON WI-FI", "Join a race hosted on this Wi-Fi"])
	elif not Net.wifi_host.is_empty():  # loaded from a host's address: its race is right here
		rows.append(["JoinWifi", "JOIN THE WI-FI RACE", "The race this page came from"])
	if Net.online_ready():
		rows.append(["HostOnline", "HOST ONLINE", "Start a race anyone can join by its code"])
		rows.append(["FindOnline", "FIND ONLINE", "Join a race hosted online"])
	for r in rows:
		_button(r[0], r[1], x, y, w)
		_label(r[2], x + w + 24 * s, y + 15 * s, 0.7, MUTED)
		y += 66 * s
	if OS.has_feature("web") and Net.wifi_host.is_empty():  # browsers can't search the Wi-Fi themselves
		_label("Wi-Fi race? Open the address shown in the host's lobby", x, y + 8 * s, 0.7, MUTED)


func _draw_join() -> void:
	_header("RACES TO JOIN")
	var searching: bool = Net.searching or Net.searching_online
	_button("Search", "SEARCHING..." if searching else "SEARCH AGAIN", size.x - 340 * s, 30 * s, 280 * s)
	var x := 80 * s
	var w := size.x - 160 * s
	var y := 130 * s
	var list := Net.all_rooms()
	if list.is_empty():
		_label("Looking for races..." if searching else "No races found. Ask a friend to host, then search again.", x, y, 0.85, MUTED)
	for i in mini(list.size(), 8):
		var room: Dictionary = list[i]
		_panel(x, y, w, 56 * s, 0.7)
		_label(str(room.name).left(28), x + 18 * s, y + 6 * s, 0.9)
		var where := ("online  ·  room %s" % room.code) if room.online else ("Wi-Fi  ·  %s" % room.ip)
		_label("%d/%d riders    %s" % [room.players, room.max, where], x + 18 * s, y + 32 * s, 0.6, MUTED)
		if room.players < room.max:
			_button("Room%d" % i, "JOIN", x + w - 130 * s, y + 3 * s, 120 * s)
		else:
			_label("FULL", x + w - 100 * s, y + 16 * s, 0.8, MUTED)
		y += 64 * s


func _draw_garage() -> void:
	if not Net.home:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.02, 0.3))
	_header("GARAGE")
	var b: Dictionary = Catalog.BIKES[Net.bike_model]
	var x := 80 * s
	var y := 110 * s
	_panel(x - 20 * s, y - 10 * s, 420 * s, 230 * s, 0.7)
	_label(b.name, x, y, 1.4)
	_label("ENGINE  " + b.motor, x, y + 46 * s, 0.75, ACCENT)
	y += 90 * s
	# Bars from the slowest to the best value among the six, so the differences are easy to see.
	for row in [["SPEED", b.top, 88.0, 120.0, "%d km/h" % b.top], ["TORQUE", b.torque, 0.75, 1.2, "%d%%" % roundi(b.torque * 100)],
			["HANDLING", b.handling, 0.75, 1.25, "%d%%" % roundi(b.handling * 100)]]:
		_label(row[0], x, y, 0.65, MUTED)
		var k := clampf((row[1] - row[2]) / (row[3] - row[2]), 0.05, 1.0)
		draw_rect(Rect2(x + 110 * s, y + 4 * s, 180 * s, 12 * s), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(x + 110 * s, y + 4 * s, 180 * s * k, 12 * s), ACCENT)
		_label(row[4], x + 300 * s, y, 0.65, Color.WHITE)
		y += 34 * s
	_draw_picker(80 * s, size.y - 190 * s)


func _draw_profile() -> void:
	_header("PROFILE")
	var x := 80 * s
	var w := 420 * s
	var y := 130 * s
	_label("RIDER NAME  (%s to change)" % ("tap" if _touch_device else "type"), x, y, 0.7, MUTED)
	y += 26 * s
	_panel(x, y, w, 48 * s, 0.8)
	_hits.append([Rect2(x, y, w, 48 * s), "Name"])  # phones: opens the on-screen keyboard
	_label(Net.player_name + ("_" if fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.5 else ""), x + 18 * s, y + 10 * s)
	y += 90 * s
	_label("CAREER POINTS", x, y, 0.7, MUTED)
	_label(str(Profile.total_points()), x, y + 24 * s, 1.6, ACCENT)
	y += 100 * s
	_label("BEST LAPS", x, y, 0.7, MUTED)
	y += 30 * s
	for t in Track.TRACKS.size():
		var best := Profile.best_lap(t)
		_panel(x, y, w, 40 * s, 0.6)
		_label(Track.TRACKS[t].name, x + 18 * s, y + 9 * s, 0.8)
		_label(_clock(best) if best > 0 else "-", x + w - 130 * s, y + 9 * s, 0.8, PURPLE if best > 0 else MUTED)
		y += 48 * s


## One screen up: sub-screens to MAIN, the garage back to the lobby, the lobby out of the room. Mid-race it is
## QUIT RACE (still needing the second tap). On phones, back on MAIN closes the game.
func _back() -> void:
	if Net.home:
		if screen == "main" or screen == "":
			if OS.has_feature("mobile"):
				get_tree().quit()
		else:
			screen = "play" if screen == "join" else "main"
	elif screen == "garage":
		screen = ""
	elif Net.phase == Net.Phase.COUNTDOWN or Net.phase == Net.Phase.RACING:
		screen = "" if screen == "pause" else "pause"
	else:
		Net.leave()


## Mid-race menu. Solo freezes the world and the clock; with friends the race goes on behind it.
func _draw_pause() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.02, 0.6))
	var w := 360 * s
	var x := (size.x - w) * 0.5
	var y := size.y * 0.28
	_label("PAUSED" if Net.solo else "RACE MENU", x, y, 1.8, ACCENT)
	if not Net.solo:
		_label("The race goes on while this is open", x, y + 52 * s, 0.7, MUTED)
	y += 90 * s
	_button("Resume", "RESUME", x, y, w)
	y += 62 * s
	if Net.is_host():
		_button("Start", "RESTART RACE", x, y, w)
		y += 62 * s
	var sure := Time.get_ticks_msec() / 1000.0 < _quit_armed_until
	_button("Quit", "TAP AGAIN TO QUIT" if sure else ("QUIT RACE" if Net.solo or not Net.is_host() else "QUIT  (ENDS RACE FOR ALL)"), x, y, w)


## Freeze a solo race while the pause menu is open; drop the menu once the race is over or left.
func _sync_pause() -> void:
	if screen == "pause" and (Net.home or not (Net.phase == Net.Phase.COUNTDOWN or Net.phase == Net.Phase.RACING)):
		screen = "main" if Net.home else ""
	var want := screen == "pause" and Net.solo
	if want == get_tree().paused:
		return
	var real := Time.get_ticks_msec() / 1000.0
	if want:
		_paused_at = real
	else:
		Net._clock_offset -= real - _paused_at  # the race clock skips the pause
	get_tree().paused = want


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:  # Android back gesture
		_back()


func _draw_results(order: Array, cx: float, vh: float) -> void:
	# Classification: winner's time, everyone else's gap to it, and best laps (fastest of all in purple).
	var w := 620 * s
	var x := cx - w * 0.5
	var top := vh * 0.2
	var fastest := -1.0
	for id in order:
		var b: float = Net.riders[id].best
		if b > 0 and (fastest < 0 or b < fastest):
			fastest = b
	_panel(x, top, w, (104 + 40 * order.size()) * s, 0.85)
	_label("RESULTS", x + 24 * s, top + 16 * s, 1.3, ACCENT)
	_label("POS   NO.  RIDER", x + 24 * s, top + 64 * s, 0.6, MUTED)
	_label("TIME / GAP", x + w - 270 * s, top + 64 * s, 0.6, MUTED)
	_label("BEST LAP", x + w - 130 * s, top + 64 * s, 0.6, MUTED)
	var winner: float = Net.riders[order[0]].finish if not order.is_empty() else -1.0
	var podium := [Color(1, 0.78, 0.1), Color(0.8, 0.82, 0.86), Color(0.8, 0.5, 0.25)]
	for i in order.size():
		var r: Dictionary = Net.riders[order[i]]
		var y := top + (92 + 40 * i) * s
		draw_rect(Rect2(x + 24 * s, y + 4 * s, 6 * s, 24 * s), podium[i] if i < 3 else Color(0.3, 0.3, 0.32))
		_label("%d    #%d   %s" % [i + 1, r.number, r.name], x + 40 * s, y, 0.85, ACCENT if order[i] == Net.my_id() else Color.WHITE)
		var time_text := "racing..." if r.finish < 0 else (_clock(r.finish) if i == 0 else "+%.2fs" % (r.finish - winner))
		_label(time_text, x + w - 270 * s, y, 0.85, MUTED)
		if r.best > 0:
			_label(_clock(r.best), x + w - 130 * s, y, 0.85, PURPLE if r.best == fastest else MUTED)
	if score:
		var y := top + (104 + 40 * order.size() + 10) * s
		_panel(x, y, w, 50 * s, 0.85)
		_label("YOUR POINTS  %d" % score.points, x + 24 * s, y + 12 * s, 0.95, ACCENT)
		var record := Profile.best_lap(Net.track_id)
		if record > 0:
			_label("Your record here  " + _clock(record), x + w - 300 * s, y + 15 * s, 0.75, MUTED)
		for p in score.popups:  # NEW BEST LAP and friends still show on the results
			if p.big:
				_label(p.text, cx - 160 * s, y + 70 * s, 1.1, PURPLE)


## Speed: streaks rushing past the screen edges above about 80 km/h, stronger near the top speed.
func _draw_speed(vw: float, vh: float) -> void:
	var k := clampf((absf(bike.speed) / Bike.TOP_SPEED - 0.72) / 0.28, 0, 1)
	if k <= 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = Engine.get_process_frames() / 2  # new streaks every other frame: they flicker past
	var c := Vector2(vw * 0.5, vh * 0.45)
	for i in int(10 + 22 * k):
		var a := rng.randf_range(0, TAU)
		var dir := Vector2(cos(a), sin(a) * 0.6)
		var r0 := rng.randf_range(0.55, 0.8) * vw * 0.5
		var r1 := r0 + rng.randf_range(40, 140) * s * (0.5 + k)
		draw_line(c + dir * r0, c + dir * r1, Color(1, 1, 1, 0.18 * k), 2.0 * s)


## Points and combo at the top, event pop-ups rising above the bike, and the slipstream tag.
func _draw_score(cx: float, vh: float) -> void:
	var text := "%d" % score.points
	_label(text, cx - text.length() * 11 * s, 22 * s, 1.6, Color.WHITE)
	_label("POINTS", cx - 30 * s, 64 * s, 0.6, MUTED)
	if score.combo > 1:
		_label("x%d" % score.combo, cx + text.length() * 11 * s + 14 * s, 26 * s, 1.3, ACCENT)
	if bike.draft > 0.5:
		_label("SLIPSTREAM", cx - 62 * s, vh * 0.62, 0.9, Color(0.4, 0.85, 1))
	var t := Time.get_ticks_msec() / 1000.0
	var y := vh * 0.36
	for p in score.popups:
		var age: float = t - p.t
		var fs := 1.2 if p.big else 1.0
		var col := Color(PURPLE if p.big else ACCENT, clampf(1.6 - age, 0, 1))
		var w := _font.get_string_size(p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(18 * fs * s)).x
		_label(p.text, cx - w * 0.5, y - age * 40 * s, fs, col)
		y += 34 * s


func _draw_picker(x: float, y: float) -> void:
	var w := 150 * s
	var h := 84 * s
	var gap := 8 * s
	_label("CHOOSE YOUR BIKE", x, y - 30 * s, 0.8, ACCENT)
	for i in Catalog.BIKES.size():
		var px := x + i * (w + gap)
		var mine := bike.model == i
		draw_rect(Rect2(px, y, w, h + 26 * s), Color(0.02, 0.025, 0.035, 0.85 if mine else 0.55))
		draw_texture_rect(_cards[i], Rect2(px, y, w, h), false)
		draw_rect(Rect2(px, y + h + 22 * s, w, 4 * s), ACCENT if mine else Color(1, 1, 1, 0.15))
		_label(Catalog.BIKES[i].name, px + 8 * s, y + h + 2 * s, 0.6, ACCENT if mine else Color.WHITE)
		_hits.append([Rect2(px, y, w, h + 26 * s), "Bike%d" % i])
	_label("Bike: %s. %s" % [Catalog.BIKES[maxi(bike.model, 0)].credit, Catalog.RIDER_CREDIT], x, y + h + 32 * s, 0.5, MUTED)


func _draw_minimap(order: Array, x: float, y: float, sz: float) -> void:
	if _outline_of != track:
		_outline_of = track
		_outline.clear()
		for i in 128:
			var p: Vector3 = track.frame(track.length * i / 128.0)[0]
			_outline.append(Vector2(p.x, p.z))
		_bounds = Rect2(_outline[0], Vector2.ZERO)
		for p in _outline:
			_bounds = _bounds.expand(p)
	var k := (sz - 24 * s) / maxf(_bounds.size.x, _bounds.size.y)
	var off := Vector2(x, y) + (Vector2(sz, sz) - _bounds.size * k) * 0.5
	var map := func(p: Vector2) -> Vector2: return off + (p - _bounds.position) * k
	_panel(x, y, sz, sz)
	var pts := PackedVector2Array()
	for p in _outline:
		pts.append(map.call(p))
	pts.append(pts[0])
	draw_polyline(pts, Color(0, 0, 0, 0.8), 7 * s)
	draw_polyline(pts, Color(0.75, 0.75, 0.78), 3 * s)
	var start: Vector2 = pts[0]
	draw_rect(Rect2(start - Vector2(3, 6) * s, Vector2(6, 12) * s), Color.WHITE)
	for id in order:
		var r: Dictionary = Net.riders[id]
		var dot: Vector2 = map.call(Vector2(r.pos.x, r.pos.z))
		if id == Net.my_id():
			draw_circle(dot, 8 * s, Color.WHITE)
		draw_circle(dot, 5.5 * s, Catalog.color(r.number))


func _draw_speedometer(kmh: float, c: Vector2, r: float) -> void:
	# 270-degree dial from 0 to 140 km/h, starting bottom-left and sweeping clockwise.
	var dir := func(k: float) -> Vector2:
		var a := deg_to_rad(135.0 + 270.0 * clampf(k / 140.0, 0, 1))
		return Vector2(cos(a), sin(a))
	draw_circle(c, r + 14 * s, Color(0.01, 0.012, 0.02, 0.7))
	var k := 0.0
	while k < 140:
		var col := Color(0.9, 0.1, 0.05) if k >= 115 else (ACCENT if k < kmh else Color(0.3, 0.3, 0.32))
		draw_line(c + dir.call(k) * r, c + dir.call(k + 2) * r, col, 5 * s)
		k += 2
	for t in range(0, 141, 10):
		var major := t % 20 == 0
		var d: Vector2 = dir.call(t)
		draw_line(c + d * (r - (16 if major else 9) * s), c + d * (r - 4 * s), Color.WHITE, (2.5 if major else 1.5) * s)
		if t % 40 == 0:
			_label(str(t), c.x + d.x * (r - 36 * s) - 12 * s, c.y + d.y * (r - 36 * s) - 12 * s, 0.75, MUTED)
	var n: Vector2 = dir.call(kmh)
	draw_line(c - n * 12 * s, c + n * (r - 10 * s), Color(1, 0.15, 0.05), 4 * s)
	draw_circle(c, 9 * s, Color(0.85, 0.85, 0.85))
	var digits := str(roundi(kmh))
	_label(digits, c.x - digits.length() * 11 * s, c.y + r * 0.3 - 6 * s, 1.5)
	_label("km/h", c.x - 20 * s, c.y + r * 0.3 + 34 * s, 0.75, MUTED)


## Phone buttons: steer arrows, brake and gas pedals, and a boot for kick. Points are in units of the radius.
func _draw_pad(i: int, c: Vector2, r: float, down: bool, ready := true) -> void:
	var tint: Color = [Color(1, 1, 1), Color(1, 1, 1), Color(0.95, 0.2, 0.15), Color(0.25, 0.9, 0.3), Color(1, 0.6, 0.1)][i]
	if not ready:
		tint.a = 0.4  # waiting for the start: visible, clearly not live yet
	draw_circle(c, r, Color(0.02, 0.025, 0.035, 0.6 if down else 0.4))
	draw_arc(c, r - 3 * s, 0, TAU, 48, Color(tint, (0.9 if down else 0.55) * tint.a), 5 * s, true)
	var shape := func(pts: Array, col: Color) -> void:
		var poly := PackedVector2Array()
		for q in pts:
			poly.append(c + q * r)
		draw_colored_polygon(poly, col)
	var ink := Color(tint, (1.0 if down else 0.85) * tint.a)
	match i:
		0, 1:  # arrow
			var f := -1.0 if i == 0 else 1.0
			shape.call([Vector2(0.45 * f, 0), Vector2(-0.1 * f, -0.45), Vector2(-0.1 * f, -0.18), Vector2(-0.45 * f, -0.18),
				Vector2(-0.45 * f, 0.18), Vector2(-0.1 * f, 0.18), Vector2(-0.1 * f, 0.45)], ink)
		2, 3:  # pedal: wide and short for the brake, tall for the gas, with grip ridges
			var w := 0.5 if i == 2 else 0.36
			var h := 0.36 if i == 2 else 0.52
			draw_rect(Rect2(c + Vector2(-w, -h) * r, Vector2(2 * w, 2 * h) * r), ink)
			var ridges := 4 if i == 2 else 5
			for k in ridges:
				var y := -h + (k + 0.75) * (2 * h) / (ridges + 0.5)
				draw_line(c + Vector2(-w + 0.08, y) * r, c + Vector2(w - 0.08, y) * r, Color(0, 0, 0, 0.55), 3 * s)
			_label("BRAKE" if i == 2 else "GAS", c.x - (0.36 if i == 2 else 0.22) * r, c.y + (h + 0.06) * r, 0.55, ink)
		4:  # boot kicking forward, with speed lines
			shape.call([Vector2(-0.35, -0.55), Vector2(0.0, -0.55), Vector2(0.0, 0.05), Vector2(0.45, 0.12), Vector2(0.55, 0.3),
				Vector2(0.5, 0.4), Vector2(-0.35, 0.4)], ink)
			draw_rect(Rect2(c + Vector2(-0.38, 0.4) * r, Vector2(0.92, 0.1) * r), Color(0.1, 0.1, 0.1, 0.9))
			for k in 3:
				var y := -0.3 + k * 0.25
				draw_line(c + Vector2(-0.8, y) * r, c + Vector2(-0.5, y) * r, ink, 4 * s)


# ---------------------------------------------------------------- input
func _pads() -> Array[Rect2]:
	var b := size.y * 0.2
	var m := size.y * 0.04
	var y := size.y - m - b
	var xs := [m, 2 * m + b, size.x - 2 * (m + b), size.x - m - b]
	var out: Array[Rect2] = []
	for x in xs:
		out.append(Rect2(x, y, b, b))
	out.append(Rect2(xs[3], y - m - b, b, b))  # KICK above GAS
	return out


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:  # phone pads: left, right, brake, gas
		if event is InputEventScreenTouch and event.pressed and _pads()[4].has_point(event.position):
			touch_kick = true
		if event is InputEventScreenTouch and not event.pressed:
			_touches.erase(event.index)
		else:
			_touches[event.index] = event.position
		var pads := _pads()
		touch_steer = 0.0
		touch_throttle = 0.0
		for p in _touches.values():
			touch_steer += float(pads[1].has_point(p)) - float(pads[0].has_point(p))
			touch_throttle += float(pads[3].has_point(p)) - float(pads[2].has_point(p))
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_back()
		return
	if Net.home and screen == "profile" and event is InputEventKey and event.pressed and not event.echo:  # rider name
		if event.keycode == KEY_BACKSPACE:
			Net.player_name = Net.player_name.left(-1)
			Profile.set_rider("name", Net.player_name)
		elif event.unicode >= 32 and event.unicode < 127 and Net.player_name.length() < 14:
			var ch := char(event.unicode).to_upper()
			if ch == " " or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
				Net.player_name += ch
				Profile.set_rider("name", Net.player_name)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	for hit in _hits:
		if (hit[0] as Rect2).has_point(event.position):
			_click(hit[1])
			accept_event()
			return


func _click(id: String) -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		if id == "Name":
			DisplayServer.virtual_keyboard_show(Net.player_name)
			return
		DisplayServer.virtual_keyboard_hide()
	match id:
		"Back": _back()
		"Exit": get_tree().quit()
		"Solo": Net.play_solo()
		"HostRoom": Net.host()
		"FindRooms":
			screen = "join"
			Net.find_rooms()
		"Search":
			if not OS.has_feature("web"):
				Net.find_rooms()
			if Net.online_ready():
				Net.find_online()
		"JoinWifi": Net.join_ip(Net.wifi_host, "the Wi-Fi race")
		"HostOnline": Net.host_online()
		"FindOnline":
			screen = "join"
			Net.find_online()
		"Leave": Net.leave()
		"Quit":
			if Time.get_ticks_msec() / 1000.0 < _quit_armed_until:
				_quit_armed_until = 0.0
				screen = ""
				_sync_pause()  # unfreeze before leaving resets the clock
				Net.leave()
			else:
				_quit_armed_until = Time.get_ticks_msec() / 1000.0 + 3.0
		"Pause": screen = "pause"
		"Resume": screen = ""
		"Start":
			screen = ""
			_sync_pause()  # unfreeze before the new race reads the clock
			Net.start_race()
		"TrackPrev": Net.set_track(Net.track_id - 1)
		"TrackNext": Net.set_track(Net.track_id + 1)
		"LapsDown": Net.set_laps(Net.laps - 1)
		"LapsUp": Net.set_laps(Net.laps + 1)
		"TimePrev": Net.set_tod(Net.tod - 1)
		"TimeNext": Net.set_tod(Net.tod + 1)
		_:
			if id.begins_with("Nav:"):
				screen = id.substr(4)
			elif id.begins_with("Room"):
				Net.join_listed(id.substr(4).to_int())
			elif id.begins_with("Bike"):
				Net.bike_model = id.substr(4).to_int()
				Profile.set_rider("bike", Net.bike_model)
