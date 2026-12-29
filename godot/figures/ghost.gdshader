shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_never;
// A fighter as a flat, see-through shape. The stencil lets every pixel be painted once only,
// so arms in front of the body and copies on top of each other don't add up. The fighters
// themselves mark their pixels too: a ghost never covers anyone.
stencil_mode read, write, compare_not_equal, 1;

uniform vec3 color : source_color;
uniform float alpha = 0.0;

void fragment() {
	ALBEDO = color;
	ALPHA = alpha;
}
