shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, shadows_disabled;
// Your best lap, riding along: a pale see-through figure, brightest round its edges.
#include "res://shaders/colour.gdshaderinc"

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = to_screen(vec3(0.35, 0.72, 1.0) * 0.4);
	EMISSION = to_screen(vec3(0.35, 0.72, 1.0) * (0.12 + 0.9 * rim));
	ALPHA = 0.16 + 0.5 * rim;
}
