shader_type spatial;
render_mode unshaded, fog_disabled;
stencil_mode write, 1; // ghosts (ghost.gdshader) stay off every fighter
// The pixel look of the sprites (tools/sprites/painter.c) on a 3D figure: every
// material has six flat tones. The light comes from the upper left of the
// screen whichever way the camera looks, as in the drawings.
// The mesh carries: UV = place on the part (-1..1), UV2 = material * 8 + detail
// and the detail's size, COLOR.a = how open the spot is (creases are dark).

uniform sampler2D tones : source_color, filter_nearest, repeat_disable; // 8 tones x materials
uniform vec2 surface[16]; // shine, glow
uniform float flash = 1.0;
uniform float burn = 0.0; // how brightly the lights burn on top of their own glow
uniform float charge = 0.0; // 0 to 1: the striking arm lights up from the hand to the shoulder
uniform float charge_left = 0.0; // the same for the other arm
uniform float power = 0.0; // 0 to 1: the tips of long hair glow
uniform vec3 gold : source_color;
uniform float shock = 0.0; // 0 to 1: electricity runs through the whole body, or fire over it
uniform vec3 shocked_by = vec3(0.50, 0.86, 1.0); // in this light

const vec3 KEY_LIGHT = vec3(-0.506, -0.409, 0.759); // right, away, up
const vec3 EDGE = vec3(0.62, 0.62, 0.42);
const float PIECES = 7.0; // a strand of hair, in tools/sprites/vex_look.py

varying flat vec2 paint;

// zone: 1 the hand, 2 the forearm, 3 the upper arm, 4 to 6 the same on the left, 0 all the rest
float lit_up(int zone) {
	return zone == 0 ? 0.0 : clamp((zone > 3 ? charge_left : charge) * 2.2 - 0.6 * float((zone - 1) % 3), 0.0, 1.0);
}

void vertex() {
	paint = UV2;
}

void fragment() {
	mat3 to_world = mat3(INV_VIEW_MATRIX);
	vec3 right = to_world[0];
	mat3 to_screen = transpose(mat3(right, cross(vec3(0.0, 1.0, 0.0), right), vec3(0.0, 1.0, 0.0)));
	vec3 n = to_screen * (to_world * normalize(NORMAL));
	vec3 to_eye = to_screen * (to_world * normalize(VIEW));

	int code = int(paint.x + 0.5);
	float lit = lit_up(code / 128);
	code %= 128;
	int material = code / 8;
	int detail = code % 8;
	float open = COLOR.a;
	float facing_light = max(dot(n, normalize(KEY_LIGHT + to_eye)), 0.0);

	float light = 0.085 + 0.27 * (n.z * 0.5 + 0.5) * (0.35 + 0.65 * open);
	light += 0.60 * pow(max(dot(n, KEY_LIGHT), 0.0), 1.15) * smoothstep(0.0, 0.6, open);
	light += surface[material].x * pow(facing_light, 26.0);
	light += 0.42 * max(dot(n, EDGE), 0.0) * pow(1.0 - clamp(dot(n, to_eye), 0.0, 1.0), 1.6) * (0.4 + 0.6 * open);

	if (detail == 1 && UV.y < -paint.y) {
		material += 1; // trim along the lower edge
	} else if (detail == 2) {
		float band = fract((UV.y * 0.5 + 0.5) * paint.y);
		light += band < 0.2 ? -0.26 : band > 0.84 ? 0.12 : 0.0;
	} else if (detail == 3 && abs(UV.x) < paint.y) {
		light -= 0.24; // seam
	} else if (detail == 6) { // brighter in four steps towards the tip
		float down = paint.y - (0.5 - UV.y * 0.5) / PIECES;
		lit = max(lit, power * ceil(clamp((down - 0.5) * 2.0, 0.0, 1.0) * 4.0) / 4.0);
	}

	int tone = int(clamp(light, 0.0, 0.999) * 6.0);
	if (surface[material].y > 0.0) {
		tone = facing_light < 0.55 && burn + lit < 0.5 ? 4 : 5;
	}
	float bright = surface[material].y > 0.0 ? flash + burn + lit : flash;
	vec3 color = texelFetch(tones, ivec2(tone, material), 0).rgb * bright;
	color = mix(color, gold * (0.55 + 0.2 * float(tone)), 0.75 * lit); // still six flat tones, of light now
	color = mix(color, shocked_by * (0.12 + 0.20 * float(tone)), shock);
	ALBEDO = min(color, vec3(1.0));
}
