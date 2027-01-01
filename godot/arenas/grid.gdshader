shader_type spatial;
render_mode specular_disabled;
// The floor of a grey arena (grey_arena.gd): plates, a stronger line every other one, and a ring in the middle.
// With `ground` it is what lies outside, which gets lost in the background.

const float PLATE = 2.5; // metres
const float RING = 5.0;

uniform vec3 dark : source_color;
uniform vec3 light : source_color;
uniform vec3 line : source_color;
uniform vec3 behind : source_color;
uniform bool ground = false;
uniform float brightest = 1.0; // what a floor painted white is multiplied with
uniform float ends = 90.0; // metres from the middle at which the ground is gone

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// How much of this pixel a line covers that is `far` metres away and `wide` across; `sees` = metres in a pixel.
float drawn(float far, float wide, float sees) {
	return clamp((wide * 0.5 - far) / sees + 0.5, 0.0, 1.0) * min(wide / sees, 1.0);
}

float lines(float apart, float wide) {
	vec2 far = abs(fract(at.xz / apart + 0.5) - 0.5) * apart;
	vec2 sees = max(fwidth(at.xz), vec2(1e-4));
	return max(drawn(far.x, wide, sees.x), drawn(far.y, wide, sees.y));
}

void fragment() {
	vec2 plate = floor(at.xz / PLATE);
	vec2 sees = fwidth(at.xz);
	float even = mix(mod(plate.x + plate.y, 2.0), 0.5, clamp(max(sees.x, sees.y) / PLATE, 0.0, 1.0));
	vec3 paint = mix(dark, light, even);
	paint = mix(paint, line, lines(PLATE, 0.03) * 0.5);
	paint = mix(paint, line, lines(PLATE * 2.0, 0.07));
	float from_middle = length(at.xz);
	if (!ground) {
		paint = mix(paint, line, drawn(abs(from_middle - RING), 0.16, max(fwidth(from_middle), 1e-4)));
	}
	ROUGHNESS = 1.0;
	float gone = ground ? smoothstep(ends * 0.3, ends, from_middle) : 0.0;
	ALBEDO = paint * COLOR.rgb * brightest * (1.0 - gone); // the colour says how high this floor is
	EMISSION = behind * gone;
}
