shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
stencil_mode write, 1;
// One dark pixel around every part that stands clear of what is behind it.

uniform sampler2D tones : source_color, filter_nearest, repeat_disable;
uniform float pixels = 1.0;
/// A part closer than this to the one behind it gets no line, in metres.
uniform float step_back = 0.06;
/// 1: hard, shiny parts are drawn with a line of this light, while the fighter's lights burn. Cloth and hair stay dark.
uniform float burn = 0.0;
/// The striking arm of a fighter who charges, see figure.gdshader. Its line of light grows to twice the width.
uniform float charge = 0.0;
uniform float charge_left = 0.0;
uniform vec3 light : source_color;
uniform float shock = 0.0; // see figure.gdshader
uniform vec3 shocked_by = vec3(0.50, 0.86, 1.0);
uniform vec2 surface[16]; // shine, glow

varying flat float code;
varying flat float lit;

void vertex() {
	int zone = int(UV2.x + 0.5) / 128;
	code = UV2.x - 128.0 * float(zone);
	lit = zone == 0 ? 0.0 : clamp((zone > 3 ? charge_left : charge) * 2.2 - 0.6 * float((zone - 1) % 3), 0.0, 1.0);
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * vec4(at * (1.0 + step_back / length(at)), 1.0);
	vec2 way = (PROJECTION_MATRIX * vec4(MODELVIEW_NORMAL_MATRIX * NORMAL, 0.0)).xy * VIEWPORT_SIZE;
	clip.xy += way / max(length(way), 0.0001) * (pixels + lit + step(0.4, shock)) * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	int material = int(code + 0.5) / 8;
	ALBEDO = mix(texelFetch(tones, ivec2(0, material), 0).rgb * 0.4, light, max(lit, burn * step(0.25, surface[material].x)));
	ALBEDO = mix(ALBEDO, shocked_by * shocked_by * 0.1, shock); // dark, or he is lost on a panel that shocks, or in the fire
}
