shader_type spatial;
// The river: two sets of ripples drifting past each other over dark water.
#include "res://shaders/colour.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = at.xz;
	vec2 a = texture(noise, p / 9.0 + vec2(TIME * 0.02, 0.0)).rg + texture(noise, p.yx / 5.0 - vec2(TIME * 0.03, TIME * 0.011)).gb - 1.0;
	float far = clamp(-VERTEX.z / 160.0, 0.0, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(a.x * 0.3 * (1.0 - 0.75 * far), 1.0, a.y * 0.3 * (1.0 - 0.75 * far), 0.0)).xyz);
	ALBEDO = to_screen(vec3(0.025, 0.055, 0.05));
	ROUGHNESS = 0.08;
	SPECULAR = 0.75;
}
