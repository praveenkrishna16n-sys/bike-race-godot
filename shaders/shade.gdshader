shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
// The soft dark patch under a vehicle; vertex alpha says how dark.

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = COLOR.a;
}
