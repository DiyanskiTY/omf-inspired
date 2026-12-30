shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
// The panes in the floor: a dark tint over what is below, with slanted streaks of light.

uniform vec4 tint : source_color = vec4(0.03, 0.03, 0.05, 0.36);
uniform vec3 shine : source_color = vec3(0.66, 0.63, 0.69);

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float b = fract((at.x * 0.8 + at.z) * 0.135);
	float streak = step(0.80, b) * step(b, 0.90) + step(0.93, b) * step(b, 0.955);
	ALBEDO = mix(tint.rgb, shine, streak * 0.5);
	ALPHA = tint.a;
}
