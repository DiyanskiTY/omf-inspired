extends Node3D
## Grey floor with a metre grid, and low walls you only see from the inside, so
## the wall behind you never blocks the camera.

const WALL_HEIGHT := 1.2
const FLOOR := "shader_type spatial;
varying vec3 at;
void vertex() { at = VERTEX; }
float line(vec2 p, float width) {
	vec2 edge = abs(fract(p - 0.5) - 0.5) / fwidth(p);
	return 1.0 - clamp(min(edge.x, edge.y) - width, 0.0, 1.0);
}
void fragment() {
	vec3 grey = vec3(0.115, 0.13, 0.155);
	grey = mix(grey, vec3(0.16, 0.18, 0.21), line(at.xz, 0.0) * 0.6);
	ALBEDO = mix(grey, vec3(0.27, 0.31, 0.36), line(at.xz / 5.0, 0.5));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}"


func setup(half: Vector2) -> void:
	for old in get_children():
		old.queue_free()
	var shader := Shader.new()
	shader.code = FLOOR
	var paint := ShaderMaterial.new()
	paint.shader = shader
	var ground := PlaneMesh.new()
	ground.size = half * 2.0
	_add(ground, paint, Transform3D.IDENTITY)
	# A quad faces its own +Z: turn each one towards the middle.
	for wall: Array in [[Vector3(0, 0, -half.y), 0.0, half.x], [Vector3(half.x, 0, 0), -PI / 2, half.y], [Vector3(0, 0, half.y), PI, half.x], [Vector3(-half.x, 0, 0), PI / 2, half.y]]:
		var turned := Basis(Vector3.UP, wall[1])
		_wall(wall[0] + Vector3.UP * WALL_HEIGHT / 2.0, turned, wall[2] * 2.0, WALL_HEIGHT, Color("3b424e"))
		_wall(wall[0] + Vector3.UP * (WALL_HEIGHT + 0.06), turned, wall[2] * 2.0, 0.12, Color("d08a3a"))


func _wall(at: Vector3, turned: Basis, width: float, height: float, color: Color) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(width, height)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 1.0
	_add(quad, paint, Transform3D(turned, at))


func _add(mesh: Mesh, paint: Material, where: Transform3D) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.transform = where
	add_child(node)
