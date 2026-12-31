shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A live wire. The mesh is a flat strip: UV.x = metres along it, UV.y = -1 and 1 at its edges, UV2.x = its number,
// NORMAL = the way it is wide. It never gets thinner than a pixel, sparks run along it, and where somebody hangs on
// it the whole piece blazes.

uniform vec3 dim : source_color = vec3(0.20, 0.50, 0.72);
uniform vec3 blue : source_color = vec3(0.45, 0.88, 1.0);
uniform vec3 white : source_color = vec3(0.95, 1.0, 1.0);
uniform float thick = 0.013; // half of it, in metres
uniform float jumps = 0.22; // how far a spark leaves the wire
uniform vec2 blaze = vec2(0.0); // metres along it, and how much: 0 to 1

const float APART = 7.5; // metres from one spark to the next

varying float hot;

float chance(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	float now = floor(TIME * 20.0);
	float way = mod(UV2.x, 2.0) < 0.5 ? 1.0 : -1.0;
	float on = fract(UV.x / APART - way * now * 0.045 + chance(vec2(UV2.x, 3.0)));
	hot = smoothstep(0.0, 0.05, on) * (1.0 - smoothstep(0.10, 0.16, on));
	hot = max(hot, blaze.y * (1.0 - smoothstep(1.2, 2.6, abs(UV.x - blaze.x))));
	float far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float half_width = max(thick * (1.0 + 1.2 * hot), 0.00105 * far * (1.0 + 0.8 * hot));
	float off = (chance(vec2(floor(UV.x * 6.0 + 0.5), now + UV2.x)) - 0.5) * jumps * hot;
	VERTEX += NORMAL * (off + UV.y * half_width);
}

void fragment() {
	ALBEDO = hot > 0.55 ? white : hot > 0.08 ? blue : dim;
}
