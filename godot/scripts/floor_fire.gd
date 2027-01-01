extends Node3D
## The ring in the floor that burns, one arc at a time (DECISIONS #105), as `SimHost.fire` tells it. Looks only. The
## grate is drawn exactly as far as the rules burn, on both floors and on the step between them, and the flames are as
## tall as what you have to jump over.

const GRATE := preload("res://arenas/grate.gdshader")
const FLAMES := preload("res://arenas/flames.gdshader")
const HEIGHT := 0.003 ## metres above the floor: under the line along the edge
const GOES_OUT := 14.0 ## ticks in which the flames sink at the end
const PIECES := 32 ## of an arc, along it
## Sheets of flames one behind the other: how far between the edges of the ring, and how tall, 1 = as far as it burns.
const SHEETS: Array[Vector2] = [Vector2(0.06, 0.55), Vector2(0.3, 0.85), Vector2(0.55, 1.0), Vector2(0.8, 0.8), Vector2(0.97, 0.5)]

## The arc that burns right now: {from, to, middle, wide}, empty = none. For the sparks over it.
var live := {}

var _grates: Array[ShaderMaterial] = [] ## one for each arc
var _flames: Array[MeshInstance3D] = []
var _built_from: Array = []
var _live_for := 0


## Once a tick. `floor_at` says how high the floor is somewhere; not set = flat.
func on_tick(fire: Dictionary, floor_at: Callable) -> void:
	_build(fire, floor_at)
	var burns: bool = fire.get("lit", false) and fire.left == 0
	_live_for = _live_for + 1 if burns else 0
	live = {"from": fire.from, "to": fire.to, "middle": fire.middles[fire.arc], "wide": fire.wide} if burns else {}
	for i in _grates.size():
		var mine: bool = i == fire.arc
		var strength := clampf((fire.live - _live_for + 1) / GOES_OUT, 0.01, 1.0) if mine and burns else 0.0
		_grates[i].set_shader_parameter("live", strength)
		_grates[i].set_shader_parameter("grown", 1.0 - float(fire.left) / fire.warn if mine and fire.lit else 0.0)
		_grates[i].set_shader_parameter("lit", mine and fire.lit)
		_flames[i].visible = mine and burns
		if _flames[i].visible:
			_flames[i].material_override.set_shader_parameter("strength", minf(strength, _live_for / 5.0))


## The grates lie there all the time, so you know where it can come.
func _build(fire: Dictionary, floor_at: Callable) -> void:
	var from := [fire.get("from"), fire.get("to"), fire.get("high"), fire.get("wide"), fire.get("middles")]
	if from == _built_from:
		return
	_built_from = from
	_grates.clear()
	_flames.clear()
	for old in get_children():
		old.queue_free()
	for middle: float in fire.get("middles", PackedFloat32Array()):
		var paint := ShaderMaterial.new()
		paint.shader = GRATE
		paint.render_priority = -1 # below rings and dust
		for size: String in ["from", "to"]:
			paint.set_shader_parameter(size, fire[size])
		paint.set_shader_parameter("half_wide", fire.wide / 2.0)
		_grates.append(paint)
		_show(_grate(fire, middle, floor_at), paint)
		var burning := ShaderMaterial.new()
		burning.shader = FLAMES
		_flames.append(_show(_sheets(fire, middle, floor_at), burning))
		_flames[-1].visible = false


func _show(mesh: Mesh, paint: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _height(floor_at: Callable, spot: Vector3) -> float:
	return floor_at.call(spot) if floor_at.is_valid() else 0.0


## UV = radians from its middle, metres from the middle of the arena; UV2.x = metres up a side.
func _grate(fire: Dictionary, middle: float, floor_at: Callable) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var point := func(turn: float, far: float, height: float, up := 0.0) -> void:
		tool.set_uv(Vector2(turn, far))
		tool.set_uv2(Vector2(up, 0))
		tool.add_vertex(Vector3.BACK.rotated(Vector3.UP, middle + turn) * far + Vector3.UP * height)
	# Where the floor goes up or down between its two edges, the sheet is cut: at every turn a list of [metres, height].
	var cuts: Array = []
	for k in PIECES + 1:
		var turn: float = (float(k) / PIECES - 0.5) * fire.wide
		var way := Vector3.BACK.rotated(Vector3.UP, middle + turn)
		cuts.append([turn, _levels_between(fire.from, fire.to, way, floor_at)])
	for k in PIECES:
		var a: Array = cuts[k]
		var b: Array = cuts[k + 1]
		for n in mini(a[1].size(), b[1].size()):
			var here: Dictionary = a[1][n]
			var there: Dictionary = b[1][n]
			for corner: Array in [[a[0], here, "from"], [b[0], there, "to"], [b[0], there, "from"], [a[0], here, "from"], [a[0], here, "to"], [b[0], there, "to"]]:
				point.call(corner[0], corner[1][corner[2]], corner[1].height + HEIGHT)
			if n == 0:
				continue
			var low: float = minf(a[1][n - 1].height, here.height)
			var tall := absf(a[1][n - 1].height - here.height)
			var side := -0.002 if a[1][n - 1].height < here.height else 0.002 # just before the step, behind its line
			for corner: Array in [[a[0], here, 0.0], [a[0], here, 1.0], [b[0], there, 1.0], [a[0], here, 0.0], [b[0], there, 1.0], [b[0], there, 0.0]]:
				point.call(corner[0], corner[1].from + side, low + tall * corner[2], maxf(tall * corner[2], 0.001))
	return tool.commit()


## The flat pieces of floor on the way out from `from` to `to` metres.
func _levels_between(from: float, to: float, way: Vector3, floor_at: Callable) -> Array[Dictionary]:
	var all: Array[Dictionary] = [{"from": from, "to": to, "height": _height(floor_at, way * from)}]
	var steps := ceili((to - from) / 0.05)
	var before := from
	for i in range(1, steps + 1):
		var far := lerpf(from, to, float(i) / steps)
		var height := _height(floor_at, way * far)
		if absf(height - all[-1].height) > 0.01:
			var low := before
			var high := far
			for halves in 12:
				var half := (low + high) / 2.0
				if absf(_height(floor_at, way * half) - all[-1].height) > 0.01:
					high = half
				else:
					low = half
			all[-1].to = high
			all.append({"from": high, "to": to, "height": height})
		before = far
	return all


## Upright sheets along the arc. UV = metres along it, 0 at the floor to 1 at the top; UV2 = which sheet, metres tall.
func _sheets(fire: Dictionary, middle: float, floor_at: Callable) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for n in SHEETS.size():
		var far := lerpf(fire.from, fire.to, SHEETS[n].x)
		for k in PIECES:
			for corner: Array in [[0, 0.0], [0, 1.0], [1, 1.0], [0, 0.0], [1, 1.0], [1, 0.0]]:
				var turn: float = (float(k + corner[0]) / PIECES - 0.5) * (fire.wide - 0.02)
				var spot := Vector3.BACK.rotated(Vector3.UP, middle + turn) * far
				var low := _height(floor_at, spot)
				var tall: float = (fire.high - low) * SHEETS[n].y
				tool.set_uv(Vector2(turn * far, corner[1]))
				tool.set_uv2(Vector2(n, tall))
				tool.add_vertex(spot + Vector3.UP * (low + tall * float(corner[1])))
	return tool.commit()
