shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, blend_mix, cull_disabled;
// Molten metal that runs through a channel in the floor to the grate. It creeps along dull and nearly black, and comes
// bright and fast in the one that feeds the fire which is about to burn.
// UV.x = metres from the wall, minus = before it, UV.y = -1 and 1 at the edges, UV2.x = which channel.

uniform float gone = 0.0; // metres it has run
uniform float front = 0.0; // metres from the wall that the bright metal has come, 0 = there is none
uniform float back = 0.0; // and where it ends, once no more comes

const float BAR = 0.55; // metres from one to the next
const vec3 IRON = vec3(0.030, 0.027, 0.026); // of the bars over it
const vec3 DARK = vec3(0.045, 0.013, 0.009);
const vec3 DULL = vec3(0.115, 0.024, 0.011);
const vec3 RED = vec3(0.40, 0.075, 0.018);
const vec3 ORANGE = vec3(0.80, 0.24, 0.035);

float chance(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float spots(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	return mix(mix(chance(i), chance(i + vec2(1, 0)), f.x), mix(chance(i + vec2(0, 1)), chance(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float waves = spots(vec2((UV.x - gone) * 1.3 + UV2.x * 9.0, UV.y * 1.4));
	waves -= abs(UV.y) * 0.18;
	bool hot = front > 0.0 && UV.x < front && (back > 0.0 ? UV.x > back : true);
	vec3 color = waves > 0.52 ? DULL : DARK;
	if (hot) {
		color = waves > 0.50 ? ORANGE : waves > 0.22 ? RED : DULL;
	}
	if (UV.x > 0.0 && abs(fract(UV.x / BAR) - 0.5) > 0.42) {
		color = IRON;
	}
	ALBEDO = color;
}
