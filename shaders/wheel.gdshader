shader_type spatial;
// Car wheels, all in one mesh with the car: each turns about its own axle. UV2 = the axle's x and y; vertex colours are sRGB.
#include "res://shaders/colour.gdshaderinc"

uniform float roll = 0.0;  // radians

void vertex() {
	mat2 turn = mat2(vec2(cos(roll), -sin(roll)), vec2(sin(roll), cos(roll)));
	VERTEX.xy = turn * (VERTEX.xy - UV2) + UV2;
	NORMAL.xy = turn * NORMAL.xy;
}

void fragment() {
	ALBEDO = to_screen(pow(COLOR.rgb, vec3(2.2)));
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
}
