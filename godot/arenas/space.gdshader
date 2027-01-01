shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled, depth_draw_never;
// The sky round the arena, on the inside of a huge ball: night, faint clouds in flat steps, stars one pixel block each.

uniform vec3 night : source_color = vec3(0.034, 0.022, 0.040);
uniform vec3 cloud : source_color = vec3(0.170, 0.075, 0.120);

varying vec3 way;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float soft(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float sum = 0.0;
	for (int k = 0; k < 8; k++) {
		vec3 corner = vec3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1));
		vec3 share = mix(1.0 - f, f, corner);
		sum += hash(i + corner + 17.0) * share.x * share.y * share.z;
	}
	return sum;
}

void vertex() {
	way = VERTEX;
}

void fragment() {
	vec3 d = normalize(way);
	float mist = soft(d * vec3(4.0, 9.0, 4.0)) * 0.6 + soft(d * vec3(9.0, 21.0, 9.0)) * 0.4;
	vec3 color = mix(night, cloud, step(0.52, mist) * 0.4 + step(0.62, mist) * 0.4);
	vec3 spot = floor(d * 230.0);
	color += step(0.9965, hash(spot)) * (0.25 + 0.75 * hash(spot + 3.0));
	ALBEDO = color;
}
