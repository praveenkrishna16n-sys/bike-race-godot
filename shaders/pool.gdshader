shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, depth_draw_never, fog_disabled;
// The pool of light a lamp throws on the ground, in its vertex colour.

uniform float power = 0.0;

void fragment() {
	float d = max(1.0 - length(UV * 2.0 - 1.0), 0.0);
	ALBEDO = COLOR.rgb * d * d * power;
}
