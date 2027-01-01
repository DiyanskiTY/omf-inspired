shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, blend_mix, cull_disabled;
// A grate in the floor that fire comes out of. At rest: dark slots between bars. Then it warns like a panel
// (panel.gdshader): a yellow rim, and a glow that grows from the middle of the grate to that rim. Then it burns.
// UV = radians from the middle of the arc, metres from the middle of the arena. UV2.x = metres up a side, 0 = it lies.

uniform float from = 7.2; // metres; what lies outside of these two is safe
uniform float to = 8.8;
uniform float half_wide = 0.56; // radians
uniform bool lit = false;
uniform float grown = 0.0; // 0 to 1 while it warns
uniform float live = 0.0; // 1 while it burns, and down to 0 at its end

const float RIM_WIDE = 0.11;
const float SLOT = 0.42; // metres from one bar to the next
const vec3 BAR = vec3(0.045, 0.042, 0.045);
const vec3 HOLE = vec3(0.012, 0.008, 0.008);
const vec3 DULL = vec3(0.10, 0.018, 0.006);
const vec3 EMBER = vec3(0.55, 0.10, 0.015);
const vec3 ORANGE = vec3(0.95, 0.30, 0.03);
const vec3 HOT = vec3(1.0, 0.62, 0.16);
const vec3 YELLOW = vec3(1.0, 0.80, 0.22);
const vec3 PALE = vec3(1.0, 0.97, 0.78);

float chance(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float spots(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	return mix(mix(chance(i), chance(i + vec2(1, 0)), f.x), mix(chance(i + vec2(0, 1)), chance(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float along = UV.x * (from + to) / 2.0;
	float out_ = min(UV.y - from, to - UV.y); // metres to the edge of it
	float edge = UV2.x > 0.0 ? 1.0 : out_;
	edge = min(edge, (half_wide - abs(UV.x)) * UV.y);
	bool rim = edge < RIM_WIDE;
	float across = abs(fract(along / SLOT) - 0.5) * SLOT; // 0 in the middle of a slot
	float rung = UV2.x > 0.0 ? 1.0 : abs(fract((UV.y - from) / 0.40) - 0.5) * 0.40;
	bool bar = across > SLOT * 0.5 - 0.045 || UV2.x <= 0.0 && rung > 0.165;
	float waves = spots(vec2(along * 2.2, UV.y * 2.2 - floor(TIME * 12.0) / 12.0 * 1.4)); // it crawls and never flashes
	vec3 color = bar ? BAR : mix(HOLE, DULL, step(0.55, waves));
	if (live > 0.0) {
		float heat = ceil(live * 3.0) / 3.0;
		color = bar ? EMBER * 0.45 * heat : mix(EMBER, waves > 0.5 ? HOT : ORANGE, heat);
		color = rim ? mix(EMBER, ORANGE, heat) : color;
	} else if (lit) {
		bool last = grown > 0.82;
		float front = (1.0 - grown) * (to - from) / 2.0;
		bool full = UV2.x > 0.0 || out_ > front;
		color = bar ? BAR : full ? (last ? ORANGE : mix(EMBER, ORANGE, step(0.5, waves) * 0.5)) : DULL;
		color = full && out_ < front + 0.07 && UV2.x <= 0.0 ? YELLOW : color;
		color = rim ? (last ? PALE : YELLOW) : color;
	} else if (rim) {
		color = BAR * 1.9;
	}
	ALBEDO = color;
}
