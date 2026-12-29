extends Node3D
## Sparks and projectiles for the 3D test. Decoration only.

const HIT := Color("ffd27a")
const BLOCK := Color("8fd0e0")
const CORE := Color("fffbe8")

## A wave wider than this was charged: it flies upright, as tall as a fighter.
const BIG_WAVE := 0.8
const WAVE_TILT := PI / 3.0

var _shots: Array[MeshInstance3D] = []
var _sparks: Array[Dictionary] = []
var _lines := ImmediateMesh.new()
var _chance := RandomNumberGenerator.new() # looks only; the rules have their own


func _ready() -> void:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	_show(_lines, paint)


## Sparks thrown along the cut: `way` is where the blade was going.
func add_hit(event: Dictionary, way: Vector3) -> void:
	var stopped: bool = event.blocked or event.parried
	var heavy: bool = event.heavy or event.counter
	for i in 16 if heavy else 9:
		var spread := Vector3(_chance.randfn(0.0, 1.0), _chance.randfn(0.25, 1.0), _chance.randfn(0.0, 1.0))
		# A block throws them back every way, a hit mostly on along the cut.
		var speed := (way * (0.0 if stopped else 6.5) + spread * (3.2 if stopped else 1.7)) * _chance.randf_range(0.5, 1.4 if heavy else 1.1)
		_sparks.append({"at": event.position, "speed": speed, "age": 0.0, "lives": _chance.randf_range(0.10, 0.26 if heavy else 0.20),
			"wide": _chance.randf_range(0.018, 0.034), "color": BLOCK if stopped else HIT})
	# Four short rays where it landed, across the cut and along it.
	var across := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	for ray: Vector3 in [way, -way, across, -across]:
		_sparks.append({"at": event.position, "speed": ray * (4.2 if heavy else 2.6), "age": 0.0, "lives": 0.07, "wide": 0.06 if heavy else 0.04, "color": CORE})


## Every drawn frame.
func show_sparks(delta: float, eye: Vector3) -> void:
	_lines.clear_surfaces()
	for s in _sparks:
		s.age += delta
		s.speed += Vector3.DOWN * 14.0 * delta
		s.at += s.speed * delta
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s.age < s.lives)
	if _sparks.is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in _sparks:
		var left: float = 1.0 - s.age / s.lives
		var tail: Vector3 = s.at - s.speed * (0.02 + 0.03 * left)
		var side: Vector3 = (s.at - eye).cross(s.speed).normalized() * s.wide * left
		_lines.surface_set_color(CORE if left > 0.6 else s.color)
		for corner: Vector3 in [s.at + side, s.at - side, tail]:
			_lines.surface_add_vertex(corner)
	_lines.surface_end()


func show_projectiles(projectiles: Array, fraction: float) -> void:
	while _shots.size() < projectiles.size():
		_shots.append(_wave())
	for i in _shots.size():
		_shots[i].visible = i < projectiles.size()
		if _shots[i].visible:
			var p: Dictionary = projectiles[i]
			_shots[i].position = p.prev_position.lerp(p.position, fraction)
			_shots[i].basis = Basis.looking_at(p.velocity, Vector3.UP, true)
			if p.radius > BIG_WAVE:
				_shots[i].rotate_object_local(Vector3.BACK, WAVE_TILT)
			_shots[i].scale_object_local(Vector3.ONE * p.radius)


## A crescent of light, one metre in radius, flying towards +Z.
func _wave() -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	for layer: Array in [[0.42, Color("2b5f7a"), 0.0], [0.26, BLOCK, 0.01], [0.12, Color("f4fdff"), 0.02]]:
		for side: float in [-1.0, 1.0]: # the bright middle lies on top, seen from either side
			mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			mesh.surface_set_color(layer[1])
			for i in 17:
				var angle := lerpf(-1.25, 1.25, i / 16.0)
				var edge := Vector3(sin(angle) * 1.3, layer[2] * side, cos(angle) - 0.7)
				mesh.surface_add_vertex(edge)
				mesh.surface_add_vertex(edge - Vector3(0, 0, layer[0] * cos(angle * 1.2)))
			mesh.surface_end()
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	return _show(mesh, paint)


func _show(mesh: Mesh, paint: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
