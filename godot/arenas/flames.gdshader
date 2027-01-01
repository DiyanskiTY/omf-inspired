shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, blend_mix, cull_disabled;
// Flames standing on a grate: tongues in three flat colours that climb and taper. They are thin and have gaps, and get
// see-through towards their tips, or whoever stands behind them could not be seen.
// UV = metres along the sheet, 0 at the floor to 1 at the top. UV2 = which sheet, how tall it is (metres).

uniform float strength = 1.0; // how high they reach now

const vec3 HOT = vec3(1.0, 0.66, 0.18);
const vec3 ORANGE = vec3(0.98, 0.33, 0.04);
const vec3 RED = vec3(0.62, 0.09, 0.02);

varying flat float sheet;
varying float tall;

float chance(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float spots(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	return mix(mix(chance(i), chance(i + vec2(1, 0)), f.x), mix(chance(i + vec2(0, 1)), chance(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	sheet = UV2.x;
	tall = UV2.y;
}

void fragment() {
	float clock = floor(TIME * 20.0) / 20.0;
	float up = UV.y / max(strength, 0.01);
	if (up > 1.0) {
		discard;
	}
	vec2 at = vec2(UV.x * 2.4 + sheet * 7.3, UV.y * tall * 1.5 - clock * 2.6);
	float heat = spots(at) * 0.65 + spots(at * 2.3 + 5.0) * 0.35;
	heat -= up * 0.62 - 0.12;
	if (heat < 0.34) {
		discard;
	}
	ALBEDO = heat > 0.60 ? HOT : heat > 0.45 ? ORANGE : RED;
	ALPHA = mix(0.85, 0.30, ceil(up * 4.0) / 4.0);
}
