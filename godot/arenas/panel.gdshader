shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, blend_mix;
// A panel in the floor: seven hexagons. First it warns: a yellow rim, and in every hexagon a yellow one that grows
// until it is full. Then it shocks: blue-white, with lightning in it. The two differ in shape and brightness too.
// UV.x = 0 in the middle of a hexagon to 1 at its edge, COLOR.r = 1 along the outside of the panel.

uniform float grown = 0.0; // 0 to 1 while it warns
uniform float live = 0.0; // 1 while it shocks, and down to 0 at its end
uniform float half_tile = 0.775;

// Darker than a hit, which is yellow or white: it has to stand out from all of these.
const vec3 AMBER = vec3(0.42, 0.23, 0.03);
const vec3 ORANGE = vec3(0.60, 0.36, 0.05);
const vec3 YELLOW = vec3(1.0, 0.80, 0.22);
const vec3 PALE = vec3(1.0, 0.97, 0.78);
const vec3 DEEP = vec3(0.04, 0.18, 0.40);
const vec3 BLUE = vec3(0.16, 0.52, 0.82);
const vec3 WHITE = vec3(0.96, 1.0, 1.0);

varying vec3 at;

float chance(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float spots(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	return mix(mix(chance(i), chance(i + vec2(1, 0)), f.x), mix(chance(i + vec2(0, 1)), chance(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float edge = (1.0 - UV.x) * half_tile; // metres
	bool outside = COLOR.r > 0.5 && edge < 0.11;
	if (live > 0.0) {
		vec2 drift = vec2(0.8, 0.5) * floor(TIME * 18.0) / 18.0; // it crawls: an area this large must not flash
		float vein = abs(spots(at.xz * 2.3 + drift) - 0.5) + abs(spots(at.xz * 5.1 - drift * 3.0) - 0.5) * 0.35;
		ALBEDO = outside || vein < 0.04 ? WHITE : vein < 0.14 || edge < 0.05 ? BLUE : DEEP;
		ALPHA = (ALBEDO == DEEP ? 0.80 : 1.0) * ceil(live * 3.0) / 3.0;
	} else {
		bool last = grown > 0.82;
		bool full = UV.x < grown;
		ALBEDO = outside ? (last ? PALE : YELLOW) : full ? (UV.x > min(grown, 0.94) - 0.08 ? YELLOW : last ? ORANGE : AMBER) : AMBER;
		ALPHA = outside ? 1.0 : full ? 0.88 : edge < 0.04 ? 0.7 : 0.22;
	}
}
