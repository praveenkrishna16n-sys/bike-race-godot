shader_type spatial;
// Shop signs and the boards and awnings in the shop's colours. UV = 0..1 over the part; UV2 = (which sign, what part):
// part 0 lettering, 1 plain board, 2 striped cloth, 3 a billboard (sign 0 or 1). COLOR.a: how brightly it is lit after dark.
#include "res://shaders/colour.gdshaderinc"

uniform sampler2D signs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;  // 2 x 8 signs, then 2 billboards
uniform float glow = 0.0;
varying flat float seed;

void vertex() {
	seed = fract(sin(dot(floor(MODEL_MATRIX[3].xz), vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float n = mod(floor(UV2.x + 0.5) + floor(seed * 16.0), 16.0);
	vec2 cell = vec2(floor(n / 8.0) , mod(n, 8.0));                      // signs n and n + 8 belong to the same kind of shop
	n = cell.y + cell.x * 8.0;
	vec2 corner = vec2(mod(n, 2.0) * 0.5, floor(n / 2.0) * 0.09375);
	vec3 board = to_light(textureLod(signs, corner + vec2(0.008, 0.012), 0.0).rgb);
	vec3 c = board;
	if (UV2.y < 0.5) {
		c = to_light(texture(signs, corner + clamp(UV, 0.01, 0.99) * vec2(0.5, 0.09375)).rgb);
	} else if (UV2.y > 2.5) {
		c = to_light(texture(signs, vec2(floor(UV2.x + 0.5) * 0.5, 0.75) + clamp(UV, 0.003, 0.997) * vec2(0.5, 0.25)).rgb);
	} else if (UV2.y > 1.5) {
		float bright = dot(board, vec3(0.3, 0.6, 0.1));
		vec3 other = bright > 0.35 ? vec3(0.32, 0.07, 0.05) : vec3(0.82, 0.79, 0.72);
		c = mix(board, other, step(0.5, fract(UV.x))) * (0.8 + 0.2 * UV.y);
	}
	ALBEDO = to_screen(c * COLOR.rgb);
	ROUGHNESS = UV2.y > 1.5 && UV2.y < 2.5 ? 0.9 : 0.45;
	EMISSION = to_screen(UV2.y > 1.5 && UV2.y < 2.5 ? vec3(0.0) : c * glow * COLOR.a);
	BACKLIGHT = UV2.y > 1.5 && UV2.y < 2.5 ? c * 0.5 : vec3(0.0);
}
