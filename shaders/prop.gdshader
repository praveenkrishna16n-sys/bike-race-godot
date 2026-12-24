shader_type spatial;
// Every small part without a texture of its own: vertex colours (sRGB) with a little grime.
// UV = (light given off, 1 = only after dark), UV2 = (roughness, metalness).
#include "res://shaders/colour.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float grime = texture(noise, vec2(at.x + at.z, at.y + at.z * 0.6) * 0.31).g;
	ALBEDO = to_screen(c * (0.82 + 0.36 * grime));
	ROUGHNESS = clamp(UV2.x * (0.75 + 0.5 * grime), 0.03, 1.0);
	METALLIC = UV2.y;
	EMISSION = to_screen(c * UV.x * mix(1.0, night, UV.y));
}
