shader_type spatial;
render_mode unshaded, shadows_disabled;
// Molten metal seen from above, far below the floor: dark crust that drifts, and glows where it breaks open.

uniform float scale = 0.30; // pieces of crust in a metre
uniform float bright = 1.0;
uniform vec2 drift = vec2(0.05, 0.0); // pieces a second

const vec3 HOT = vec3(0.90, 0.30, 0.05);
const vec3 RED = vec3(0.42, 0.075, 0.018);
const vec3 DULL = vec3(0.13, 0.022, 0.010);
const vec3 CRUST = vec3(0.034, 0.011, 0.009);

varying vec3 at;

vec2 chance(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 437.5);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = at.xz * scale + TIME * drift;
	vec2 cell = floor(p);
	float near = 9.0;
	float next = 9.0;
	for (int i = -1; i <= 1; i++) {
		for (int j = -1; j <= 1; j++) {
			vec2 q = vec2(float(i), float(j));
			float far = length(q + chance(cell + q) - fract(p));
			next = far < near ? near : min(next, far);
			near = min(near, far);
		}
	}
	float gap = next - near; // 0 in the middle of a crack
	ALBEDO = (gap < 0.05 ? HOT : gap < 0.13 ? RED : gap < 0.24 ? DULL : CRUST) * bright;
}
