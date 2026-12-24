// The shaders reckon in linear light. The web's renderer hands out pictures and colours still encoded for the screen and
// wants ALBEDO, EMISSION and the sky's COLOR encoded too; the other renderers do both conversions themselves.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 to_light(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

vec3 to_screen(vec3 c) {
	return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0));
}
#else
vec3 to_light(vec3 c) {
	return c;
}

vec3 to_screen(vec3 c) {
	return c;
}
#endif
