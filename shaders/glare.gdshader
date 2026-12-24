shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, depth_draw_never, fog_disabled, cull_disabled;
// Glare round a lamp. All corners of its quad sit on the lamp itself (UV says which corner, UV2.x how far it reaches) and
// are spread out here to face the viewer. NORMAL is the way the lamp shines, COLOR.a how much that matters: 0 is seen
// from all round. UV2.y: how much of it there is in daylight.

uniform float power = 0.0;
varying vec3 light;
varying vec2 corner;

void vertex() {
	corner = UV * 2.0 - 1.0;
	vec3 lamp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = length(lamp);
	float seen = smoothstep(-0.05, 0.7, dot(normalize(MODELVIEW_NORMAL_MATRIX * NORMAL), -lamp / far));
	light = pow(COLOR.rgb, vec3(2.2)) * mix(1.0, seen, COLOR.a) * max(power, UV2.y);
	lamp *= 1.0 - min(0.3 / far, 0.5);  // a touch nearer than the lamp, so its own housing doesn't cut it
	lamp.xy += corner * UV2.x * (1.0 + far * 0.01);
	POSITION = PROJECTION_MATRIX * vec4(lamp, 1.0);
}

void fragment() {
	float d = max(1.0 - length(corner), 0.0);
	ALBEDO = light * (0.5 * d * d * d + 3.0 * pow(d, 10.0));
}
