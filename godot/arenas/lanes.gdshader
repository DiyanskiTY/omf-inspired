shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, blend_mix;
// Light that runs along the lines in the floor into the middle, and faster before the middle charges.
// UV.x = metres still to go, UV.y = -1 and 1 at the edges of the strip.

uniform float gone = 0.0; // metres the lights have run
uniform float apart = 7.0; // metres from one to the next
uniform float near = 0.0; // 0 = calm, 1 = the middle charges
uniform float power = 1.0; // 0 while the middle shocks: then it has taken all of it

const vec3 DIM = vec3(0.055, 0.032, 0.105);
const vec3 CALM = vec3(0.30, 0.20, 0.52);
const vec3 VIOLET = vec3(0.48, 0.34, 0.80);
const vec3 PALE = vec3(0.80, 0.71, 0.98);

void fragment() {
	float behind = fract((UV.x + gone) / apart); // 0 at the head of a light, 1 at the next one
	float long = mix(0.16, 0.62, near);
	bool tail = power > 0.5 && behind < long;
	bool head = tail && behind < 0.05 + 0.05 * near;
	if (abs(UV.y) > (tail ? 1.0 - 0.7 * behind / long : 0.45)) {
		discard;
	}
	ALBEDO = head ? mix(VIOLET, PALE, near) : tail ? mix(CALM, VIOLET, near) : DIM;
	ALPHA = tail ? 1.0 : 0.8;
}
