extends Node3D
## "Orbit", the arena of the aliens (DECISIONS #72): a floor of glass and dark bronze in the middle
## of a ring of spectators, stars below and a banded planet beside it. Looks only: the rules know
## a flat square and four walls, and nothing here can be touched.
##
## Floor and wall are painted by tools/arenas/orbit.py. The rest is built here out of flat-coloured
## boxes and posts. The camera often stands behind a wall, so each wall hides while you look over
## it from outside, and everything else stays low or far away (tested in camera_test.gd).

const FLOOR: Texture2D = preload("res://arenas/orbit_floor.png")
const LIGHTS: Texture2D = preload("res://arenas/orbit_lights.png")
const WALL: Texture2D = preload("res://arenas/orbit_wall.png")
const GLASS := preload("res://arenas/glass.gdshader")
const SPACE := preload("res://arenas/space.gdshader")
const PLANET := preload("res://arenas/planet.gdshader")
const WIRE := preload("res://arenas/wire.gdshader")

const WALL_HEIGHT := 1.2
const WALL_PIECE := 5.0 ## metres of wall in the picture
const OUT: Array[Vector3] = [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT]
## The live wire round the arena: how high it runs (metres), how far inside the wall, how much it hangs through
## between two posts, and how long one of its pieces is. The strip on the floor below shows it from outside as well.
const WIRES: Array[float] = [0.5, 0.95, 1.4, 1.85]
const WIRE_INSIDE := 0.1
const HANGS := 0.05
const WIRE_PIECE := 1.0 / 6.0
const STRIP_INSIDE := 0.3
const BLAZE_FADES := 0.35 ## seconds

const BRONZE := Color("a59c8e")
const STONE := Color("6d675e")
const SHADE := Color("4a463f")
const VIOLET := Color("9a78d8")
const ELECTRIC := Color("73e0ff")
const WINDOWS: Array[Color] = [Color("c9b6f2"), Color("8f78d0"), Color("e6d7b8")]

const BEHIND := 23.0 ## metres from the corners to the ring of spectators; the camera comes as far as 16
const SEAT_ROWS := 5

var _half := Vector2.ZERO
var _corner := 0.0 ## metres from the middle to a corner
var _stands := 0.0 ## and to the ring of spectators
var _walls: Array[Node3D] = [] ## each with all that stands on it, in the order of OUT
var _wired := false
var _live: Array[ShaderMaterial] = [] ## the wire of each wall, in the same order
var _blaze: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
## What is being built: one mesh that takes light, one that glows.
var _lit: SurfaceTool
var _glow: SurfaceTool


## Builds the arena for these half extents, once. `wired`: there is a wire on the walls that shocks.
func setup(half: Vector2, wired := false) -> void:
	if half == _half and wired == _wired:
		return
	_half = half
	_wired = wired
	_live.clear()
	_corner = half.length()
	_stands = _corner + BEHIND
	_walls.clear()
	for old in get_children():
		old.queue_free()
	_floor()
	for i in 4:
		_wall(i)
	_sky()
	_begin()
	_platform()
	_spectators()
	_floating_stones()
	_finish(self)


func _process(delta: float) -> void:
	for i in _live.size():
		if _blaze[i] > 0.0:
			_blaze[i] = maxf(_blaze[i] - delta / BLAZE_FADES, 0.0)
			_live[i].set_shader_parameter("blaze", Vector2(_live[i].get_shader_parameter("blaze").x, _blaze[i]))
	var eye := get_viewport().get_camera_3d()
	if eye:
		for i in _walls.size():
			_walls[i].visible = eye.global_position.dot(OUT[i]) < _reach(i) - 2.0 * WIRE_INSIDE # the posts stand a little inside


## Somebody hangs on the wire here: it blazes there as long as this is called.
func blaze(at: Vector3) -> void:
	if _live.is_empty():
		return
	var i := nearest_wall(at)
	_blaze[i] = 1.0
	_live[i].set_shader_parameter("blaze", Vector2((_walls[i].basis.inverse() * at).x, 1.0))


func nearest_wall(at: Vector3) -> int:
	var to_wall := range(4).map(func(i: int) -> float: return _reach(i) - at.dot(OUT[i]))
	return to_wall.find(to_wall.min())


## From the middle to this wall.
func _reach(i: int) -> float:
	return _half.y if i % 2 == 0 else _half.x


func _floor() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = FLOOR
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC # nearest flickers far away; up close a pixel of paint is a pixel on screen
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	paint.alpha_scissor_threshold = 0.25 # thin frames between two panes still show far away
	paint.emission_enabled = true
	paint.emission_texture = LIGHTS
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	_plane(0.0, _half * 2.0, paint)
	var glass := _shader(GLASS)
	glass.render_priority = -1 # see _sky
	_plane(-0.04, _half * 1.98, glass)


func _wall(i: int) -> void:
	var wall := Node3D.new()
	wall.basis = Basis(Vector3.UP, i * PI / 2)
	wall.position = OUT[i] * _reach(i)
	add_child(wall)
	_walls.append(wall)
	var length := (_half.x if i % 2 == 0 else _half.y) * 2.0

	var paint := StandardMaterial3D.new()
	paint.albedo_texture = WALL
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	paint.uv1_scale.x = length / WALL_PIECE
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	var quad := QuadMesh.new() # seen from inside only
	quad.size = Vector2(length, WALL_HEIGHT)
	_show(quad, paint, Transform3D(Basis(Vector3.UP, PI), Vector3.UP * WALL_HEIGHT / 2.0), wall)

	_begin()
	_box(Vector3(0, WALL_HEIGHT + 0.09, 0.16), Vector3(length + 0.6, 0.18, 0.44), BRONZE)
	_box(Vector3(0, 0.77, 0.0), Vector3(length, 0.13, 0.02), VIOLET, Basis.IDENTITY, _glow)
	for k in roundi(length / WALL_PIECE) + 1:
		_rib(Vector3(k * WALL_PIECE - length / 2.0, 0, 0.3))
	if _wired:
		_fence(length)
	_finish(wall)
	if _wired:
		_wires(i, length)


## The posts that hold the wire, one for each rib.
func _fence(length: float) -> void:
	for k in roundi(length / WALL_PIECE) + 1:
		var x := clampf(k * WALL_PIECE - length / 2.0, 0.06 - length / 2.0, length / 2.0 - 0.06)
		_box(Vector3(x, 1.02, -WIRE_INSIDE), Vector3(0.09, 2.04, 0.09), SHADE)
		for height in WIRES:
			_box(Vector3(x, height, -WIRE_INSIDE), Vector3(0.15, 0.10, 0.15), ELECTRIC, Basis.IDENTITY, _glow)


## The wires of one wall, and the strip on the floor along it, which stays when the wall hides.
func _wires(i: int, length: float) -> void:
	var live := _shader(WIRE)
	_live.append(live)
	var strings := SurfaceTool.new()
	strings.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in WIRES.size():
		_string(strings, n, length, Vector3(0, WIRES[n], -WIRE_INSIDE), Vector3.UP, HANGS)
	_show(strings.commit(), live, Transform3D.IDENTITY, _walls[i])
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	_string(strip, i, length - 2.0 * STRIP_INSIDE, Vector3(0, 0.02, -STRIP_INSIDE), Vector3.BACK, 0.0)
	var glow := _shader(WIRE)
	glow.set_shader_parameter("thick", 0.035)
	_show(strip.commit(), glow, _walls[i].transform)


## One strip for wire.gdshader, `wide` across, from one end of the wall to the other.
func _string(tool: SurfaceTool, number: int, length: float, at: Vector3, wide: Vector3, hangs: float) -> void:
	tool.set_normal(wide)
	tool.set_uv2(Vector2(number, 0))
	var pieces := roundi(length / WIRE_PIECE)
	var point := func(k: int, side: float) -> void:
		var x := length * k / pieces - length / 2.0
		var between := fposmod(x + length / 2.0, WALL_PIECE) / WALL_PIECE
		tool.set_uv(Vector2(x, side))
		tool.add_vertex(at + Vector3(x, -4.0 * hangs * between * (1.0 - between), 0))
	for k in pieces:
		for corner: Array in [[0, -1.0], [1, -1.0], [1, 1.0], [0, -1.0], [1, 1.0], [0, 1.0]]:
			point.call(k + corner[0], corner[1])


func _sky() -> void:
	var space := SphereMesh.new()
	space.radius = 1500.0
	space.height = 3000.0
	var stars := _shader(SPACE)
	stars.render_priority = -2 # behind the glass, which is behind everything that lies on the floor
	_show(space, stars, Transform3D.IDENTITY)
	# So low that the top of the picture, just below the horizon, still shows it.
	var planet := SphereMesh.new()
	planet.radius = 150.0
	planet.height = 300.0
	planet.radial_segments = 96
	planet.rings = 48
	_show(planet, _shader(PLANET), Transform3D(Basis.IDENTITY, Vector3(168, -128, 330)))


## What the floor lies on, and the arms that hold it.
func _platform() -> void:
	for i in 4:
		var turned := Basis(Vector3.UP, i * PI / 2)
		var length := (_half.x if i % 2 == 0 else _half.y) * 2.0
		_box(turned * Vector3(0, -0.9, _reach(i) + 0.4), Vector3(length + 1.4, 1.7, 0.7), STONE, turned)
		_box(turned * Vector3(0, -0.6, _reach(i) + 0.8), Vector3(length + 1.0, 0.12, 0.1), VIOLET, turned, _glow)
	for i in 8:
		var turned := Basis(Vector3.UP, TAU * (i + 0.5) / 8.0)
		var knee := turned * Vector3(0, -2.6, _corner * 0.9)
		_pipe(knee, turned * Vector3(0, -7.0, _stands - 2.0), 1.0, STONE.lightened(0.1))
		_pipe(knee, turned * Vector3(0, -_corner * 0.42, _corner * 0.38), 1.3, SHADE.lightened(0.1))
		_horn(turned)
	_post(Vector3(0, -_corner * 0.75, 0), 0.8, _corner * 0.24, _corner * 0.63, 12, Color("3b3945"))
	_post(Vector3(0, -_corner * 1.4, 0), 0.4, 0.8, _corner * 0.65, 8, STONE.lightened(0.2))


## The ring all round, with lit windows towards the fight. From the middle its edge just shows over the wall.
func _spectators() -> void:
	var dice := _dice(5)
	var tall := SEAT_ROWS * 1.2 + 1.4
	var pieces := roundi(TAU * _stands / 5.76)
	for i in pieces:
		var turned := Basis(Vector3.UP, TAU * i / pieces)
		var at := turned * Vector3(0, -2.0 - tall / 2.0, _stands)
		_box(at, Vector3(6.15, tall, 5.0), STONE if i % 4 else STONE.lightened(0.2), turned)
		_box(at + Vector3.UP * (tall / 2.0 + 0.2), Vector3(6.25, 0.5, 6.2), Color("8d8474"), turned)
		_box(at + Vector3.DOWN * (tall / 2.0 + 0.2), Vector3(6.0, 0.6, 3.6), SHADE, turned)
		for row in SEAT_ROWS:
			for column in 6:
				if dice.randf() < 0.72:
					var window := turned * Vector3(column * 0.9 - 2.3, tall / 2.0 - 1.2 - row * 1.2, -2.56)
					_box(at + window, Vector3(0.5, 0.42, 0.1), WINDOWS[dice.randi() % WINDOWS.size()], turned, _glow)


func _floating_stones() -> void:
	var dice := _dice(9)
	for i in 24:
		var at := Vector3(dice.randf_range(-160, 160), dice.randf_range(-46, 2), dice.randf_range(90, 230))
		var turned := Basis(Vector3(1.0, 0.4, 0.2).normalized(), dice.randf() * TAU)
		_post(at, dice.randf_range(0.6, 2.4), 0.4, dice.randf_range(1.5, 4.0), 6, Color("5a5560"), turned)


## A pale rib on the wall that bends outwards.
func _rib(foot: Vector3) -> void:
	var from := foot
	for k in 5:
		var f := (k + 1) / 5.0
		var to := foot + Vector3(0, 2.0 * f, 0.9 * f * f)
		_pipe(from, to, 0.34 * (0.62 - 0.42 * f), BRONZE.darkened(0.08 * (4 - k)))
		from = to


## One of the tall horns behind the spectators.
func _horn(turned: Basis) -> void:
	var from := turned * Vector3(0, -7, _stands + 1.0)
	for k in 9:
		var f := (k + 1) / 9.0
		var to := turned * Vector3(0, -7.0 + 34.0 * f, _stands + 1.0 + 9.0 * sin(f * 2.6) - 8.0 * f * f)
		_pipe(from, to, 2.5 * (1.05 - f), BRONZE.darkened(0.3 - 0.03 * k))
		from = to


# ---------------------------------------------------------------- building

## The same numbers every time.
func _dice(number: int) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	return dice


func _shader(code: Shader) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = code
	return paint


func _plane(height: float, size: Vector2, paint: Material) -> void:
	var plane := PlaneMesh.new()
	plane.size = size
	_show(plane, paint, Transform3D(Basis.IDENTITY, Vector3.UP * height))


func _show(mesh: Mesh, paint: Material, where: Transform3D, on: Node3D = self) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.transform = where
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # only fighters throw one
	on.add_child(node)


func _begin() -> void:
	_lit = SurfaceTool.new()
	_lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	_glow = SurfaceTool.new()
	_glow.begin(Mesh.PRIMITIVE_TRIANGLES)


## Everything since _begin() as two meshes, however many boxes it was.
func _finish(on: Node3D) -> void:
	for tool: SurfaceTool in [_lit, _glow]:
		var mesh := tool.commit()
		if mesh.get_surface_count() == 0:
			continue
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.vertex_color_is_srgb = true
		paint.roughness = 1.0
		paint.metallic_specular = 0.0
		if tool == _glow:
			paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_show(mesh, paint, Transform3D.IDENTITY, on)


## A flat face, corners clockwise as you look at it.
func _face(tool: SurfaceTool, corners: Array[Vector3], color: Color) -> void:
	tool.set_color(color)
	tool.set_normal((corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized())
	for i in range(1, corners.size() - 1):
		for corner: Vector3 in [corners[0], corners[i], corners[i + 1]]:
			tool.add_vertex(corner)


func _box(at: Vector3, size: Vector3, color: Color, turned := Basis.IDENTITY, tool := _lit) -> void:
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = way
			var up := Vector3(out.y, out.z, out.x)
			var right := up.cross(out)
			var corners: Array[Vector3] = []
			for c: Vector3 in [up - right, up + right, right - up, -up - right]:
				corners.append(at + turned * ((out + c) * size / 2.0))
			_face(tool, corners, color)


## An upright post with n sides, `foot` wide below and `head` wide above.
func _post(at: Vector3, foot: float, head: float, tall: float, n: int, color: Color, turned := Basis.IDENTITY) -> void:
	var top: Array[Vector3] = []
	var bottom: Array[Vector3] = []
	for i in n:
		var way := Vector3(sin(TAU * i / n), 0, cos(TAU * i / n))
		bottom.append(at + turned * (way * foot))
		top.append(at + turned * (way * head + Vector3.UP * tall))
	for i in n:
		var next := (i + 1) % n
		_face(_lit, [top[i], top[next], bottom[next], bottom[i]], color)
	top.reverse()
	_face(_lit, top, color.lightened(0.08))


func _pipe(from: Vector3, to: Vector3, wide: float, color: Color) -> void:
	var up := (to - from).normalized()
	var right := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	_post(from, wide, wide, from.distance_to(to), 7, color, Basis(right, up, right.cross(up)))
