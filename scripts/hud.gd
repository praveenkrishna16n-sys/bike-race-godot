extends UiKit
## Everything on screen: home, rooms to join, garage, profile, lobby, the race with its start lights, results, pause
## menu and phone touch pads. What a button or a plate looks like is in ui_kit.gd.

var bike: Bike
var score: Score
var track: Track
var touch_throttle := 0.0
var touch_steer := 0.0
var touch_kick := false  # the KICK pad was tapped this frame; main clears it
var screen := "main"  # which menu screen: main, play, join, garage, profile at home; "", garage or pause in a room

var _was_home := true
var _page := ""        # what is on screen now; a new page fades in
var _since := 0.0      # seconds it has been there
var _edge := 24.0      # free space left and right: more beside a phone's camera hole
var _quit_armed_until := 0.0  # QUIT RACE was tapped once; a second tap before this time quits
var _paused_at := 0.0  # solo pause began at this real time; the race clock skips the paused stretch
var _cards: Array[Texture2D] = []
var _maps := {}        # track -> its outline from above
var _points := 0       # the profile, read once per page
var _bests := []
var _lights_heard := 0
var _lap_seen := 0
var _lap_shown := 0.0  # real time the lap banner appeared
var _beep := AudioStreamPlayer.new()
var _go := AudioStreamPlayer.new()
var _touches := {}  # finger index -> position


func _ready() -> void:
	super()
	process_mode = Node.PROCESS_MODE_ALWAYS  # the pause menu works while the solo race is frozen
	for b in Catalog.BIKES:
		_cards.append(load("res://assets/ui/T_Bike_%s.png" % b.id))
	_beep.stream = load("res://assets/sounds/S_Beep.wav")
	_go.stream = load("res://assets/sounds/S_Go.wav")
	add_child(_beep)
	add_child(_go)


func _process(dt: float) -> void:
	_since += dt
	super(dt)


static func _real() -> float:
	return Time.get_ticks_msec() / 1000.0


## Riders are on the road (or the start lights are on), as opposed to waiting in the lobby or reading results.
func _racing() -> bool:
	return not Net.home and (Net.phase == Net.Phase.COUNTDOWN or Net.phase == Net.Phase.RACING)


func _draw() -> void:
	_hits.clear()
	if size.y < 10:  # before the first layout pass
		return
	_sync_pause()
	if OS.has_feature("web") and _touch_device and size.y > size.x:
		_draw_upright()
		return
	if Net.home != _was_home:  # entered or left a room
		_was_home = Net.home
		screen = "main" if Net.home else ""
	if screen == "garage" and _racing():  # the host started: straight to the race
		screen = ""
	var me := Net.me()
	var done: bool = not Net.home and not me.is_empty() and (me.finish >= 0 or Net.phase == Net.Phase.FINISHED)
	var page := "%s %s %s" % [Net.home, screen, "results" if done else ("race" if _racing() else "lobby")]
	if page != _page:
		_page = page
		_since = 0.0
		_edge = 24.0 + _camera_hole()
		_points = Profile.total_points()
		_bests = range(Track.TRACKS.size()).map(Profile.best_lap)
	fade = smoothstep(0.0, 0.28, _since)
	slide = -30.0 * (1.0 - fade)
	if Net.home:
		match screen:
			"play": _draw_play()
			"join": _draw_join()
			"garage": _draw_garage()
			"profile": _draw_profile()
			_: _draw_main()
	elif screen == "garage":
		_draw_garage()
	elif done:
		_draw_results()
	elif _racing():
		_draw_race(me)
	elif not me.is_empty():
		_draw_lobby()
	if _touch_device and not Net.home and screen == "":  # there from the lobby on, so phone riders know their controls; dimmed until they work
		var pads := _pads()
		for i in 5:
			_draw_pad(i, pads[i], Net.can_ride() and _touches.values().any(func(p): return pads[i].has_point(p)), Net.can_ride())
	if screen == "pause":
		_draw_pause()
	if not Net.status.is_empty():
		var w := plain.get_string_size(Net.status, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 44
		var x := (size.x - w) / 2.0
		_box(x, size.y - 62, w, 38, Color(INK, 0.86), 3, LEAN)
		_text(Net.status, x + 22, size.y - 43, 17, ACCENT)
	if _focus != "" and not _hits.any(func(h: Array) -> bool: return h[1] == _focus):  # a new screen: keys start at its first button
		_focus = ""
		_move_focus(Vector2.DOWN)


## How far a phone's camera hole or rounded corner reaches in from the sides.
static func _camera_hole() -> float:
	if not OS.has_feature("mobile"):
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	var all := DisplayServer.window_get_size()
	return maxf(safe.position.x, all.x - safe.end.x) * 720.0 / maxf(all.y, 1.0) if safe.size.x > 0 else 0.0


## A phone browser held upright: the game needs landscape.
func _draw_upright() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var c := size / 2.0
	var k := size.x / 720.0
	draw_rect(Rect2(c.x - 70 * k, c.y - 190 * k, 140 * k, 240 * k), PAPER, false, 8 * k)
	draw_arc(c + Vector2(0, -70 * k), 170 * k, -PI * 0.15, PI * 0.35, 24, ACCENT, 10 * k, true)
	_text("TURN YOUR PHONE SIDEWAYS", c.x, c.y + 160 * k, 62 * k, PAPER, sport_lean, 1)
	_text("The race needs landscape", c.x, c.y + 220 * k, 28 * k, MUTED, plain, 1)


# ---------------------------------------------------------------- home
## MAIN -> RACE (solo, host, find) -> RACES TO JOIN, plus GARAGE and PROFILE, over the grid in the world behind.
## BACK (button, Esc, phone back gesture) goes up one screen.
func _backdrop(reach := 0.62) -> void:
	_shade(Rect2(0, 0, size.x * reach, size.y), Color(INK, 0.9), Color(INK, 0.0))
	_shade(Rect2(0, size.y - 220, size.x, 220), Color(INK, 0.0), Color(INK, 0.75), true)


func _header(title: String) -> void:
	var x := _edge + 40
	_button("Back", "BACK", x, 40, 128, 46, "back")
	_text(title, x + 164, 64, 66, PAPER, sport_lean)
	_chequer(x + 166, 98, 26, 7)


func _draw_main() -> void:
	_backdrop()
	var x := _edge + 40
	_box(x + 12, 58, 84, 34, ACCENT, 2, LEAN)
	_text("LAN", x + 54, 75, 30, INK, sport_lean, 1)
	_text("BIKE RACE", x, 150, 136, PAPER, sport_lean)
	_chequer(x - 6, 208, 40, 9)
	_text("A motorcycle race for friends on the same Wi-Fi", x, 252, 19, MUTED)
	var y := 300.0
	var items := [["Nav:play", "RACE", "flag", "Alone, on Wi-Fi or online"], ["Nav:garage", "GARAGE", "wheel", "Six bikes, each with its own strengths"],
		["Nav:profile", "PROFILE", "rider", "Your name, points and best laps"]]
	if not OS.has_feature("web"):  # a browser tab is closed by the browser
		items.append(["Exit", "QUIT GAME", "power", ""])
	for item: Array in items:
		var h := 72.0 if item[3] != "" else 54.0
		_button(item[0], item[1], x, y, 400, h, item[2], item[3], item == items[0])
		y += h + 12
	# Rider card: who you are and what you ride.
	var w := 430.0
	x = size.x - w - _edge - 40
	y = size.y - 164
	_card(x, y, w, 116)
	_helmet(x + 62, y + 58, 34, Catalog.color(Net.NUMBERS[0]))
	_text(Net.player_name, x + 118, y + 42, 38, PAPER, sport)
	_text(Catalog.BIKES[Net.bike_model].name, x + 118, y + 78, 17, ACCENT)
	_text(str(_points), x + w - 24, y + 42, 38, PAPER, sport, 2)
	_text("points", x + w - 24, y + 78, 15, MUTED, plain, 2)


func _draw_play() -> void:
	_backdrop()
	_header("RACE")
	var x := _edge + 40
	var y := 140.0
	var rows := [["Solo", "PLAY SOLO", "play", "Ride alone: tracks, records and your ghost lap"]]
	if not OS.has_feature("web"):
		rows.append(["HostRoom", "HOST ON WI-FI", "wifi", "Start a race; friends on this Wi-Fi join it"])
		rows.append(["FindRooms", "FIND ON WI-FI", "search", "Join a race hosted on this Wi-Fi"])
	elif not Net.wifi_host.is_empty():  # loaded from a host's address: its race is right here
		rows.append(["JoinWifi", "JOIN THE WI-FI RACE", "wifi", "The race this page came from"])
	if Net.online_ready():
		rows.append(["HostOnline", "HOST ONLINE", "globe", "Start a race anyone can join by its code"])
		rows.append(["FindOnline", "FIND ONLINE", "search", "Join a race hosted online"])
	for r: Array in rows:
		_button(r[0], r[1], x, y, 480, 76, r[2], r[3], r == rows[0])
		y += 88
	if OS.has_feature("web") and Net.wifi_host.is_empty():  # browsers can't search the Wi-Fi themselves
		_text("Wi-Fi race? Open the address shown in the host's lobby", x, y + 14, 16, MUTED)


func _draw_join() -> void:
	_backdrop(1.0)
	_header("RACES TO JOIN")
	var searching: bool = Net.searching or Net.searching_online
	var x := _edge + 40
	var w := size.x - 2 * x
	_button("Search", "SEARCHING..." if searching else "SEARCH AGAIN", x + w - 250, 40, 250, 46, "search")
	var y := 140.0
	var list := Net.all_rooms()
	if list.is_empty():
		_card(x, y, w, 220)
		var c := Vector2(x + w / 2.0, y + 86)
		if searching:
			var a := _real() * 5.0
			draw_arc(c, 26, a, a + TAU * 0.7, 32, Color(ACCENT, fade), 5, true)
		else:
			_icon("flag", c.x, c.y, 24, MUTED)
		_text("Looking for races..." if searching else "No races found", c.x, y + 148, 32, PAPER, sport, 1)
		_text("Friends on the same Wi-Fi show up here" if searching else "Ask a friend to host one, then search again", c.x, y + 182, 16, MUTED, plain, 1)
	for i in mini(list.size(), 7):
		var room: Dictionary = list[i]
		_box(x, y, w, 66, Color(INK, 0.84), 3)
		_box(x, y, 5, 66, ACCENT)
		_icon("globe" if room.online else "wifi", x + 42, y + 33, 14, PAPER)
		_text(str(room.name).left(28), x + 78, y + 23, 28, PAPER, sport)
		_text(("Online, room %s" % room.code) if room.online else ("Wi-Fi, %s" % room.ip), x + 78, y + 48, 15, MUTED)
		_text("%d/%d" % [room.players, room.max], x + w - 208, y + 23, 28, PAPER, sport, 1)
		_text("riders", x + w - 208, y + 48, 15, MUTED, plain, 1)
		if room.players < room.max:
			_button("Room%d" % i, "JOIN", x + w - 146, y + 9, 128, 48, "", "", i == 0)
		else:
			_text("FULL", x + w - 82, y + 33, 26, MUTED, sport, 1)
		y += 74


func _draw_garage() -> void:
	_backdrop(0.5)
	_header("GARAGE")
	var x := _edge + 40
	var y := 138.0
	var b: Dictionary = Catalog.BIKES[Net.bike_model]
	_card(x, y, 430, 268)
	_text(b.name.to_upper(), x + 24, y + 48, 52, PAPER, sport_lean)
	_text(b.motor, x + 26, y + 88, 18, ACCENT)
	y += 128
	# Meters from the slowest to the best of the six, so the differences are easy to see.
	for row: Array in [["Top speed", b.top, 88.0, 118.0, "%d km/h" % b.top], ["Pull", b.torque, 0.75, 1.15, "%d%%" % roundi(b.torque * 100)],
			["Handling", b.handling, 0.75, 1.22, "%d%%" % roundi(b.handling * 100)]]:
		_text(row[0], x + 26, y, 16, MUTED)
		var lit := clampf((row[1] - row[2]) / (row[3] - row[2]), 0.08, 1.0) * 14.0 * smoothstep(0.0, 0.6, _since)
		for i in 14:
			_box(x + 122 + i * 14, y - 8, 10, 16, ACCENT if i < lit else Color(1, 1, 1, 0.12), 0, LEAN)
		_figures(row[4], x + 406, y, 24, PAPER, sport, 2)
		y += 44
	# The six bikes along the bottom.
	var n := Catalog.BIKES.size()
	var w := minf((size.x - 2 * x - (n - 1) * 12) / n, 210.0)
	y = size.y - 188
	for i in n:
		var id := "Bike%d" % i
		var k := _heat(id)
		var mine := Net.bike_model == i
		_hits.append([Rect2(x, y, w, 134), id])
		_box(x, y - 6 * k, w, 134, Color(INK, 0.9).lerp(Color(0.13, 0.15, 0.2), k), 4, 0.0, ACCENT if mine else Color(1, 1, 1, 0.1 + 0.5 * k), 3 if mine else 1)
		if mine:
			_glow(x + w / 2.0, y + 52, w * 0.52, Color(ACCENT, 0.3))
		draw_texture_rect(_cards[i], Rect2(x + slide + w / 2.0 - 84, y + 4 - 6 * k, 168, 94.5), false, Color(1, 1, 1, fade))
		_text(Catalog.BIKES[i].name, x + w / 2.0, y + 114 - 6 * k, 24, ACCENT if mine else PAPER, sport, 1)
		if _focus == id:
			_box(x - 5, y - 5, w + 10, 144, Color.TRANSPARENT, 6, 0.0, PAPER)
		x += w + 12
	_text("Bike model: %s. %s" % [b.credit, Catalog.RIDER_CREDIT], _edge + 40, size.y - 30, 13, MUTED)


func _draw_profile() -> void:
	_backdrop(0.9)
	_header("PROFILE")
	var x := _edge + 40
	var w := 430.0
	_card(x, 138, w, 170)
	_text("Rider name  (%s to change it)" % ("tap" if _touch_device else "type"), x + 24, 172, 16, MUTED)
	var k := _heat("Name")
	_hits.append([Rect2(x + 24, 196, w - 48, 72), "Name"])  # phones: opens the on-screen keyboard
	_box(x + 24, 196, w - 48, 72, Color(1, 1, 1, 0.07 + 0.06 * k), 3, 0.0, Color(ACCENT, 0.6 + 0.4 * k), 2)
	_text(Net.player_name + ("|" if fmod(_real(), 1.0) < 0.5 else ""), x + 44, 233, 44, PAPER, sport)
	_card(x, 324, w, 128)
	_text("Career points", x + 24, 358, 16, MUTED)
	_figures(str(_points), x + 24, 408, 68, ACCENT, sport_lean)
	x += w + 24
	w = 460.0
	for t in Track.TRACKS.size():
		var y := 138.0 + t * 106
		_card(x, y, w, 94)
		_map(t, Rect2(x + 18, y + 14, 104, 68), 2.5)
		_text(Track.TRACKS[t].name.to_upper(), x + 144, y + 34, 30, PAPER, sport)
		_text("best lap", x + 144, y + 66, 15, MUTED)
		if _bests[t] > 0:
			_figures(_clock(_bests[t]), x + w - 24, y + 48, 40, PURPLE, sport, 2)
		else:
			_text("no lap yet", x + w - 24, y + 48, 17, MUTED, plain, 2)


# ---------------------------------------------------------------- in a room, between races
func _draw_lobby() -> void:
	_shade(Rect2(0, 0, size.x * 0.5, size.y), Color(INK, 0.55), Color(INK, 0.0))
	var x := _edge
	var w := 470.0
	var ids := Net.riders.keys()
	ids.sort_custom(func(a, b): return Net.riders[a].number < Net.riders[b].number)
	var rows := ceili(ids.size() / 2.0)
	var link := WebHost.address() if Net.web_host._server.is_listening() else ""
	_card(x, 20, w, 304 + 34 * rows + (42 if link else 0))
	_text("RACE LOBBY", x + 24, 62, 46, PAPER, sport_lean)
	_text(Net.room_name.left(24), x + w - 24, 54, 16, ACCENT, plain, 2)
	_text("%d of %d riders" % [ids.size(), Net.MAX_RIDERS], x + w - 24, 76, 15, MUTED, plain, 2)
	# The host (or solo rider) chooses, everyone else sees the choice.
	var pick: bool = Net.is_host() or Net.solo
	_box(x + 24, 102, 158, 118, Color(1, 1, 1, 0.05), 3)
	_map(Net.track_id, Rect2(x + 36, 112, 134, 98), 3.5)
	_stepper("TrackPrev", "TrackNext", Track.TRACKS[Net.track_id].name.to_upper(), x + 206, 106, w - 232, pick)
	_text("Lap", x + 206, 172, 15, MUTED)
	_figures("%.2f km" % (track.length / 1000.0), x + 206, 200, 28)
	_text("Your best", x + 312, 172, 15, MUTED)
	if _bests[Net.track_id] > 0:
		_figures(_clock(_bests[Net.track_id]), x + 312, 200, 28, PURPLE)
	else:
		_text("none yet", x + 312, 200, 17)
	_text("Laps", x + 24, 256, 16, MUTED)
	_stepper("LapsDown", "LapsUp", str(Net.laps), x + 76, 235, 136, pick, ["minus", "plus"])
	_text("Time", x + 232, 256, 16, MUTED)
	_stepper("TimePrev", "TimeNext", Track.TIMES[Net.tod].name.to_upper(), x + 286, 235, 158, pick)
	for i in ids.size():
		var r: Dictionary = Net.riders[ids[i]]
		var mine: bool = ids[i] == Net.my_id()
		var rx := x + 24 + (i % 2) * (w - 40) / 2.0
		var y := 316.0 + int(i / 2.0) * 34
		_helmet(rx + 11, y, 11, Catalog.color(r.number))
		_text(str(r.number), rx + 32, y, 22, ACCENT if mine else PAPER, sport)
		_text(r.name, rx + 58, y, 16, ACCENT if mine else PAPER)
	if link:  # friends without the app join from any browser on this Wi-Fi
		var y := 316.0 + rows * 34 + 8
		_icon("globe", x + 35, y, 10, MUTED)
		_text("Friends can join in a browser: " + link, x + 56, y, 15, MUTED)
	_room_buttons("START RACE")
	if not _touch_device:
		x = _edge
		var y := size.y - 42
		for hint: Array in [[["W", "S"], "throttle, brake"], [["A", "D"], "steer"], [["SPACE"], "kick"], [["ESC"], "pause"]]:
			for key: String in hint[0]:
				x = _key(key, x, y)
			x += _text(hint[1], x + 4, y, 16, PAPER, plain, 0, 6) + 30


## Top right between races: start, change bike, leave.
func _room_buttons(start: String) -> void:
	var w := 290.0
	var x := size.x - w - _edge
	if Net.is_host():
		_button("Start", start, x, 20, w, 72, "flag", "", true)
	else:
		_box(x, 20, w, 72, Color(INK, 0.84), 3, LEAN)
		draw_arc(Vector2(x + 44, 56), 13, _real() * 4.0, _real() * 4.0 + TAU * 0.7, 24, Color(ACCENT, fade), 3, true)
		_text("Waiting for the host", x + 74, 56, 18)
	_button("Nav:garage", "CHANGE BIKE", x, 102, w, 54, "wheel")
	_button("Leave", "MAIN MENU" if Net.solo else ("CLOSE ROOM" if Net.is_host() else "LEAVE ROOM"), x, 166, w, 54, "door")


## Winner's time, everyone else's gap to it, and best laps (the fastest of all in purple).
func _draw_results() -> void:
	_shade(Rect2(0, 0, size.x * 0.7, size.y), Color(INK, 0.8), Color(INK, 0.0))
	var order := Net.standings()
	var place := order.find(Net.my_id()) + 1
	var x := _edge
	var w := 620.0
	var title := "FINISHED" if order.size() == 1 else ("YOU WIN!" if place == 1 else "%d%s PLACE" % [place, ["ST", "ND", "RD"][place - 1] if place < 4 else "TH"])
	_text(title, x + 4, 66, 84, ACCENT if place == 1 else PAPER, sport_lean)
	_text(Track.TRACKS[Net.track_id].name + ("  •  %d laps" % Net.laps if Net.laps > 1 else "  •  1 lap"), x + 6, 122, 17, MUTED)
	var y := 146.0
	_card(x, y, w, 54 + 44 * order.size())
	_text("time", x + w - 176, y + 28, 15, MUTED, plain, 2)
	_text("best lap", x + w - 24, y + 28, 15, MUTED, plain, 2)
	var fastest := INF
	for id in order:
		if Net.riders[id].best > 0:
			fastest = minf(fastest, Net.riders[id].best)
	var winner: float = Net.riders[order[0]].finish
	y += 70
	for i in order.size():
		var r: Dictionary = Net.riders[order[i]]
		var mine: bool = order[i] == Net.my_id()
		var medal: Color = [Color(1, 0.78, 0.1), Color(0.8, 0.82, 0.86), Color(0.8, 0.5, 0.25)][i] if i < 3 else Color(1, 1, 1, 0.12)
		if mine:
			_box(x + 12, y - 20, w - 24, 40, Color(ACCENT, 0.16), 3)
		_box(x + 24, y - 15, 34, 30, medal, 2, LEAN)
		_text(str(i + 1), x + 41, y, 26, INK if i < 3 else PAPER, sport, 1)
		_helmet(x + 86, y, 12, Catalog.color(r.number))
		_text(str(r.number), x + 112, y, 24, MUTED, sport)
		_text(r.name, x + 144, y, 20, ACCENT if mine else PAPER)
		if r.finish < 0:
			_text("racing", x + w - 176, y, 17, MUTED, plain, 2)
		else:
			_figures(_clock(r.finish) if i == 0 else "+%.2f" % (r.finish - winner), x + w - 176, y, 26, PAPER, sport, 2)
		if r.best > 0:
			_figures(_clock(r.best), x + w - 24, y, 26, PURPLE if r.best == fastest else MUTED, sport, 2)
		y += 44
	y += 2
	_card(x, y, w, 74)
	_text("Your points", x + 24, y + 38, 17, MUTED)
	_figures(str(score.points), x + 128, y + 38, 44, ACCENT, sport_lean)
	if _bests[Net.track_id] > 0:
		_text("Your record here", x + w - 126, y + 38, 17, MUTED, plain, 2)
		_figures(_clock(_bests[Net.track_id]), x + w - 24, y + 38, 28, PURPLE, sport, 2)
	for p in score.popups:  # NEW BEST LAP and friends still show on the results
		if p.big:
			_banner(p.text, PURPLE, _real() - p.t, size.y * 0.72)
	_room_buttons("RACE AGAIN")


# ---------------------------------------------------------------- the race
func _draw_race(me: Dictionary) -> void:
	_draw_speed()
	var order := Net.standings()
	var to_go: float = Net.start_time - Net.now()
	var x := _edge
	var dark := Color(INK, 0.78)
	if me.is_empty():
		return
	# Place, lap and time.
	_box(x, 20, 112, 72, ACCENT, 3, LEAN)
	var w := _text(str(me.grid if to_go > 0 else order.find(Net.my_id()) + 1), x + 22, 57, 70, INK, sport_lean)
	_text("/%d" % order.size(), x + 24 + w, 67, 34, Color(INK, 0.7), sport_lean)
	_box(x + 116, 20, 92, 72, dark, 3, LEAN)
	_text("LAP", x + 138, 40, 18, MUTED, sport)
	w = _text(str(clampi(me.lap, 1, Net.laps)), x + 132, 68, 40, PAPER, sport)
	_text("/%d" % Net.laps, x + 134 + w, 71, 26, MUTED, sport)
	_box(x + 212, 20, 164, 72, dark, 3, LEAN)
	_text("TIME", x + 234, 40, 18, MUTED, sport)
	_figures(_clock(maxf(0.0, -to_go)), x + 229, 68, 38)
	if me.best > 0:
		_box(x + 212, 96, 164, 28, dark, 2, LEAN)
		_text("BEST", x + 230, 110, 17, PURPLE, sport)
		_figures(_clock(me.best), x + 360, 110, 21, PAPER, sport, 2)
	if to_go > 0:
		order = Net.riders.keys()
		order.sort_custom(func(a, b): return Net.riders[a].grid < Net.riders[b].grid)
	if order.size() > 1:
		_draw_order(order, x, 98.0 if me.best <= 0 else 130.0, me)
	_draw_lights(to_go)
	if to_go < -1.3:  # once the lights are gone
		_draw_score()
		_draw_laps(me)
	_box(size.x - _edge - 56, 20, 52, 52, Color(INK, 0.6), 3, LEAN)
	_small("Pause", "pause", size.x - _edge - 56, 20, 52)
	var side := 176.0
	_draw_minimap(order, Rect2(size.x - _edge - side, 88, side, side))
	if _touch_device:  # above the brake, clear of thumbs and bike
		_draw_dial(_pads()[2].get_center() - Vector2(0, _pads()[2].size.y + 36), 58)
	else:
		_draw_dial(Vector2(size.x - _edge - 118, size.y - 124), 96)


## The running order (or the starting grid): everyone's gap to you in metres.
func _draw_order(order: Array, x: float, y: float, me: Dictionary) -> void:
	for i in order.size():
		var r: Dictionary = Net.riders[order[i]]
		var mine: bool = order[i] == Net.my_id()
		_box(x, y, 292, 29, Color(INK, 0.9 if mine else 0.62), 2, LEAN)
		_box(x, y, 6, 29, Catalog.color(r.number), 0, LEAN)
		_text(str(i + 1), x + 26, y + 15, 21, ACCENT if mine else PAPER, sport, 1)
		_text(str(r.number), x + 56, y + 15, 19, MUTED, sport, 1)
		_text(r.name, x + 76, y + 15, 16, ACCENT if mine else PAPER)
		if r.finish >= 0:
			_figures(_clock(r.finish), x + 278, y + 15, 19, MUTED, sport, 2)
		elif not mine and Net.phase == Net.Phase.RACING:
			_figures("%+d" % roundi(r.progress - me.progress), x + 262, y + 15, 19, MUTED, sport, 2)
			_text("m", x + 278, y + 15, 14, MUTED, plain, 2)
		y += 32


## Three red lamps, then green and GO.
func _draw_lights(to_go: float) -> void:
	if to_go > 0:
		var lit := int(to_go <= 3.0) + int(to_go <= 2.0) + int(to_go <= 1.0)
		if lit > _lights_heard:
			_beep.play()
		_lights_heard = lit
	elif _lights_heard < 4:
		_lights_heard = 4
		_go.play()
	if to_go < -1.3:
		return
	var a := 1.0 - smoothstep(0.7, 1.3, -to_go)
	var x := size.x / 2.0
	var y := 118.0 - 60.0 * (1.0 - a)
	_box(x - 152, y - 52, 304, 104, Color(INK, 0.92 * a), 14, 0.0, Color(1, 1, 1, 0.16 * a), 2)
	for i in 3:
		var at := Vector2(x + (i - 1) * 96, y)
		var on := to_go <= 3.0 - i
		var c := GREEN if to_go <= 0 else RED
		draw_circle(at, 39, Color(0, 0, 0, a), true, -1, true)
		draw_circle(at, 34, Color(c if on else Color(0.14, 0.05, 0.05), a), true, -1, true)
		if on:
			_glow(at.x, at.y, 96, Color(c, 0.75 * a))
			_glow(at.x - 8, at.y - 10, 20, Color(1, 1, 1, 0.7 * a))
	if to_go <= 0:
		var grow := 1.0 + 0.7 * exp(to_go * 9.0)  # slams in, then holds
		_text("GO!", x, size.y * 0.42, 190, Color(GREEN, a), sport_lean, 1, 14, grow)


## A line across the middle that slides in, stays a moment and leaves: a new lap, a record.
func _banner(t: String, c: Color, age: float, y: float) -> void:
	var a := smoothstep(0.0, 0.18, age) * (1.0 - smoothstep(1.3, 1.6, age))
	if a <= 0:
		return
	var w := sport_lean.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 58).x + 110
	var x := size.x / 2.0 - 260.0 * pow(1.0 - smoothstep(0.0, 0.3, age), 2.0)
	_box(x - w / 2.0, y - 38, w, 76, Color(INK, 0.86 * a), 3, LEAN)
	_box(x - w / 2.0, y - 38, 8, 76, Color(c, a), 0, LEAN)
	_text(t, x, y, 58, Color(c, a), sport_lean, 1)


func _draw_laps(me: Dictionary) -> void:
	if me.lap != _lap_seen:
		_lap_seen = me.lap
		_lap_shown = _real() if me.lap > 1 else -9.0
	if Net.laps > 1:
		_banner("FINAL LAP" if me.lap == Net.laps else "LAP %d" % me.lap, ACCENT, _real() - _lap_shown, size.y * 0.27)


## Air rushing past the edges of the screen near the top speed.
func _draw_speed() -> void:
	var k := smoothstep(0.7, 1.0, absf(bike.speed) / Bike.TOP_SPEED)
	if k <= 0:
		return
	var c := Vector2(size.x * 0.5, size.y * 0.42)
	for i in 34:
		var turn := i * 2.399963  # evenly scattered
		var run := fposmod(_real() * (1.1 + fposmod(i * 0.37, 0.5)) + i * 0.618, 1.0)
		var way := Vector2(cos(turn), sin(turn) * 0.72)
		var from := size.x * lerpf(0.36, 0.66, run)
		draw_line(c + way * from, c + way * (from + 50.0 + 90.0 * run), Color(1, 1, 1, 0.13 * k * sin(run * PI)), 1.5, true)


## Points and combo at the top, event pop-ups rising beside the rider, and the slipstream tag.
func _draw_score() -> void:
	var x := size.x / 2.0
	var w := _figures(str(score.points), x, 46, 56, PAPER, sport_lean, 1, 8)
	_text("points", x, 82, 16, PAPER, plain, 1, 6)
	if score.combo > 1:
		_box(x + w / 2.0 + 20, 26, 58, 38, ACCENT, 3, LEAN)
		_text("x%d" % score.combo, x + w / 2.0 + 49, 45, 32, INK, sport_lean, 1)
	if bike.draft > 0.5:
		_box(x - 86, size.y * 0.63 - 17, 172, 34, Color(INK, 0.75), 3, LEAN)
		_text("SLIPSTREAM", x, size.y * 0.63, 26, Color(0.45, 0.88, 1), sport_lean, 1)
	var y := size.y * 0.47
	for i in range(score.popups.size() - 1, maxi(score.popups.size() - 4, -1), -1):  # beside the rider, the newest lowest
		var p: Dictionary = score.popups[i]
		var age: float = _real() - p.t
		if p.big:
			_banner(p.text, PURPLE, age, size.y * 0.27)
			continue
		var pop := 1.0 + 0.4 * exp(-age * 14.0)
		_text(p.text, x + 110, y - age * 34, 32, Color(ACCENT, clampf(1.6 - age, 0, 1)), sport_lean, 0, 7, pop)
		y -= 40


# ---------------------------------------------------------------- map, dial and pads
## A track from above, fitted into r: [outline, how to place a point of the world on it].
func _fit(t: int, r: Rect2) -> Array:
	if not _maps.has(t):
		var pts: Array = Track.TRACKS[t].points
		var n := pts.size()
		var line := PackedVector2Array()
		for i in n:  # the same curve the road follows
			for j in 10:
				line.append((pts[i] as Vector2).cubic_interpolate(pts[(i + 1) % n], pts[i - 1], pts[(i + 2) % n], j / 10.0))
		line.append(line[0])
		_maps[t] = line
	var box := Rect2(_maps[t][0], Vector2.ZERO)
	for p: Vector2 in _maps[t]:
		box = box.expand(p)
	var k := minf(r.size.x / box.size.x, r.size.y / box.size.y)
	var place := Transform2D(0.0, Vector2(k, k), 0.0, r.get_center() - box.get_center() * k)
	return [place * (_maps[t] as PackedVector2Array), place]


func _map(t: int, r: Rect2, wide: float) -> Array:
	r.position.x += slide
	var fit := _fit(t, r)
	draw_polyline(fit[0], Color(0, 0, 0, 0.7 * fade), wide * 2.6, true)
	draw_polyline(fit[0], Color(PAPER, fade), wide, true)
	var line: Vector2 = fit[0][0]
	draw_line(line - Vector2(0, wide * 2.4), line + Vector2(0, wide * 2.4), Color(ACCENT, fade), wide * 1.3)
	return fit


func _draw_minimap(order: Array, r: Rect2) -> void:
	_box(r.position.x, r.position.y, r.size.x, r.size.y, Color(INK, 0.5), 6)
	var place: Transform2D = _map(Net.track_id, r.grow(-18), 3.5)[1]
	order = order.duplicate()
	order.erase(Net.my_id())
	order.append(Net.my_id())  # you on top
	for id in order:
		var pos: Vector3 = Net.riders[id].pos
		var dot := place * Vector2(pos.x, pos.z)
		draw_circle(dot, 9 if id == Net.my_id() else 6.5, PAPER if id == Net.my_id() else INK, true, -1, true)
		draw_circle(dot, 6.5 if id == Net.my_id() else 5.0, Catalog.color(Net.riders[id].number), true, -1, true)


## Revs round the outside, speed in the middle, gear below.
func _draw_dial(c: Vector2, r: float) -> void:
	var k := r / 96.0
	_glow(c.x, c.y, r * 1.75, Color(INK, 0.8))
	draw_circle(c, r, Color(INK, 0.62), true, -1, true)
	var parts := 36
	var turn := deg_to_rad(250.0) / parts
	for i in parts:
		var a := deg_to_rad(145.0) + i * turn
		var hot := i >= parts * 0.8
		var on := i < bike.revs * parts
		var col: Color = (RED if hot else ACCENT.lerp(PAPER, 0.75 - i / float(parts))) if on else Color(RED if hot else PAPER, 0.3 if hot else 0.17)
		draw_arc(c, r * 1.04, a, a + turn * 0.62, 3, Color(col, col.a * fade), 13 * k, true)
	_figures(str(roundi(absf(bike.speed) * 3.6)), c.x, c.y - 8 * k, 84 * k, PAPER, sport_lean, 1)
	_text("km/h", c.x, c.y + 38 * k, maxf(17 * k, 13), MUTED, plain, 1)
	_box(c.x - 20 * k, c.y + 58 * k, 40 * k, 36 * k, ACCENT, 2, LEAN)
	_text(str(bike.gear + 1) if absf(bike.speed) > 0.5 else "N", c.x, c.y + 76 * k, 32 * k, INK, sport_lean, 1)


## Phone buttons: steer arrows, brake and gas pedals, and a boot for kick. Points are in units of the radius.
func _draw_pad(i: int, box: Rect2, down: bool, ready := true) -> void:
	var c := box.get_center()
	var r := box.size.x / 2.0
	var tint: Color = [PAPER, PAPER, RED, GREEN, ACCENT][i]
	var a := 1.0 if ready else 0.4  # waiting for the start: visible, clearly not live yet
	draw_circle(c, r, Color(INK, 0.42 * a + 0.1), true, -1, true)
	if down:
		_glow(c.x, c.y, r * 1.5, Color(tint, 0.6))
	draw_arc(c, r - 3, 0, TAU, 64, Color(tint, (1.0 if down else 0.6) * a), 4, true)
	var ink := Color(tint, (1.0 if down else 0.85) * a)
	match i:
		0, 1:
			var f := -1.0 if i == 0 else 1.0
			draw_polyline(PackedVector2Array([c + Vector2(-0.2 * f, -0.42) * r, c + Vector2(0.26 * f, 0) * r, c + Vector2(-0.2 * f, 0.42) * r]), ink, r * 0.2, true)
		2, 3:  # wide and short for the brake, tall for the gas, with grip ridges
			var w := 0.46 if i == 2 else 0.32
			var h := 0.3 if i == 2 else 0.46
			_box(c.x - w * r, c.y - (h + 0.1) * r, 2 * w * r, 2 * h * r, ink, 7)
			for j in 4:
				var y := c.y + (-h - 0.1 + (j + 0.75) * 2 * h / 4.5) * r
				draw_line(Vector2(c.x - (w - 0.1) * r, y), Vector2(c.x + (w - 0.1) * r, y), Color(INK, 0.6), 3)
			_text("BRAKE" if i == 2 else "GAS", c.x, c.y + 0.6 * r, 20, ink, sport, 1)
		4:  # a boot kicking forward, with speed lines
			_shape(Transform2D(0.0, Vector2(r, r), 0.0, c) * PackedVector2Array([Vector2(-0.3, -0.52), Vector2(0.05, -0.52), Vector2(0.05, 0.02),
				Vector2(0.48, 0.1), Vector2(0.58, 0.28), Vector2(0.55, 0.38), Vector2(-0.3, 0.38)]), ink)
			for j in 3:
				var y := c.y + (-0.3 + j * 0.24) * r
				draw_line(Vector2(c.x - 0.76 * r, y), Vector2(c.x - 0.46 * r, y), ink, 4, true)


# ---------------------------------------------------------------- pause
## Mid-race menu. Solo freezes the world and the clock; with friends the race goes on behind it.
func _draw_pause() -> void:
	_hits.clear()  # nothing behind it can be pressed
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.5 * fade))
	_shade(Rect2(0, 0, size.x * 0.6, size.y), Color(INK, 0.85 * fade), Color(INK, 0.0))
	var x := _edge + 40
	_text("PAUSED" if Net.solo else "RACE MENU", x, 196, 110, PAPER, sport_lean)
	_chequer(x - 4, 246, 34, 9)
	if not Net.solo:
		_text("The race goes on while this is open", x, 290, 18, MUTED)
	var y := 318.0
	_button("Resume", "RESUME", x, y, 400, 68, "play", "", true)
	y += 80
	if Net.is_host():
		_button("Start", "RESTART RACE", x, y, 400, 60, "again")
		y += 72
	var sure := _real() < _quit_armed_until
	_button("Quit", "PRESS AGAIN TO QUIT" if sure else "QUIT RACE", x, y, 400, 60, "door", "" if Net.solo or not Net.is_host() or sure else "This ends the race for everyone")


## Freeze a solo race while the pause menu is open; drop the menu once the race is over or left.
func _sync_pause() -> void:
	if screen == "pause" and not _racing():
		screen = "main" if Net.home else ""
	var want := screen == "pause" and Net.solo
	if want == get_tree().paused:
		return
	if want:
		_paused_at = _real()
	else:
		Net._clock_offset -= _real() - _paused_at  # the race clock skips the pause
	get_tree().paused = want


# ---------------------------------------------------------------- input
func _pads() -> Array[Rect2]:
	var b := size.y * 0.2
	var m := size.y * 0.04
	var y := size.y - m - b
	var left := _edge - 24.0 + m
	var out: Array[Rect2] = []
	for x: float in [left, left + m + b, size.x - left - m - 2 * b, size.x - left - b]:
		out.append(Rect2(x, y, b, b))
	out.append(Rect2(size.x - left - b, y - m - b, b, b))  # KICK above GAS
	return out


## One screen up: sub-screens to MAIN, the garage back to the lobby, the lobby out of the room. Mid-race it opens and
## closes the pause menu. On phones, back on MAIN closes the game.
func _back() -> void:
	if Net.home:
		if screen == "main" or screen == "":
			if OS.has_feature("mobile"):
				get_tree().quit()
		else:
			screen = "play" if screen == "join" else "main"
	elif screen == "garage":
		screen = ""
	elif _racing():
		screen = "" if screen == "pause" else "pause"
	else:
		Net.leave()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:  # Android back gesture
		_back()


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
		return
	var riding := _racing() and screen != "pause"
	if event.is_action_pressed("ui_cancel") or _pad(event, JOY_BUTTON_B) and not riding or _pad(event, JOY_BUTTON_START) and _racing():
		_back()
		return
	if Net.home and screen == "profile" and event is InputEventKey and event.pressed and not event.echo:  # rider name
		if event.keycode == KEY_BACKSPACE:
			Net.player_name = Net.player_name.left(-1)
			Profile.set_rider("name", Net.player_name)
			return
		if event.unicode >= 32 and event.unicode < 127:
			var ch := char(event.unicode).to_upper()
			if Net.player_name.length() < 14 and (ch == " " or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9")):
				Net.player_name += ch
				Profile.set_rider("name", Net.player_name)
			return
	if not riding and _navigate(event):
		get_viewport().set_input_as_handled()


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
			if _real() < _quit_armed_until:
				_quit_armed_until = 0.0
				screen = ""
				_sync_pause()  # unfreeze before leaving resets the clock
				Net.leave()
			else:
				_quit_armed_until = _real() + 3.0
		"Pause": screen = "pause"
		"Resume": screen = ""
		"Start":
			screen = ""
			_sync_pause()  # unfreeze before the new race reads the clock
			_lights_heard = 0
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
