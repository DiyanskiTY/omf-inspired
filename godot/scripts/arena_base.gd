extends Node3D
## What every arena is made of, whatever its shape: walls that hide while the camera looks over them from outside, the
## live wire on them, raised and sunken floors with their stairs, and tools for building out of flat-coloured boxes and
## posts. An arena's own script draws its floor, its walls and what is around it, and sets the light (`light`, `_floor`,
## `_wall_paint`, `_on_wall`, `_surround`); `main_3d.gd` says which script belongs to which arena.
##
## Looks only: where walls and floors are comes from the rules, and nothing here can be touched. Whatever stands outside has to
## stay low or far away, or it comes between the camera and the fight (tested in camera_test.gd).

const WIRE := preload("res://arenas/wire.gdshader")

const WALL_HEIGHT := 1.2
const WALL_PIECE := 5.0 ## metres of wall in the picture, and about as far from post to post
## The live wire round the arena: how high it runs (metres), how far inside the wall, how much it hangs through
## between two posts, and how long one of its pieces is. The strip on the floor below shows it from outside as well.
const WIRES: Array[float] = [0.5, 0.95, 1.4, 1.85]
const WIRE_INSIDE := 0.1
const HANGS := 0.05
const WIRE_PIECE := 1.0 / 6.0
const STRIP_INSIDE := 0.3
const BLAZE_FADES := 0.35 ## seconds
const FENCE := Color("4e453c")
const ELECTRIC := Color("73e0ff")
## Stairs are an even slope in the rules. They are drawn as steps of about this height (metres), and the slope goes
## through the middle of each.
const STEP := 0.17
## What is higher than this you can't walk up (`CLIMB` in crates/sim/src/ground.rs), so its edge gets the clear line.
const CLIMB := 0.35
const EDGE_WIDE := 0.10


## Stairs, as the rules have them.
class Flight:
	var top: Vector2 ## the middle of their upper end
	var down: Vector2
	var wide: float
	var long: float
	var high: float
	var low: float
	var steps: int

	func _init(from: Dictionary) -> void:
		var c: PackedVector2Array = from.corners
		top = (c[0] + c[1]) / 2.0
		down = ((c[2] + c[3]) / 2.0 - top).normalized()
		wide = c[0].distance_to(c[1])
		long = top.distance_to((c[2] + c[3]) / 2.0)
		high = from.high
		low = from.low
		steps = roundi((high - low) / STEP)

	func has(at: Vector2) -> bool:
		var along := (at - top).dot(down)
		return along >= 0.0 and along <= long and absf((at - top).dot(down.orthogonal())) <= wide / 2.0

	## The k-th step from below: how high it is, and what it covers.
	func tread(k: int) -> float:
		return lerpf(low, high, (k + 0.5) / steps)

	func covers(k: int) -> PackedVector2Array:
		return part(long * (1.0 - (k + 1.0) / steps), long * (1.0 - float(k) / steps))

	## From here to there along it, in metres from the upper end.
	func part(from: float, to: float) -> PackedVector2Array:
		var side := down.orthogonal() * wide / 2.0
		return [top + down * from - side, top + down * from + side, top + down * to + side, top + down * to - side]


## One flat piece of floor. What comes later in the list lies on top.
class Level:
	var shape: PackedVector2Array ## never bends inwards
	var height: float
	var box: Rect2

	func _init(outline: PackedVector2Array, high: float) -> void:
		shape = outline
		height = high
		box = Rect2(outline[0], Vector2.ZERO)
		for corner in outline:
			box = box.expand(corner)
		box = box.grow(0.01)


var out: Array[Vector3] = [] ## the way out through each wall, in the order of the rules
var _half := Vector2.ZERO
var _rules: Array[Dictionary] = [] ## the walls as SimHost.arena_walls gives them
var _corner := 0.0 ## metres from the middle to a corner
var _walls: Array[Node3D] = [] ## each with all that stands on it, in the same order
var _wired := false
var _parts: Array[Dictionary] = [] ## what is higher or lower, as SimHost.arena_parts gives it
var _rules_floor := Callable() ## SimHost.floor_at
var _flights: Array[Flight] = []
var _levels: Array[Level] = [] ## the floor itself first
var _live: Array[ShaderMaterial] = [] ## the wire of each wall, in the same order
var _blaze := PackedFloat32Array()
## What is being built: one mesh that takes light, one that glows.
var _lit: SurfaceTool
var _glow: SurfaceTool


## Builds the arena for these half extents and walls, once. `wired`: there is a wire on the walls that shocks. `parts`
## are its raised and sunken floors, `floor_of` says how high it is somewhere (x, z).
func setup(half: Vector2, walls: Array[Dictionary], wired := false, parts: Array[Dictionary] = [], floor_of := Callable()) -> void:
	_rules_floor = floor_of
	if half == _half and walls == _rules and wired == _wired and parts == _parts:
		return
	_half = half
	_rules = walls
	_wired = wired
	_parts = parts
	out.clear()
	_corner = 0.0
	for w in walls:
		out.append(Vector3(w.out.x, 0, w.out.y))
		_corner = maxf(_corner, Vector2(w.from_middle, w.length / 2.0).length())
	_live.clear()
	_blaze.resize(walls.size())
	_blaze.fill(0.0)
	_walls.clear()
	for old in get_children():
		old.queue_free()
	_lay_levels()
	_floor()
	for i in walls.size():
		_wall(i)
	_surround()


func _process(delta: float) -> void:
	for i in _live.size():
		if _blaze[i] > 0.0:
			_blaze[i] = maxf(_blaze[i] - delta / BLAZE_FADES, 0.0)
			_live[i].set_shader_parameter("blaze", Vector2(_live[i].get_shader_parameter("blaze").x, _blaze[i]))
	var eye := get_viewport().get_camera_3d()
	if eye:
		for i in _walls.size():
			_walls[i].visible = eye.global_position.dot(out[i]) < _rules[i].from_middle - 2.0 * WIRE_INSIDE # the posts stand a little inside


# ---------------------------------------------------------------- what each arena does its own way

## The light in it. Sets everything another arena may have set.
func light(_air: Environment, _sun: DirectionalLight3D) -> void:
	pass


func _floor() -> void:
	pass


## What the inside of a wall is painted with; the picture repeats this many times.
func _wall_paint(_pieces: int) -> Material:
	return null


## What stands on wall i, in its own space: x along it, z = 0 its inside, +z out of the arena.
func _on_wall(_i: int, _length: float, _pieces: int) -> void:
	pass


## Everything outside of the walls.
func _surround() -> void:
	pass


## Once a tick, with `SimHost.core` and `SimHost.fire`.
func on_tick(_core: Dictionary, _fire: Dictionary) -> void:
	pass


## Something worth cheering for happened here; it goes on for this many seconds.
func cheer(_at: Vector3, _seconds: float) -> void:
	pass


## Everybody is back at the start.
func calm_down() -> void:
	pass


# ---------------------------------------------------------------- higher and lower floors

## Whether any of it is not at 0.
func has_levels() -> bool:
	return not _parts.is_empty()


## How high the floor is drawn below this spot: what the rules say, and steps where they have an even slope.
func floor_at(at: Vector3) -> float:
	if _parts.is_empty():
		return 0.0
	var spot := Vector2(at.x, at.z)
	var height: float = _rules_floor.call(spot)
	var stairs := _flight_at(spot)
	if stairs and height > stairs.low + 0.001 and height < stairs.high - 0.001:
		return stairs.tread(int((height - stairs.low) / (stairs.high - stairs.low) * stairs.steps))
	return height


## Where something flat lies on the floor, a ring for example: on stairs over the edges of the steps, along their slope.
func lies_at(at: Vector3) -> float:
	if _parts.is_empty():
		return 0.0
	return _rules_floor.call(Vector2(at.x, at.z)) + (STEP / 2.0 if _flight_at(Vector2(at.x, at.z)) else 0.0)


## Metres up for each metre along x and z. Flat everywhere but on stairs.
func slope_at(at: Vector3) -> Vector2:
	var stairs := _flight_at(Vector2(at.x, at.z))
	return stairs.down * (stairs.low - stairs.high) / stairs.long if stairs else Vector2.ZERO


func _flight_at(spot: Vector2) -> Flight:
	for stairs in _flights:
		if stairs.has(spot):
			return stairs
	return null


## Every flat piece of floor there is, in the order the rules lay them.
func _lay_levels() -> void:
	_flights.clear()
	_levels.clear()
	var inside := PackedVector2Array()
	for i in out.size():
		var way := Vector2(out[i].x, out[i].z)
		var next := Vector2(out[(i + 1) % out.size()].x, out[(i + 1) % out.size()].z)
		inside.append(way * _rules[i].from_middle + way.orthogonal() * signf(way.orthogonal().dot(next)) * _rules[i].length / 2.0)
	_levels.append(Level.new(inside, 0.0))
	for p in _parts:
		var own: PackedVector2Array = p.corners
		var middle := Vector2.ZERO
		for corner in own:
			middle += corner / own.size()
		var before: Array[Level] = []
		var after: Array[Level] = []
		for s: Dictionary in p.stairs:
			var stairs := Flight.new(s)
			_flights.append(stairs)
			var raised: bool = p.height == s.high
			if raised: # a round part begins a little behind their straight end
				before.append(Level.new(stairs.part(-stairs.top.distance_to(middle), 0.0), stairs.high))
			for k in stairs.steps:
				for shape in [stairs.covers(k)] if raised else Geometry2D.intersect_polygons(stairs.covers(k), own):
					(before if raised else after).append(Level.new(shape, stairs.tread(k)))
		for level: Level in before + [Level.new(own, p.height)] + after:
			for shape in Geometry2D.intersect_polygons(level.shape, inside): # a part may go on beyond a wall
				_levels.append(Level.new(shape, level.height))


## Which level you see here, -1 = none, outside of the walls.
func _level_at(spot: Vector2) -> int:
	for i in range(_levels.size() - 1, -1, -1):
		if _levels[i].box.has_point(spot) and Geometry2D.is_point_in_polygon(spot, _levels[i].shape):
			return i
	return -1


## All floors in this paint. `tone` says for each height which colour the paint is multiplied with.
func _floors(paint: Material, tone: Callable) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _levels.size():
		var seen: Array[PackedVector2Array] = [_levels[i].shape]
		for above in _levels.slice(i + 1):
			if above.box.intersects(_levels[i].box):
				seen = _without(seen, above.shape)
		for shape in seen:
			var corners: Array[Vector3] = []
			for corner in shape:
				corners.append(Vector3(corner.x, _levels[i].height, corner.y))
			if Geometry2D.is_polygon_clockwise(shape): # seen from below that is
				corners.reverse()
			_face(tool, corners, tone.call(_levels[i].height), Vector3.UP)
	_show(tool.commit(), paint, Transform3D.IDENTITY)


## What is left of these shapes around `hole`. None of them bends inwards, and neither do the ones that come back.
func _without(shapes: Array[PackedVector2Array], hole: PackedVector2Array) -> Array[PackedVector2Array]:
	var way := -1.0 if Geometry2D.is_polygon_clockwise(hole) else 1.0
	var left: Array[PackedVector2Array] = []
	for shape in shapes:
		var rest := shape
		var around: Array[PackedVector2Array] = []
		for i in hole.size():
			var along := (hole[(i + 1) % hole.size()] - hole[i]).normalized()
			var outside := along.orthogonal() * way
			var cut := _one_side(rest, hole[i], outside)
			if cut.size() > 2:
				around.append(cut)
			rest = _one_side(rest, hole[i], -outside)
			if rest.size() < 3:
				break
		if rest.size() < 3: # they don't meet
			left.append(shape)
		else:
			left.append_array(around)
	return left


## The part of a shape on this side of a line through `on`.
func _one_side(shape: PackedVector2Array, on: Vector2, side: Vector2) -> PackedVector2Array:
	var kept := PackedVector2Array()
	var most := 0.0
	for i in shape.size():
		var a := shape[i]
		var b := shape[(i + 1) % shape.size()]
		var from := (a - on).dot(side)
		var to := (b - on).dot(side)
		most = maxf(most, from)
		if from >= 0.0:
			kept.append(a)
		if from * to < 0.0:
			kept.append(a.lerp(b, from / (from - to)))
	return kept if most > 1e-4 else PackedVector2Array()


## The upright sides wherever two floors meet: `side` paints them by the height of the upper and of the lower floor,
## and `line` the edge above, which is all you see of a step that goes down in front of you.
func _sides(side: Callable, line: Color, small_line: Color) -> void:
	for i in _levels.size():
		var shape := _levels[i].shape
		var way := 1.0 if Geometry2D.is_polygon_clockwise(shape) else -1.0
		for n in shape.size():
			var a := shape[n]
			var b := shape[(n + 1) % shape.size()]
			var outside := -(b - a).normalized().orthogonal() * way
			var cuts := _cuts(i, a, b)
			for k in cuts.size() - 1:
				var from := a.lerp(b, cuts[k])
				var to := a.lerp(b, cuts[k + 1])
				var middle := (from + to) / 2.0
				var there := _level_at(middle + outside * 0.004)
				if _level_at(middle - outside * 0.004) != i or there > i:
					continue
				var other := _levels[there].height if there >= 0 else minf(_levels[i].height, 0.0)
				var clear := absf(_levels[i].height - other) > CLIMB
				_side(from, to, outside, _levels[i].height, other, side)
				if there >= 0: # at a wall nobody goes over the edge
					_edge(from, to, outside, _levels[i].height, other, line if clear else small_line, clear)


## Where the edge of a level meets others: 0 to 1 along it, both ends too.
func _cuts(level: int, a: Vector2, b: Vector2) -> Array[float]:
	var cuts: Array[float] = [0.0, 1.0]
	var box := Rect2(a, Vector2.ZERO).expand(b).grow(0.01)
	var along := (b - a) / a.distance_squared_to(b)
	for i in _levels.size():
		if i == level or not _levels[i].box.intersects(box):
			continue
		var shape := _levels[i].shape
		for n in shape.size():
			var meets: Variant = Geometry2D.segment_intersects_segment(a, b, shape[n], shape[(n + 1) % shape.size()])
			if meets != null:
				cuts.append((meets - a).dot(along))
			var at := clampf((shape[n] - a).dot(along), 0.0, 1.0)
			if a.lerp(b, at).distance_to(shape[n]) < 0.001:
				cuts.append(at)
	cuts.sort()
	var apart: Array[float] = [0.0]
	for cut in cuts:
		if (cut - apart[-1]) * a.distance_to(b) > 0.002:
			apart.append(cut)
	return apart


func _side(from: Vector2, to: Vector2, outside: Vector2, mine: float, other: float, side: Callable) -> void:
	if absf(mine - other) < 0.001:
		return
	var high := maxf(mine, other)
	var low := minf(mine, other)
	if (outside if mine > other else -outside).cross(to - from) > 0.0:
		_face(_lit, [_at(to, high), _at(from, high), _at(from, low), _at(to, low)], side.call(high, low))
	else:
		_face(_lit, [_at(from, high), _at(to, high), _at(to, low), _at(from, low)], side.call(high, low))


## The line along the edge above a side. A `clear` one is wider and can be seen from below too.
func _edge(from: Vector2, to: Vector2, outside: Vector2, mine: float, other: float, color: Color, clear: bool) -> void:
	if absf(mine - other) < 0.001:
		return
	var down := outside if mine > other else -outside
	if down.cross(to - from) > 0.0:
		var first := from
		from = to
		to = first
	var high := maxf(mine, other) + 0.006
	var back := -down * EDGE_WIDE * (1.0 if clear else 0.4)
	var before := down * 0.004
	_face(_glow, [_at(from + back, high), _at(to + back, high), _at(to + before, high), _at(from + before, high)], color)
	if clear:
		_face(_glow, [_at(from + before, high), _at(to + before, high), _at(to + before, high - 0.056), _at(from + before, high - 0.056)], color)


func _at(spot: Vector2, height: float) -> Vector3:
	return Vector3(spot.x, height, spot.y)


# ---------------------------------------------------------------- walls and wire

## Somebody hangs on the wire of this wall: it blazes there as long as this is called.
func blaze(i: int, at: Vector3) -> void:
	if _live.is_empty():
		return
	_blaze[i] = 1.0
	_live[i].set_shader_parameter("blaze", Vector2((_walls[i].basis.inverse() * at).x, 1.0))


## Turned so that its back is this wall.
func _towards(i: int) -> Basis:
	return Basis(Vector3.UP, atan2(out[i].x, out[i].z))


## What lies this far outside of a wall is this much longer, so that it meets its neighbours at the corners.
func _longer(outside: float) -> float:
	return 2.0 * outside * tan(PI / out.size())


func _wall(i: int) -> void:
	var wall := Node3D.new()
	wall.basis = _towards(i)
	wall.position = out[i] * _rules[i].from_middle
	add_child(wall)
	_walls.append(wall)
	var length: float = _rules[i].length
	var pieces := maxi(roundi(length / WALL_PIECE), 1)
	var quad := QuadMesh.new() # seen from inside only
	var foot := _along_wall(i).y
	quad.size = Vector2(length, _wall_top(i) - foot)
	_show(quad, _wall_paint(pieces), Transform3D(Basis(Vector3.UP, PI), Vector3.UP * (_wall_top(i) + foot) / 2.0), wall)
	_begin()
	_on_wall(i, length, pieces)
	if _wired:
		_fence(length, pieces)
	_finish(wall)
	if _wired:
		_wires(i, length, pieces)


## The posts that hold the wire, one for each rib.
func _fence(length: float, pieces: int) -> void:
	for k in pieces + 1:
		var x := (float(k) / pieces - 0.5) * (length - 0.12)
		_box(Vector3(x, 1.02, -WIRE_INSIDE), Vector3(0.09, 2.04, 0.09), FENCE)
		for height in WIRES:
			_box(Vector3(x, height, -WIRE_INSIDE), Vector3(0.15, 0.10, 0.15), ELECTRIC, Basis.IDENTITY, _glow)


## The wires of one wall, and the strip on the floor along it, which stays when the wall hides.
func _wires(i: int, length: float, pieces: int) -> void:
	var live := _shader(WIRE)
	_live.append(live)
	var strings := SurfaceTool.new()
	strings.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in WIRES.size():
		_string(strings, n, length, pieces, Vector3(0, WIRES[n], -WIRE_INSIDE), Vector3.UP, HANGS)
	_show(strings.commit(), live, Transform3D.IDENTITY, _walls[i])
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	_string(strip, i, length - _longer(STRIP_INSIDE), pieces, Vector3(0, 0.02, -STRIP_INSIDE), Vector3.BACK, 0.0)
	var glow := _shader(WIRE)
	glow.set_shader_parameter("thick", 0.035)
	_show(strip.commit(), glow, _walls[i].transform)


## One strip for wire.gdshader, `wide` across, from one end of the wall to the other over this many posts.
func _string(tool: SurfaceTool, number: int, length: float, posts: int, at: Vector3, wide: Vector3, hangs: float) -> void:
	tool.set_normal(wide)
	tool.set_uv2(Vector2(number, 0))
	var pieces := roundi(length / WIRE_PIECE)
	var point := func(k: int, side: float) -> void:
		var x := length * k / pieces - length / 2.0
		var between := fposmod(float(k * posts) / pieces, 1.0)
		tool.set_uv(Vector2(x, side))
		tool.add_vertex(at + Vector3(x, -4.0 * hangs * between * (1.0 - between), 0))
	for k in pieces:
		for corner: Array in [[0, -1.0], [1, -1.0], [1, 1.0], [0, -1.0], [1, 1.0], [0, 1.0]]:
			point.call(k + corner[0], corner[1])


# ---------------------------------------------------------------- building

## The highest floor along wall i, and the lowest: a wall stands on all of them.
func _along_wall(i: int) -> Vector2:
	var heights := Vector2.ZERO
	if has_levels():
		var middle: Vector3 = out[i] * (_rules[i].from_middle - 0.05)
		for k in 41:
			var height := floor_at(middle + out[i].cross(Vector3.UP) * (k / 40.0 - 0.5) * (_rules[i].length - 0.2))
			heights = Vector2(maxf(heights.x, height), minf(heights.y, height))
	return heights


## The upper end of wall i.
func _wall_top(i: int) -> float:
	return WALL_HEIGHT + _along_wall(i).x


## The same numbers every time.
func _dice(number: int) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	return dice


func _shader(code: Shader) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = code
	return paint


## A flat sheet from wall to wall. The picture on it is as big as the half extents say.
func _sheet(height: float, paint: Material) -> void:
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	sheet.set_normal(Vector3.UP)
	for i in out.size():
		var end: Vector3 = out[i].cross(Vector3.UP) * _rules[i].length / 2.0
		for corner: Vector3 in [Vector3.ZERO, out[i] * _rules[i].from_middle - end, out[i] * _rules[i].from_middle + end]:
			sheet.set_uv(Vector2(corner.x / _half.x, corner.z / _half.y) / 2.0 + Vector2(0.5, 0.5))
			sheet.add_vertex(corner)
	_show(sheet.commit(), paint, Transform3D(Basis.IDENTITY, Vector3.UP * height))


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


## Everything since _begin() as at most two meshes, however many boxes it was.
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


## A flat face, corners clockwise as you look at it. `looks`: which way, if its first corners may lie in one line.
func _face(tool: SurfaceTool, corners: Array[Vector3], color: Color, looks := Vector3.ZERO) -> void:
	tool.set_color(color)
	tool.set_normal(looks if looks else (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized())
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


## A flat disc of n corners that looks this way, forward or back.
func _disc(at: Vector3, r: float, color: Color, looks: Vector3, n: int, tool: SurfaceTool) -> void:
	var corners: Array[Vector3] = []
	for k in n:
		corners.append(at + Vector3(-looks.z * cos(TAU * k / n), sin(TAU * k / n), 0) * r)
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
