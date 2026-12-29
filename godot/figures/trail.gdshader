shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// The streak behind a blade: UV.x runs from the tip inwards, UV.y from old to new.
// `faint` draws the wide arc that stays in the air behind it.

uniform vec3 outer : source_color;
uniform vec3 middle : source_color;
uniform vec3 core : source_color;
uniform bool faint = false;

void fragment() {
	if (faint) {
		ALBEDO = middle;
		ALPHA = (UV.x < 0.12 ? 0.30 : UV.x < 0.4 ? 0.17 : 0.07) * UV.y;
	} else if (UV.x < 0.2 && UV.y > 0.3) {
		ALBEDO = core;
	} else if (UV.x < 0.52) {
		ALBEDO = middle;
		ALPHA = 0.92 * UV.y + 0.08;
	} else {
		ALBEDO = outer;
		ALPHA = 0.59 * UV.y;
	}
}
