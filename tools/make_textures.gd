extends SceneTree
## Paints the world's textures into assets/world/. Run from the project folder; it needs the graphics chip, so not --headless:
##   godot --path . --audio-driver Dummy -s tools/make_textures.gd [-- T_Name ...]

const OUT := "res://assets/world/"
## name: [pattern in textures.gdshader, width, height, lossless (surfaces: bumps don't survive lossy colour)]
const PAINTED := {"T_Noise": [0, 256, 256, true], "T_Asphalt": [1, 512, 512, true], "T_RoadWear": [2, 512, 1024, false],
	"T_Paving": [3, 512, 512, true],
	"T_Stone": [10, 1024, 1024, false], "T_Brick": [11, 1024, 1024, false], "T_Glass": [12, 1024, 1024, false], "T_Modern": [13, 1024, 1024, false],
	"T_Stone_N": [20, 512, 512, true], "T_Brick_N": [21, 512, 512, true], "T_Glass_N": [22, 512, 512, true], "T_Modern_N": [23, 512, 512, true]}
const DRAWN := {"T_Shops": [Shops, 1024, 1024], "T_Signs": [Signs, 1024, 1024], "T_Leaves": [Leaves, 512, 512], "T_Grass": [Turf, 512, 512],
	"T_Digits": [Digits, 640, 256]}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var only := OS.get_cmdline_user_args()
	for name: String in PAINTED:
		if only.is_empty() or name in only:
			var p: Array = PAINTED[name]
			var rect := ColorRect.new()
			var mat := ShaderMaterial.new()
			mat.shader = Shader.new()
			mat.shader.code = FileAccess.get_file_as_string("res://tools/textures.gdshader")
			mat.set_shader_parameter("kind", p[0])
			mat.set_shader_parameter("px", float(p[1] * 2))
			rect.material = mat
			await _render(name, rect, p[1], p[2], p[3])
	for name: String in DRAWN:
		if only.is_empty() or name in only:
			await _render(name, DRAWN[name][0].new(), DRAWN[name][1], DRAWN[name][2], false)
	quit()


## Draw at twice the size and shrink: smooth edges everywhere.
func _render(name: String, item: Control, w: int, h: int, lossless: bool) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(w, h) * 2
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	item.size = view.size
	view.add_child(item)
	root.add_child(view)
	await process_frame
	await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	if item is Leaves:
		img.fix_alpha_edges()
	img.resize(w, h, Image.INTERPOLATE_LANCZOS)
	img.save_webp(OUT + name + ".webp", not lossless, 0.93)
	print(name, " ", w, "x", h, " ", FileAccess.get_file_as_bytes(OUT + name + ".webp").size() / 1024, " KB")
	view.queue_free()



## Back walls of eight shops, 2 x 4, seen through the windows (shaders/shop.gdshader adds the rest of the room).
class Shops extends Control:
	var rng := RandomNumberGenerator.new()

	func pick(colors: Array) -> Color:
		var c: Color = colors[rng.randi_range(0, colors.size() - 1)]
		return c.lightened(rng.randf_range(0, 0.15)) if rng.randf() < 0.5 else c.darkened(rng.randf_range(0, 0.25))

	func _wall(c: Color, dado: Color) -> void:
		for i in 32:
			draw_rect(Rect2(0, i * 16, 1024, 16), c.lightened(0.12 - i * 0.008) if i < 15 else c.darkened((i - 15) * 0.012))
		draw_rect(Rect2(0, 340, 1024, 172), dado)
		for x in 17:
			draw_rect(Rect2(x * 64 - 2, 340, 3, 172), dado.darkened(0.3))
		draw_rect(Rect2(0, 334, 1024, 8), dado.lightened(0.2))

	func _shelf(x: float, y: float, w: float, wood: Color) -> void:
		draw_rect(Rect2(x, y, w, 9), wood)
		draw_rect(Rect2(x, y + 9, w, 10), Color(0, 0, 0, 0.35))

	## Goods standing on a shelf from x to x + w, their feet at y, up to h tall.
	func _goods(kind: String, x: float, y: float, w: float, h: float, colors: Array) -> void:
		var at := x + 4
		while at < x + w - 12:
			var c := pick(colors)
			var wide := 0.0
			match kind:
				"books":
					wide = rng.randf_range(9, 19)
					var tall := h * rng.randf_range(0.72, 1.0)
					draw_rect(Rect2(at, y - tall, wide - 1.5, tall), c)
					draw_rect(Rect2(at + 2, y - tall * 0.8, wide - 5.5, 4), c.lightened(0.5))
				"bottles":
					wide = rng.randf_range(16, 24)
					draw_rect(Rect2(at, y - h * 0.62, wide - 4, h * 0.62), c)
					draw_rect(Rect2(at + wide * 0.28, y - h * 0.92, wide * 0.28, h * 0.4), c.darkened(0.2))
					draw_rect(Rect2(at + 2, y - h * 0.42, wide - 8, h * 0.2), Color(0.9, 0.87, 0.78))
				"loaves":
					wide = rng.randf_range(40, 66)
					draw_set_transform_matrix(get_meta("cell") * Transform2D(0, Vector2(1, 0.55), 0, Vector2(at + wide / 2, y - h * 0.32)))
					draw_circle(Vector2.ZERO, wide * 0.48, c.darkened(0.35))
					draw_circle(Vector2(0, -5), wide * 0.43, c)
					for k in 3:
						draw_line(Vector2(-wide * 0.2 + k * wide * 0.2, -wide * 0.25), Vector2(-wide * 0.28 + k * wide * 0.2, wide * 0.1), c.lightened(0.45), 4)
					draw_set_transform_matrix(get_meta("cell"))
				"fruit":
					wide = rng.randf_range(70, 96)
					draw_rect(Rect2(at, y - h * 0.4, wide - 6, h * 0.4), Color(0.42, 0.28, 0.15))
					for k in 26:
						draw_circle(Vector2(at + 8 + rng.randf() * (wide - 22), y - h * 0.4 - rng.randf() * h * 0.42), 9, c.lightened(rng.randf_range(-0.0, 0.25)))
					draw_rect(Rect2(at, y - h * 0.22, wide - 6, h * 0.22), Color(0.5, 0.34, 0.19))
				"flowers":
					wide = rng.randf_range(56, 80)
					draw_colored_polygon(PackedVector2Array([Vector2(at + 6, y - h * 0.35), Vector2(at + wide - 14, y - h * 0.35), Vector2(at + wide - 20, y), Vector2(at + 12, y)]), Color(0.5, 0.52, 0.54))
					for k in 30:
						var p := Vector2(at + rng.randf() * (wide - 8), y - h * (0.35 + 0.6 * rng.randf()))
						draw_circle(p, rng.randf_range(5, 9), Color(0.16, 0.34, 0.12) if k < 13 else c.lightened(rng.randf() * 0.3))
				"boxes":
					wide = rng.randf_range(34, 62)
					var tall := h * rng.randf_range(0.5, 0.95)
					draw_rect(Rect2(at, y - tall, wide - 4, tall), c)
					draw_rect(Rect2(at + 5, y - tall * 0.75, wide - 14, tall * 0.32), c.lightened(0.55))
				"clothes":
					wide = rng.randf_range(34, 46)
					var pts := PackedVector2Array([Vector2(at + wide * 0.35, y - h), Vector2(at + wide * 0.65, y - h), Vector2(at + wide, y - h * 0.82), Vector2(at + wide * 0.86, y - h * 0.08), Vector2(at + wide * 0.14, y - h * 0.08), Vector2(at, y - h * 0.82)])
					draw_colored_polygon(pts, c)
					draw_line(Vector2(at + wide * 0.5, y - h * 0.95), Vector2(at + wide * 0.5, y - h * 0.1), c.darkened(0.35), 3)
					wide *= 0.8
				"helmets":
					wide = 78
					draw_circle(Vector2(at + 33, y - 32), 31, c)
					draw_rect(Rect2(at + 6, y - 40, 40, 17), Color(0.04, 0.05, 0.07))
					draw_line(Vector2(at + 14, y - 56), Vector2(at + 50, y - 54), Color(1, 1, 1, 0.5), 5)
			at += wide

	func _counter(x: float, w: float, front: Color, top: Color) -> void:
		draw_rect(Rect2(x, 372, w, 140), front)
		draw_rect(Rect2(x - 8, 360, w + 16, 14), top)
		draw_rect(Rect2(x, 374, w, 10), Color(0, 0, 0, 0.35))
		for k in int(w / 90):
			draw_rect(Rect2(x + 10 + k * 90, 396, 76, 96), front.lightened(0.1))

	func _lamp(x: float, drop: float, shade: Color) -> void:
		draw_line(Vector2(x, 0), Vector2(x, drop), Color(0.05, 0.05, 0.05), 3)
		for k in 7:
			draw_circle(Vector2(x, drop + 26), 74 - k * 9, Color(1, 0.78, 0.42, 0.05))
		draw_colored_polygon(PackedVector2Array([Vector2(x - 10, drop), Vector2(x + 10, drop), Vector2(x + 34, drop + 28), Vector2(x - 34, drop + 28)]), shade)
		draw_rect(Rect2(x - 26, drop + 27, 52, 6), Color(1, 0.93, 0.75))

	func _draw() -> void:
		rng.seed = 7
		var wood := Color(0.45, 0.3, 0.18)
		for i in 8:
			var cell := Transform2D(0, Vector2((i % 2) * 1024, int(i / 2) * 512))
			set_meta("cell", cell)
			draw_set_transform_matrix(cell)
			match i:
				0:  # cafe
					_wall(Color(0.2, 0.3, 0.26), Color(0.3, 0.2, 0.13))
					draw_rect(Rect2(60, 60, 250, 210), Color(0.07, 0.08, 0.08))
					draw_rect(Rect2(60, 60, 250, 210), wood, false, 10)
					for k in 7:
						draw_rect(Rect2(86, 86 + k * 26, rng.randf_range(80, 130), 7), Color(0.85, 0.85, 0.8))
						draw_rect(Rect2(250, 86 + k * 26, 36, 7), Color(0.9, 0.8, 0.5))
					for k in 3:
						_shelf(400, 130 + k * 72, 540, wood)
						_goods("bottles" if k < 2 else "boxes", 400, 130 + k * 72, 540, 56, [Color(0.85, 0.82, 0.76), Color(0.5, 0.3, 0.16), Color(0.75, 0.5, 0.25), Color(0.3, 0.42, 0.4)])
					_counter(330, 640, Color(0.36, 0.24, 0.15), Color(0.82, 0.78, 0.7))
					draw_rect(Rect2(480, 292, 150, 70), Color(0.7, 0.71, 0.73))
					draw_rect(Rect2(494, 306, 122, 24), Color(0.12, 0.12, 0.13))
					for x in [200, 480, 760]:
						_lamp(x, 60, Color(0.1, 0.1, 0.1))
				1:  # bakery
					_wall(Color(0.85, 0.76, 0.62), Color(0.62, 0.46, 0.3))
					for k in 4:
						_shelf(70, 116 + k * 74, 884, wood)
						_goods("loaves", 70, 116 + k * 74, 884, 60, [Color(0.76, 0.48, 0.2), Color(0.62, 0.35, 0.14), Color(0.86, 0.62, 0.32)])
					_counter(120, 780, Color(0.82, 0.74, 0.62), Color(0.35, 0.22, 0.13))
					for x in [260, 760]:
						_lamp(x, 24, Color(0.75, 0.3, 0.2))
				2:  # books
					_wall(Color(0.3, 0.2, 0.14), Color(0.24, 0.15, 0.1))
					for col in 3:
						draw_rect(Rect2(40 + col * 322, 40, 300, 460), Color(0.2, 0.12, 0.07))
						for k in 5:
							_goods("books", 48 + col * 322, 122 + k * 90, 284, 74, [Color(0.62, 0.18, 0.14), Color(0.14, 0.3, 0.46), Color(0.82, 0.7, 0.42), Color(0.2, 0.42, 0.28), Color(0.85, 0.82, 0.74), Color(0.4, 0.22, 0.4)])
							_shelf(44 + col * 322, 122 + k * 90, 292, wood)
				3:  # motorcycle shop
					_wall(Color(0.62, 0.64, 0.66), Color(0.16, 0.17, 0.19))
					draw_rect(Rect2(0, 24, 1024, 26), Color(0.85, 0.16, 0.1))
					for k in 2:
						_shelf(60, 160 + k * 100, 560, Color(0.2, 0.2, 0.22))
						_goods("helmets", 60, 160 + k * 100, 560, 70, [Color(0.8, 0.1, 0.08), Color(0.92, 0.92, 0.92), Color(0.1, 0.3, 0.7), Color(0.95, 0.7, 0.1), Color(0.1, 0.1, 0.11)])
					for k in 3:
						var p := Vector2(740 + k * 92, 170)
						draw_circle(p, 62, Color(0.06, 0.06, 0.065))
						draw_circle(p, 38, Color(0.6, 0.62, 0.64))
						draw_circle(p, 32, Color(0.2, 0.21, 0.23))
						for a in 5:
							draw_line(p, p + Vector2.from_angle(a * TAU / 5) * 36, Color(0.7, 0.72, 0.74), 7)
					_goods("boxes", 660, 352, 330, 74, [Color(0.85, 0.16, 0.1), Color(0.9, 0.9, 0.9), Color(0.1, 0.1, 0.12)])
					_counter(60, 520, Color(0.24, 0.25, 0.27), Color(0.8, 0.16, 0.1))
				4:  # grocer
					_wall(Color(0.86, 0.87, 0.8), Color(0.24, 0.4, 0.24))
					for k in 2:
						_shelf(40, 104 + k * 84, 944, wood)
						_goods("bottles" if k else "boxes", 40, 104 + k * 84, 944, 66, [Color(0.75, 0.2, 0.12), Color(0.3, 0.5, 0.22), Color(0.88, 0.72, 0.3), Color(0.9, 0.88, 0.82), Color(0.3, 0.42, 0.6)])
					for k in 3:
						_goods("fruit", 30 - k * 12, 330 + k * 84, 980, 100, [Color(0.86, 0.2, 0.12), Color(0.95, 0.55, 0.1), Color(0.42, 0.62, 0.18), Color(0.95, 0.82, 0.22), Color(0.4, 0.14, 0.34)])
				5:  # florist
					_wall(Color(0.72, 0.8, 0.74), Color(0.52, 0.62, 0.54))
					for k in 60:
						draw_circle(Vector2(rng.randf() * 1024, rng.randf_range(0, 74)), rng.randf_range(14, 34), Color(0.14, 0.3, 0.12).lightened(rng.randf() * 0.2))
					for k in 4:
						_goods("flowers", 20 - (k % 2) * 26, 210 + k * 96, 990, 120, [Color(0.9, 0.35, 0.5), Color(0.96, 0.8, 0.25), Color(0.95, 0.94, 0.9), Color(0.62, 0.32, 0.72), Color(0.88, 0.2, 0.16)])
						if k < 3:
							_shelf(20, 210 + k * 96, 984, Color(0.62, 0.5, 0.36))
				6:  # clothes
					_wall(Color(0.82, 0.79, 0.76), Color(0.7, 0.66, 0.62))
					draw_rect(Rect2(420, 56, 190, 420), Color(0.24, 0.2, 0.17))
					draw_rect(Rect2(434, 70, 162, 392), Color(0.6, 0.66, 0.7))
					for side in [30, 650]:
						draw_rect(Rect2(side, 96, 344, 8), Color(0.12, 0.12, 0.13))
						_goods("clothes", side + 6, 290, 330, 186, [Color(0.16, 0.2, 0.32), Color(0.72, 0.24, 0.2), Color(0.86, 0.83, 0.76), Color(0.34, 0.4, 0.3), Color(0.1, 0.1, 0.11), Color(0.78, 0.6, 0.36)])
						draw_rect(Rect2(side, 330, 344, 10), Color(0.12, 0.12, 0.13))
						_goods("boxes", side + 6, 470, 330, 70, [Color(0.62, 0.42, 0.28), Color(0.16, 0.16, 0.18), Color(0.85, 0.82, 0.76)])
					_lamp(512, 10, Color(0.1, 0.1, 0.1))
				7:  # restaurant
					_wall(Color(0.46, 0.13, 0.1), Color(0.2, 0.09, 0.07))
					for k in 5:
						draw_rect(Rect2(70 + k * 184, 104, 140, 190), Color(0.82, 0.72, 0.5))
						draw_circle(Vector2(140 + k * 184, 170), 42, pick([Color(0.78, 0.32, 0.12), Color(0.3, 0.4, 0.2), Color(0.86, 0.6, 0.2)]))
						draw_circle(Vector2(140 + k * 184, 166), 30, pick([Color(0.95, 0.86, 0.62), Color(0.7, 0.22, 0.12)]))
						for l in 3:
							draw_rect(Rect2(90 + k * 184, 232 + l * 17, 100 - l * 16, 6), Color(0.3, 0.12, 0.08))
					for x in [110, 330, 560, 780, 960]:
						_lamp(x, 20, Color(0.86, 0.22, 0.1))
					_counter(40, 944, Color(0.28, 0.14, 0.09), Color(0.62, 0.4, 0.22))


## Shop signs (2 x 8, 512 x 96 each) and two billboards (512 x 256) underneath. All names are made up.
class Signs extends Control:
	const NAMES := [["Luna Café", "AbrilFatface-Regular", Color(0.1, 0.19, 0.16), Color(0.93, 0.8, 0.52)],
		["GOLDEN CRUST BAKERY", "Staatliches-Regular", Color(0.93, 0.86, 0.72), Color(0.42, 0.2, 0.1)],
		["Dog-Ear Books", "AbrilFatface-Regular", Color(0.1, 0.14, 0.25), Color(0.94, 0.92, 0.86)],
		["TWO-STROKE MOTORS", "BebasNeue-Regular", Color(0.78, 0.09, 0.06), Color(1, 1, 1)],
		["GREEN BASKET", "LondrinaSolid-Black", Color(0.15, 0.36, 0.17), Color(0.98, 0.93, 0.7)],
		["Petal & Stem", "AbrilFatface-Regular", Color(0.9, 0.87, 0.84), Color(0.62, 0.2, 0.34)],
		["LOOM & THREAD", "HankenGrotesk-SemiBold", Color(0.09, 0.09, 0.1), Color(0.93, 0.91, 0.87)],
		["SPICE ROUTE KITCHEN", "Staatliches-Regular", Color(0.55, 0.1, 0.07), Color(0.99, 0.8, 0.34)],
		["THE DAILY GRIND", "BebasNeue-Regular", Color(0.24, 0.15, 0.1), Color(0.96, 0.9, 0.8)],
		["Flour & Fig", "AbrilFatface-Regular", Color(0.28, 0.42, 0.46), Color(0.98, 0.95, 0.88)],
		["PAGE TURNER", "LondrinaSolid-Black", Color(0.92, 0.66, 0.16), Color(0.14, 0.1, 0.08)],
		["APEX RIDING GEAR", "BebasNeue-Regular", Color(0.08, 0.09, 0.11), Color(1, 0.72, 0.08)],
		["CORNER MARKET", "BebasNeue-Regular", Color(0.1, 0.24, 0.45), Color(1, 1, 1)],
		["WILD MEADOW FLOWERS", "Staatliches-Regular", Color(0.2, 0.32, 0.22), Color(0.97, 0.84, 0.86)],
		["Hem & Co.", "AbrilFatface-Regular", Color(0.76, 0.7, 0.62), Color(0.13, 0.12, 0.12)],
		["NOODLE LANE", "Bangers-Regular", Color(0.98, 0.76, 0.16), Color(0.72, 0.1, 0.06)]]

	var _fonts := {}  # kept until the picture is drawn: a freed font leaves blank boxes

	func _font(n: String) -> FontFile:
		if not _fonts.has(n):
			_fonts[n] = FontFile.new()
			_fonts[n].load_dynamic_font(ProjectSettings.globalize_path("res://%s/%s.ttf" % ["assets/fonts" if n in ["BebasNeue-Regular", "HankenGrotesk-SemiBold"] else "tools/fonts", n]))
		return _fonts[n]

	func _text(at: Rect2, text: String, f: Font, size_px: int, c: Color) -> void:
		while f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > at.size.x:
			size_px -= 2
		var tall := f.get_ascent(size_px) * 0.72  # height of a capital
		draw_string(f, Vector2(at.position.x, at.get_center().y + tall / 2), text, HORIZONTAL_ALIGNMENT_CENTER, at.size.x, size_px, c)

	func _draw() -> void:
		for i in NAMES.size():
			var s: Array = NAMES[i]
			var r := Rect2((i % 2) * 1024, int(i / 2) * 192, 1024, 192)
			draw_rect(r, s[2])
			var bold: bool = s[1] in ["BebasNeue-Regular", "Staatliches-Regular", "Bangers-Regular", "LondrinaSolid-Black"]
			_text(r.grow_individual(-70, 0, -70, 0).grow_individual(0, 6, 0, 6) if bold else r.grow_individual(-90, 0, -90, 0), s[0], _font(s[1]), 170 if bold else 130, s[3])
		var big: Font = _font("BebasNeue-Regular")
		# Billboard 1: an energy drink
		var o := Vector2(0, 1536)
		for y in 64:
			draw_rect(Rect2(o + Vector2(0, y * 8), Vector2(1024, 8)), Color(0.02, 0.05, 0.12).lerp(Color(0.0, 0.42, 0.62), y / 64.0))
		for k in 5:
			draw_colored_polygon(PackedVector2Array([o + Vector2(620 + k * 90, 0), o + Vector2(650 + k * 90, 0), o + Vector2(470 + k * 90, 512), o + Vector2(440 + k * 90, 512)]), Color(0.2, 0.9, 1, 0.12))
		draw_colored_polygon(PackedVector2Array([o + Vector2(862, 40), o + Vector2(716, 280), o + Vector2(800, 280), o + Vector2(744, 478), o + Vector2(934, 208), o + Vector2(838, 208)]), Color(1, 0.86, 0.12))
		_text(Rect2(o + Vector2(50, 60), Vector2(640, 260)), "VOLT", big, 380, Color(1, 1, 1))
		_text(Rect2(o + Vector2(50, 350), Vector2(640, 90)), "RIDE ON FULL CHARGE", big, 96, Color(1, 0.86, 0.12))
		# Billboard 2: the hills
		o.x = 1024
		for y in 64:
			draw_rect(Rect2(o + Vector2(0, y * 8), Vector2(1024, 8)), Color(0.98, 0.58, 0.3).lerp(Color(1, 0.87, 0.6), y / 48.0))
		draw_circle(o + Vector2(720, 190), 92, Color(1, 0.95, 0.8))
		for layer in 3:
			var pts := PackedVector2Array([o + Vector2(1024, 512), o + Vector2(0, 512)])
			for k in 17:
				pts.append(o + Vector2(k * 64, 300 + layer * 62 - 60 * absf(sin(k * (0.7 + layer * 0.23) + layer * 2.0))))
			draw_colored_polygon(pts, [Color(0.55, 0.36, 0.42), Color(0.3, 0.28, 0.34), Color(0.12, 0.2, 0.16)][layer])
		_text(Rect2(o + Vector2(40, 40), Vector2(600, 150)), "HILL COUNTRY", big, 210, Color(0.2, 0.1, 0.1))
		_text(Rect2(o + Vector2(60, 418), Vector2(900, 76)), "ONE ROAD. ALL THE BENDS.", big, 92, Color(1, 0.95, 0.85))


## The figures 0 to 9 for race numbers: red inside, green out to the edge of their outline.
class Digits extends Control:
	var _font := FontFile.new()

	func _draw() -> void:
		_font.load_dynamic_font(ProjectSettings.globalize_path("res://assets/fonts/BebasNeue-Regular.ttf"))
		draw_rect(Rect2(0, 0, 1280, 512), Color.BLACK)
		for i in 10:
			var at := Vector2((i % 5) * 256, int(i / 5) * 256 + 229)
			draw_string_outline(_font, at, str(i), HORIZONTAL_ALIGNMENT_CENTER, 256, 286, 30, Color(0, 1, 0))
			draw_string(_font, at, str(i), HORIZONTAL_ALIGNMENT_CENTER, 256, 286, Color(1, 1, 0))


## Foliage, 2 x 2: two sprays of broad leaves, a pine bough, a tuft of grass (its roots at the bottom edge).
class Leaves extends Control:
	func _leaf(at: Vector2, a: float, l: float, c: Color) -> void:
		var along := Vector2.from_angle(a)
		var across := along.orthogonal()
		var tip := at + along * l
		draw_colored_polygon(PackedVector2Array([at, at + along * l * 0.3 + across * l * 0.24, at + along * l * 0.65 + across * l * 0.18, tip]), c)
		draw_colored_polygon(PackedVector2Array([at, tip, at + along * l * 0.65 - across * l * 0.18, at + along * l * 0.3 - across * l * 0.24]), c.darkened(0.16))
		draw_line(at, tip, c.lightened(0.18), 2.0)

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		for cell in 2:  # sprays: twigs from the bottom middle, leaves over them, lit from the top
			rng.seed = 40 + cell
			var o := Vector2(cell * 512, 0)
			for t in 9:
				draw_line(o + Vector2(256, 330), o + Vector2(256, 256) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(90, 190), Color(0.22, 0.16, 0.09), 5.0)
			for k in 300:
				var depth := k / 300.0
				var r := sqrt(rng.randf()) * 196.0
				var a := rng.randf() * TAU
				var at := o + Vector2(256, 256) + Vector2(cos(a), sin(a) * 0.86) * r
				var light := 0.4 + 0.45 * depth + 0.15 * (1.0 - (at.y - o.y) / 512.0)
				var hue := Color(0.2, 0.36, 0.08).lerp(Color(0.42, 0.54, 0.13), rng.randf())
				_leaf(at, a + rng.randf_range(-0.9, 0.9), rng.randf_range(34, 56), Color(hue.r * light * 1.3, hue.g * light * 1.3, hue.b * light * 1.3))
		rng.seed = 50
		var p := Vector2(0, 512)  # pine bough, growing to the right
		for twig in 23:
			var x := twig / 22.0
			var side := -1.0 if twig % 2 else 1.0
			var from := p + Vector2(24 + x * 420, 256)
			var out := Vector2.from_angle(side * lerpf(1.05, 0.35, x)) * lerpf(210, 60, x)
			for k in 34:
				var at := from + out * (k / 33.0)
				for s in [-1.0, 1.0]:
					var a: float = out.angle() + s * rng.randf_range(0.35, 0.95)
					var c := Color(0.06, 0.16, 0.08).lerp(Color(0.2, 0.36, 0.16), rng.randf() * 0.7 + 0.3 * k / 33.0)
					draw_line(at, at + Vector2.from_angle(a) * rng.randf_range(18, 36), c, 3.4)
			draw_line(from, from + out * 0.9, Color(0.2, 0.13, 0.08), 4.0)
		draw_line(p + Vector2(0, 256), p + Vector2(470, 256), Color(0.24, 0.16, 0.1), 9.0)
		rng.seed = 60
		for k in 120:  # grass
			var root := Vector2(512 + rng.randf_range(90, 422), 1024)
			var tall := rng.randf_range(150, 470) * (1.0 - absf(root.x - 768) / 420.0)
			var bend := rng.randf_range(-110, 110) + (root.x - 768) * 0.35
			var w := rng.randf_range(6, 11)
			var tone := Color(0.17, 0.27, 0.07).lerp(Color(0.52, 0.6, 0.24), k / 120.0 * 0.6 + rng.randf() * 0.4)
			var last := root
			for s in 6:
				var f := (s + 1) / 6.0
				var next := root + Vector2(bend * f * f, -tall * f)
				var w0 := w * (1.0 - s / 6.0)
				var w1 := w * (1.0 - f) + 0.6
				draw_colored_polygon(PackedVector2Array([last - Vector2(w0, 0), last + Vector2(w0, 0), next + Vector2(w1, 0), next - Vector2(w1, 0)]), tone.darkened(0.45 * (1.0 - f)))
				last = next


## Turf from above, 3 m square, tiling: thousands of blades lying every way, dark at the bottom, a few dry ones on top.
class Turf extends Control:
	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 70
		draw_rect(Rect2(0, 0, 1024, 1024), Color(0.13, 0.18, 0.06))
		for k in 15000:
			var depth := k / 15000.0
			var at := Vector2(rng.randf(), rng.randf()) * 1024.0
			var to := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(16, 40)
			var bend := to.orthogonal() * rng.randf_range(-0.25, 0.25)
			var c := Color(0.15, 0.22, 0.07).lerp(Color(0.33, 0.42, 0.15), depth * rng.randf_range(0.5, 1.0))
			if rng.randf() < 0.07 * depth:
				c = Color(0.5, 0.46, 0.25)
			for x in [-1024, 0, 1024]:
				for y in [-1024, 0, 1024]:
					var p := at + Vector2(x, y)
					if Rect2(-50, -50, 1124, 1124).has_point(p):
						draw_polyline(PackedVector2Array([p, p + to * 0.5 + bend, p + to]), c, 3.0)
