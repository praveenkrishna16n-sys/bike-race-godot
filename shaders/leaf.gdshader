shader_type spatial;
render_mode cull_disabled;
// Leaves, needles, grass: cards that sway. Normals point out from the middle of the plant, so it is shaded as one soft shape.
// Vertex colour = tint (0.5 = as painted), alpha = how far it sways.
#include "res://shaders/colour.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_disable;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(TIME * 0.9 + at.x * 0.11 + at.z * 0.07);
	VERTEX.xz += COLOR.a * vec2(0.09 * gust + 0.035 * sin(TIME * 3.1 + at.x * 1.7), 0.05 * sin(TIME * 2.3 + at.z * 1.9));
}

void fragment() {
	vec4 t = texture(leaves, UV);
	t.rgb = to_light(t.rgb);
	ALBEDO = to_screen(t.rgb * COLOR.rgb * 2.0);
	vec3 flat_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	ALPHA = t.a * smoothstep(0.1, 0.45, abs(dot(flat_normal, VIEW)));  // a card seen edge-on would show as a line
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // undo the flip for back faces
	}
	BACKLIGHT = t.rgb * vec3(0.55, 0.6, 0.25);
	ROUGHNESS = 0.75;
	SPECULAR = 0.08;
}
