shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The windows of the spectators and the signs on the walls. After a knockout and at the end of a round they light up,
// in a wave that runs both ways round the arena from where it happened.
// COLOR.a = the luck of a window (whether somebody is in, how it blinks), UV.x = where it is, in turns round the
// middle, UV.y = 1 for a sign, which does not blink.

uniform float cheer = 0.0; // 0 to 1
uniform float reach = 1.0; // turns the wave has come so far to each side
uniform float from = 0.0; // turns

const float LIVED_IN = 0.72;
const vec3 LAMP = vec3(1.0, 0.90, 0.64);

varying float luck;
varying float place;
varying float is_sign;

void vertex() {
	luck = COLOR.a;
	place = UV.x;
	is_sign = UV.y;
}

void fragment() {
	bool sign_ = is_sign > 0.5;
	float away = abs(fract(place - from + 0.5) - 0.5);
	float up = away <= reach ? cheer : 0.0;
	if (!sign_) { // each at its own pace, at most twice a second
		up *= step(0.35, fract(luck * 7.0 + TIME * (0.9 + luck)));
	}
	up = ceil(up * 4.0) / 4.0;
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	vec3 calm = sign_ || luck < LIVED_IN ? color * 0.8 : vec3(0.030, 0.025, 0.028);
	ALBEDO = mix(calm, mix(color, LAMP, sign_ ? 0.35 : 0.7), up);
}
