shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, blend_mix;
// The core of an arena, the disc in its middle. First it warns, in yellow: hexagon after hexagon fills from the middle
// out to the rim, and when the rim is reached it shocks: blue, with lightning in it. The colours of a panel (panel.gdshader),
// but calmer, because it can fill the whole screen.

uniform float radius = 6.7; // metres; what lies further out is safe
uniform float grown = 0.0; // 0 to 1 while it warns
uniform float live = 0.0; // 1 while it shocks, and down to 0 at its end

const float TILE = 1.55; // the hexagons the floor is painted with
const float RIM_WIDE = 0.16;
const vec3 AMBER = vec3(0.30, 0.17, 0.03);
const vec3 ORANGE = vec3(0.42, 0.25, 0.04);
const vec3 YELLOW = vec3(1.0, 0.80, 0.22);
const vec3 PALE = vec3(1.0, 0.97, 0.78);
const vec3 DEEP = vec3(0.03, 0.13, 0.30);
const vec3 BLUE = vec3(0.12, 0.42, 0.70);
const vec3 WHITE = vec3(0.80, 0.94, 1.0);

varying vec3 at;

float chance(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float spots(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	return mix(mix(chance(i), chance(i + vec2(1, 0)), f.x), mix(chance(i + vec2(0, 1)), chance(i + vec2(1, 1)), f.x), f.y);
}

// The way to here from the middle of the hexagon this spot lies in.
vec2 from_hexagon(vec2 p) {
	vec2 cell = vec2(TILE, TILE * sqrt(3.0));
	vec2 a = p - round(p / cell) * cell;
	vec2 b = p - (floor(p / cell) + 0.5) * cell;
	return dot(a, a) < dot(b, b) ? a : b;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float far = length(at.xz);
	if (far >= radius) {
		discard;
	}
	vec2 inside = from_hexagon(at.xz);
	float edge = TILE / 2.0 - max(abs(inside.x), abs(inside.x) * 0.5 + abs(inside.y) * sqrt(3.0) / 2.0);
	bool rim = far > radius - RIM_WIDE;
	if (live > 0.0) {
		vec2 drift = vec2(0.8, 0.5) * floor(TIME * 18.0) / 18.0; // it crawls: an area this large must not flash
		float vein = abs(spots(at.xz * 1.3 + drift) - 0.5) + abs(spots(at.xz * 3.7 - drift * 3.0) - 0.5) * 0.35;
		ALBEDO = rim || vein < 0.02 ? WHITE : vein < 0.07 || edge < 0.04 ? BLUE : DEEP;
		ALPHA = (ALBEDO == DEEP ? 0.75 : 1.0) * ceil(live * 3.0) / 3.0;
	} else {
		float front = grown * (radius + TILE * 0.6); // some of the outermost have their middle outside
		float middle = length(at.xz - inside); // of its hexagon
		bool full = middle < front;
		bool newest = full && middle > front - TILE * 0.8;
		bool last = grown > 0.82;
		ALBEDO = rim ? (last ? PALE : YELLOW) : newest && edge < 0.12 ? YELLOW : full && last ? ORANGE : AMBER;
		ALPHA = rim || newest && edge < 0.12 ? 1.0 : full ? (edge < 0.05 ? 0.45 : 0.80) : edge < 0.04 ? 0.6 : 0.20;
	}
}
