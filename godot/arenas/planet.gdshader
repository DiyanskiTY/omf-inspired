shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// A banded giant that turns very slowly. Six flat colours and seven steps of light, like everything else.

uniform vec3 deep : source_color = vec3(0.05, 0.10, 0.11);
uniform vec3 middle : source_color = vec3(0.24, 0.37, 0.34);
uniform vec3 pale : source_color = vec3(0.84, 0.83, 0.66);
uniform vec3 sun = vec3(-0.75, 0.55, -0.55); // the way to it
uniform float turning = 0.003; // radians a second

const vec3 AXIS = vec3(0.3446, 0.9121, 0.2230);

varying vec3 at;

float hash(float x) {
	return fract(sin(x * 91.7) * 473.3);
}

float soft(float x) {
	float f = fract(x);
	return mix(hash(floor(x)), hash(floor(x) + 1.0), f * f * (3.0 - 2.0 * f));
}

void vertex() {
	at = NORMAL;
}

void fragment() {
	vec3 n = normalize(at);
	vec3 side = normalize(cross(AXIS, vec3(0.0, 0.0, 1.0)));
	float lon = atan(dot(n, side), dot(n, cross(side, AXIS))) + mod(TIME * turning, TAU);
	float lat = dot(n, AXIS);
	// Whole numbers in front of lon, or there would be a seam.
	float band = lat * 11.0 + 0.16 * sin(lon * 7.0 + lat * 40.0) + 0.10 * sin(lon * 17.0 - lat * 23.0);
	float k = floor((soft(band) * 0.65 + soft(band * 3.1 + 7.0) * 0.35) * 6.0) / 5.0;
	vec3 color = k < 0.5 ? mix(deep, middle, k * 2.0) : mix(middle, pale, k * 2.0 - 1.0);
	float light = floor(clamp(dot(n, normalize(sun)) * 0.75 + 0.30, 0.0, 1.0) * 7.0) / 7.0;
	ALBEDO = color * (0.05 + 0.62 * light);
}
