shader_type spatial;
render_mode specular_disabled;
// A painted floor that goes up and down: one picture of all of it seen from above lies on every level and on the steps
// of the stairs. COLOR says how dark this level is. Where the picture is see-through there is nothing.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 size = vec2(30.0); // metres the picture covers

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec4 paint = texture(picture, at / size + 0.5);
	if (paint.a < 0.25) { // thin bars between two slots still show far away
		discard;
	}
	ALBEDO = paint.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
}
