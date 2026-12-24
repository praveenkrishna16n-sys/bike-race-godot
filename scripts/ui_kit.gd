class_name UiKit
extends Control
## How everything on screen looks and reacts: slanted plates, sport lettering, little icons, and buttons that light up
## under the mouse, the arrow keys or a gamepad. The screens in hud.gd are drawn afresh every frame with these.
## Units are the project's 1280 x 720 canvas, which only ever gets wider or taller.

const INK := Color(0.035, 0.04, 0.055)
const PAPER := Color(0.96, 0.96, 0.95)
const MUTED := Color(0.72, 0.74, 0.79)
const ACCENT := Color(1, 0.72, 0)
const RED := Color(0.95, 0.14, 0.08)
const GREEN := Color(0.2, 0.9, 0.35)
const PURPLE := Color(0.8, 0.52, 1)
const LEAN := 0.2  # how far plates and lettering slant

var sport: Font = load("res://assets/fonts/BebasNeue-Regular.ttf")  # titles and figures
var sport_lean := FontVariation.new()                                 # the same, slanted like the plates
var plain: Font = load("res://assets/fonts/HankenGrotesk-SemiBold.ttf")
var fade := 1.0   # a new screen fades in...
var slide := 0.0  # ...and slides into place

var _soft := GradientTexture2D.new()  # a round glow
var _style := StyleBoxFlat.new()
var _hits: Array = []  # [Rect2, id]: what can be pressed on this screen
var _warm := {}        # button id -> 0..1, how lit up it is
var _hot := ""         # the button under the mouse, or picked with the keys
var _focus := ""       # the one picked with the arrow keys or a gamepad; "" while the mouse or a finger is in use
var _down := ""        # the one being pressed
var _tick := AudioStreamPlayer.new()
var _touch_device := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")  # phone apps and phone browsers


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sport_lean.base_font = sport
	sport_lean.variation_transform = Transform2D(Vector2(1, LEAN), Vector2(0, 1), Vector2.ZERO)
	var g := Gradient.new()
	g.offsets = [0.0, 0.3, 0.65, 1.0]
	g.colors = [Color.WHITE, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)]
	_soft.gradient = g
	_soft.width = 128
	_soft.height = 128
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)
	_tick.stream = load("res://assets/sounds/S_Beep.wav")
	add_child(_tick)


func _process(dt: float) -> void:
	var hot := _focus if _focus != "" else (_down if _touch_device else _at(get_local_mouse_position()))
	if hot != _hot:
		_hot = hot
		if hot != "" and not _touch_device:
			_blip(3.2, -32.0)
	for id in _warm:
		_warm[id] = move_toward(_warm[id], float(id == hot), dt * 8.0)
	queue_redraw()


func _blip(pitch: float, db: float) -> void:
	_tick.pitch_scale = pitch
	_tick.volume_db = db
	_tick.play()


# ---------------------------------------------------------------- shapes and lettering
func _box(x: float, y: float, w: float, h: float, c: Color, round := 0, lean := 0.0, edge := Color.TRANSPARENT, line := 2) -> void:
	_style.bg_color = Color(c, c.a * fade)
	_style.skew = Vector2(lean, 0)
	_style.set_corner_radius_all(round)
	_style.set_border_width_all(line if edge.a > 0 else 0)
	_style.border_color = Color(edge, edge.a * fade)
	draw_style_box(_style, Rect2(x + slide, y, w, h))


## A dark sheet for lists and figures, with a short amber mark at the top.
func _card(x: float, y: float, w: float, h: float, a := 0.88) -> void:
	_box(x, y, w, h, Color(INK, a), 4)
	_box(x + 20, y, 54, 4, ACCENT)


## From one colour to the other, left to right or downwards.
func _shade(r: Rect2, from: Color, to: Color, down := false) -> void:
	draw_polygon([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)],
		[from, from, to, to] if down else [from, to, to, from])


func _glow(x: float, y: float, r: float, c: Color) -> void:
	draw_texture_rect(_soft, Rect2(x + slide - r, y - r, 2 * r, 2 * r), false, Color(c, c.a * fade))


func _shape(pts: PackedVector2Array, c: Color) -> void:
	c.a *= fade
	draw_colored_polygon(pts, c)
	pts.append(pts[0])
	draw_polyline(pts, c, 1.0, true)  # smooth edges


func _chequer(x: float, y: float, n: int, side: float) -> void:
	for i in n:
		_box(x + i * side - (i % 2) * side * LEAN, y + (i % 2) * side, side, side, Color(PAPER, 1.0 - i / float(n)), 0, LEAN)


## One line; y is the middle of its capitals, align 0 left, 1 centre, 2 right. Returns its width.
## Text that changes size must use grow, never px: the engine keeps a sheet of letters for every px it has ever drawn.
func _text(t: String, x: float, y: float, px: float, c := PAPER, face: Font = plain, align := 0, halo := 0, grow := 1.0) -> float:
	var w := face.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x
	var at := Vector2(-w * align * 0.5, px * 0.35)
	draw_set_transform(Vector2(x + slide, y), 0.0, Vector2.ONE * grow)
	if halo:  # over the bare world
		draw_string_outline(face, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), halo, Color(INK, 0.55 * c.a * fade))
	draw_string(face, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), Color(c, c.a * fade))
	draw_set_transform(Vector2.ZERO)
	return w


## Numbers that change all the time: every figure takes the same room, so the rest stands still.
func _figures(t: String, x: float, y: float, px: float, c := PAPER, face: Font = sport, align := 0, halo := 0) -> float:
	var cell := face.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x
	var widths := PackedFloat32Array()
	var total := 0.0
	for ch in t:
		widths.append(cell if ch.is_valid_int() else face.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x)
		total += widths[-1]
	x -= total * align * 0.5
	for i in t.length():
		_text(t[i], x + widths[i] / 2.0, y, px, c, face, 1, halo)
		x += widths[i]
	return total


static func _clock(sec: float) -> String:
	var m := int(sec / 60.0)
	return "%d:%05.2f" % [m, sec - m * 60]


# ---------------------------------------------------------------- buttons
func _heat(id: String) -> float:
	_warm[id] = _warm.get(id, 0.0)
	return smoothstep(0.0, 1.0, _warm[id])


## note: a smaller second line. strong: the one thing to press on this screen.
func _button(id: String, title: String, x: float, y: float, w: float, h := 60.0, icon := "", note := "", strong := false) -> void:
	var k := _heat(id)
	var ink := INK if strong else PAPER.lerp(INK, k)
	var back := ACCENT.lerp(Color(1, 0.87, 0.45), k) if strong else Color(INK, 0.84).lerp(ACCENT, k)
	_hits.append([Rect2(x, y, w, h), id])
	x += 10.0 * k
	_box(x, y, w, h, back.darkened(0.2) if _down == id else back, 3, LEAN)
	if not strong:
		_box(x, y, 5, h, ACCENT, 0, LEAN)
	if _focus == id:
		_box(x - 4, y - 4, w + 8, h + 8, Color.TRANSPARENT, 5, LEAN, PAPER)
	var tx := x + 24
	if icon != "":
		var room := 56.0 if h < 50.0 else 76.0
		_icon(icon, x + room / 2.0 + 2, y + h / 2.0, minf(h * 0.2, 15.0), ink)
		tx = x + room
	var px := minf(h * 0.56, 36.0)
	_text(title, tx, y + h * (0.5 if note == "" else 0.34), px if note == "" else px * 0.82, ink, sport)
	if note != "":
		_text(note, tx, y + h * 0.73, 15, Color(ink, 0.75))


func _small(id: String, icon: String, x: float, y: float, side := 42.0) -> void:
	var k := _heat(id)
	_hits.append([Rect2(x, y, side, side).grow(5), id])  # a little extra room for fingers
	_box(x, y, side, side, Color(1, 1, 1, 0.13).lerp(ACCENT, k).darkened(0.2 * float(_down == id)), 3, LEAN, PAPER if _focus == id else Color.TRANSPARENT)
	_icon(icon, x + side / 2.0, y + side / 2.0, side * 0.19, PAPER.lerp(INK, k))


## Something to choose: its value between two arrows (or just the value, for riders who only watch).
func _stepper(less: String, more: String, value: String, x: float, y: float, w: float, pick: bool, icons := ["back", "next"]) -> void:
	_box(x, y, w, 42, Color(1, 1, 1, 0.06), 3, LEAN)
	_text(value, x + w / 2.0, y + 21, 25, PAPER, sport, 1)
	if pick:
		_small(less, icons[0], x, y)
		_small(more, icons[1], x + w - 42, y)


## A key on the keyboard; returns where the next thing goes.
func _key(t: String, x: float, y: float) -> float:
	var w := maxf(plain.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 18, 30)
	_box(x, y - 15, w, 30, Color(INK, 0.7), 6, 0.0, Color(PAPER, 0.45), 1)
	_text(t, x + w / 2.0, y, 15, PAPER, plain, 1)
	return x + w + 6


# ---------------------------------------------------------------- pictures
## Simple line drawings; r is half their size.
func _icon(what: String, x: float, y: float, r: float, c: Color) -> void:
	c.a *= fade
	var at := Vector2(x + slide, y)
	var w := maxf(r * 0.26, 2.0)
	var line := func(pts: Array) -> void:
		draw_polyline(PackedVector2Array(pts.map(func(q: Vector2) -> Vector2: return at + q * r)), c, w, true)
	var arc := func(q: Vector2, k: float, from: float, to: float) -> void:
		draw_arc(at + q * r, k * r, from, to, 28, c, w, true)
	match what:
		"back": line.call([Vector2(0.5, -0.95), Vector2(-0.45, 0), Vector2(0.5, 0.95)])
		"next": line.call([Vector2(-0.5, -0.95), Vector2(0.45, 0), Vector2(-0.5, 0.95)])
		"minus": line.call([Vector2(-0.9, 0), Vector2(0.9, 0)])
		"plus":
			line.call([Vector2(-0.9, 0), Vector2(0.9, 0)])
			line.call([Vector2(0, -0.9), Vector2(0, 0.9)])
		"pause":
			for q: float in [-0.45, 0.45]:
				draw_line(at + Vector2(q, -0.85) * r, at + Vector2(q, 0.85) * r, c, w * 1.7)
		"play": _shape(PackedVector2Array([at + Vector2(-0.6, -0.9) * r, at + Vector2(0.9, 0) * r, at + Vector2(-0.6, 0.9) * r]), Color(c, c.a / maxf(fade, 0.01)))
		"flag":  # chequered
			line.call([Vector2(-0.95, -1), Vector2(-0.95, 1.1)])
			for i in 12:
				if (i + int(i / 4)) % 2 == 0:
					draw_rect(Rect2(at + Vector2(-0.8 + (i % 4) * 0.45, -1 + int(i / 4) * 0.42) * r, Vector2(0.45, 0.42) * r), c)
			line.call([Vector2(-0.95, -1), Vector2(1, -1), Vector2(1, 0.26), Vector2(-0.95, 0.26)])
		"wheel":
			arc.call(Vector2.ZERO, 1.0, 0.0, TAU)
			arc.call(Vector2.ZERO, 0.26, 0.0, TAU)
			for i in 5:
				var d := Vector2.from_angle(i * TAU / 5 - PI / 2)
				line.call([d * 0.32, d * 0.92])
		"power":
			arc.call(Vector2.ZERO, 0.95, -PI * 0.28, PI * 1.28)
			line.call([Vector2(0, -1.1), Vector2(0, -0.1)])
		"wifi":
			for k: float in [0.55, 1.05, 1.55]:
				arc.call(Vector2(0, 0.75), k, -PI * 0.76, -PI * 0.24)
			draw_circle(at + Vector2(0, 0.7) * r, w * 0.75, c)
		"globe":
			arc.call(Vector2.ZERO, 1.0, 0.0, TAU)
			line.call([Vector2(-1, 0), Vector2(1, 0)])
			line.call(range(17).map(func(i: int) -> Vector2: return Vector2(cos(i * TAU / 16) * 0.45, sin(i * TAU / 16))))
		"search":
			arc.call(Vector2(-0.2, -0.2), 0.72, 0.0, TAU)
			line.call([Vector2(0.35, 0.35), Vector2(1, 1)])
		"again":
			arc.call(Vector2.ZERO, 0.9, -PI * 0.2, PI * 1.4)
			line.call([Vector2(0.25, -0.75), Vector2(0.8, -0.55), Vector2(0.95, -1.1)])
		"door":
			line.call([Vector2(0.1, -1), Vector2(-0.9, -1), Vector2(-0.9, 1), Vector2(0.1, 1)])
			line.call([Vector2(-0.3, 0), Vector2(1, 0)])
			line.call([Vector2(0.55, -0.5), Vector2(1.05, 0), Vector2(0.55, 0.5)])
		"rider": _helmet(x, y, r, Color(c, c.a / maxf(fade, 0.01)), Color.TRANSPARENT)


## A racing helmet seen from the side, in a rider's colour.
func _helmet(x: float, y: float, r: float, c: Color, visor := Color(0.05, 0.05, 0.07)) -> void:
	var at := Vector2(x + slide, y)
	var put := func(pts: Array) -> PackedVector2Array:
		return PackedVector2Array(pts.map(func(q: Vector2) -> Vector2: return at + q * r))
	var shell := range(13).map(func(i: int) -> Vector2: return Vector2.from_angle(PI + i * PI * 0.93 / 12))
	if visor.a == 0:  # an icon: the visor is a gap
		_shape(put.call(shell + [Vector2(0.25, -0.35), Vector2(0.05, 0.0), Vector2(0.25, 0.28), Vector2(0.95, 0.24), Vector2(0.88, 0.72), Vector2(0.3, 0.88), Vector2(-0.82, 0.78)]), c)
		return
	_shape(put.call(shell + [Vector2(1.0, 0.24), Vector2(0.88, 0.72), Vector2(0.3, 0.88), Vector2(-0.82, 0.78)]), c)
	draw_arc(at, r * 0.8, -PI * 0.96, -PI * 0.3, 16, Color(PAPER, 0.9 * fade), maxf(r * 0.13, 1.0), true)  # a white stripe
	_shape(put.call([Vector2(0.98, -0.32), Vector2(0.28, -0.38), Vector2(0.06, 0.0), Vector2(0.28, 0.28), Vector2(1.02, 0.24)]), visor)
	draw_line(at + Vector2(0.36, -0.18) * r, at + Vector2(0.9, -0.16) * r, Color(1, 1, 1, 0.45 * fade), maxf(r * 0.08, 1.0), true)


# ---------------------------------------------------------------- mouse, fingers, keys
func _at(p: Vector2) -> String:
	for hit in _hits:
		if (hit[0] as Rect2).has_point(p):
			return hit[1]
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.relative != Vector2.ZERO:
		_focus = ""
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var id := _at(event.position)
	if event.pressed:
		_down = id
	else:
		if id != "" and id == _down:  # let go where it was pressed
			_press(id)
		_down = ""
	accept_event()


func _press(id: String) -> void:
	_blip(2.0, -24.0)
	_click(id)


func _click(_id: String) -> void:  # the screens decide what a button does
	pass


func _pad(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and event.pressed and event.button_index == button


## Arrow keys, d-pad and Enter / A on any screen with buttons. True when the event was used.
func _navigate(event: InputEvent) -> bool:
	if (event.is_action_pressed("ui_accept") or _pad(event, JOY_BUTTON_A)) and _focus != "":
		_press(_focus)
		return true
	for step: Array in [["ui_left", Vector2.LEFT], ["ui_right", Vector2.RIGHT], ["ui_up", Vector2.UP], ["ui_down", Vector2.DOWN]]:
		if event.is_action_pressed(step[0], true):
			_move_focus(step[1])
			return true
	return false


func _move_focus(way: Vector2) -> void:
	var here := _hits.filter(func(h: Array) -> bool: return h[1] == _focus)
	if here.is_empty():  # first key press: the first button that isn't BACK
		var others := _hits.filter(func(h: Array) -> bool: return h[1] != "Back")
		if not _hits.is_empty():
			_focus = (others if not others.is_empty() else _hits)[0][1]
		return
	var from: Vector2 = here[0][0].get_center()
	var best := INF
	for h: Array in _hits:
		var to: Vector2 = (h[0] as Rect2).get_center() - from
		var ahead := to.dot(way)
		var off := absf(to.dot(way.orthogonal()))
		if ahead > 8.0 and ahead + 2.5 * off < best:
			best = ahead + 2.5 * off
			_focus = h[1]
