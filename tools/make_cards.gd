extends SceneTree
## The garage's pictures of the six bikes, taken in the game's own light on a clear background, and the app icon with its
## two layers for Android. Needs a screen:
##   godot --path . --audio-driver Dummy -s tools/make_cards.gd

const ICON := """shader_type canvas_item;
uniform sampler2D bike : filter_linear_mipmap;
uniform int layer;  // 0 the whole icon, 1 Android's front layer, 2 its back layer

vec4 ride(vec2 p, float lod) {
	return any(greaterThan(abs(p - 0.5), vec2(0.5))) ? vec4(0.0) : textureLod(bike, p, lod);
}

void fragment() {
	vec2 p = UV;
	vec3 c = mix(vec3(1.0, 0.8, 0.12), vec3(0.96, 0.4, 0.04), smoothstep(0.0, 1.0, p.y + 0.25 * (p.x - 0.5)));
	c += 0.16 * exp(-9.0 * dot(p - vec2(0.56, 0.4), p - vec2(0.56, 0.4)));
	float lean = p.x + 0.2 * p.y;  // slanted like the plates of the menus
	c = mix(c, vec3(0.07, 0.075, 0.09), 0.92 * smoothstep(0.735, 0.738, p.y));
	c = mix(c, vec3(0.95), smoothstep(0.735, 0.738, p.y) * smoothstep(0.773, 0.770, p.y) * step(0.5, fract(lean * 13.0)));
	for (int i = 0; i < 4; i++) {
		vec3 s = vec3[](vec3(0.3, 0.02, 0.36), vec3(0.42, 0.1, 0.26), vec3(0.54, 0.0, 0.3), vec3(0.65, 0.08, 0.2))[i];  // height, start, length
		float t = (p.x - s.y) / s.z;
		c = mix(c, vec3(1.0), 0.75 * smoothstep(0.0055, 0.0035, abs(p.y - s.x)) * smoothstep(0.0, 1.0, t) * smoothstep(1.02, 0.98, t));
	}
	float a = 1.0;
	if (layer == 0) {  // a rounded tile with a clear margin, as Mac icons are drawn
		c = mix(c, vec3(0.05, 0.02, 0.0), 0.45 * ride(p - vec2(0.012, 0.022), 5.0).a);
		vec4 b = ride(p, 0.0);
		c = mix(c, b.rgb, b.a);
		a = smoothstep(0.001, -0.001, length(p - clamp(p, vec2(0.24), vec2(0.76))) - 0.18);
	} else if (layer == 1) {  // launchers crop to a circle: the bike keeps to the middle
		vec4 b = ride((p - 0.5) / 0.7 + 0.5, 0.5);
		c = b.rgb;
		a = b.a;
	}
	COLOR = vec4(c, a);
}"""


func _initialize() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1024, 576)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.86, 1.0)
	env.ambient_light_energy = 1.1
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	for light: Array in [[Vector3(-42, 60, 0), 2.6, Color(1, 0.96, 0.9)], [Vector3(-20, -120, 0), 1.6, Color(0.75, 0.85, 1)]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_energy = light[1]
		sun.light_color = light[2]
		view.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 20.5
	view.add_child(camera)
	camera.look_at_from_position(Vector3(3.6, 1.75, 4.2), Vector3(0, 0.87, 0))
	camera.current = true
	await process_frame  # from here on, new nodes are ready at once
	var kind: GDScript = load("res://scripts/bike.gd")  # not Bike: that needs the autoloads, which start after this script
	for i in Catalog.BIKES.size():
		var bike: Node3D = kind.new()
		bike.silent = true
		view.add_child(bike)
		bike.set_model(i)
		bike.wear(7)
		for frame in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := view.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(512, 288, Image.INTERPOLATE_LANCZOS)
		img.save_png(ProjectSettings.globalize_path("res://assets/ui/T_Bike_%s.png" % Catalog.BIKES[i].id))
		bike.free()
	view.size = Vector2i(2048, 2048)
	camera.fov = 34
	camera.look_at_from_position(Vector3(2.9, 0.62, 2.75), Vector3(0.0, 0.72, 0))
	var rider: Node3D = kind.new()
	rider.silent = true
	view.add_child(rider)
	rider.set_model(2)  # the Naked Triple shows no maker's name
	rider.wear(7)
	rider.rotation_degrees.x = -13.0
	for mi: MeshInstance3D in rider.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh and mi.mesh.resource_path.ends_with("BikeShade.res"):
			mi.visible = false
	for frame in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := view.get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	var used := shot.get_used_rect()
	var side := int(maxi(used.size.x, used.size.y) / 0.8)  # the bike fills four fifths of the icon
	var square := Image.create(side, side, false, Image.FORMAT_RGBA8)
	square.blit_rect(shot, used, (Vector2i(side, side) - used.size) / 2)
	square.fix_alpha_edges()
	square.generate_mipmaps()
	view.size = Vector2i(1024, 1024)
	rider.free()
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = ICON
	paint.set_shader_parameter("bike", ImageTexture.create_from_image(square))
	var tile := ColorRect.new()
	tile.size = Vector2(1024, 1024)
	tile.material = paint
	view.add_child(tile)
	for layer in 3:
		paint.set_shader_parameter("layer", layer)
		for frame in 2:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := view.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.save_png(ProjectSettings.globalize_path("res://assets/ui/%s.png" % ["icon", "icon_foreground", "icon_background"][layer]))
	quit()
