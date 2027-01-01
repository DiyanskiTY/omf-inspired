extends "res://scripts/arena_base.gd"
## Any arena that has no drawing of its own, in plain grey: Practice Bay, and new ones while their shape is tried out
## (first grey, then painted). It goes by the walls alone, so every shape works.
##
## You can still tell where you look: each of the four directions has a colour and a number of marks, on its wall and in
## the floor before it. And how high you stand: the higher a floor the lighter it is, and every edge has a line.

const GRID := preload("res://arenas/grid.gdshader")

const BEHIND := Color("12151a")
const PLATES: Array[Color] = [Color("1f2227"), Color("25292f")]
const LINE := Color("41474f")
const PANEL := Color("4b525b")
const RAIL := Color("7b838b")
const GAP := Color("30353c")
const QUARTERS: Array[Color] = [Color("63a376"), Color("cbbf9f"), Color("9a78d8"), Color("9c7346")] ## at +z, +x, -z and -x
const MARK := 0.9 ## metres
const MARKS_BEFORE: Array[float] = [3.0, 2.0, 4.0, 1.0] ## metres from the wall to the marks in the floor: the first at which none lies across an edge
const EDGE := Color("b9c6cf")
const SMALL_EDGE := Color("6b757f")
const SIDE := Color("565e68")
const HIGHEST := 1.2 ## metres, as high as a floor gets
const GROUND := 90.0 ## metres to where what lies outside is lost in the dark


func light(air: Environment, sun: DirectionalLight3D) -> void:
	air.background_color = BEHIND
	air.ambient_light_color = Color("868c94")
	air.ambient_light_energy = 0.62
	sun.light_color = Color("f1efe9")


func _grid() -> ShaderMaterial:
	var paint := _shader(GRID)
	for color: Array in [["dark", PLATES[0]], ["light", PLATES[1]], ["line", LINE], ["behind", BEHIND]]:
		paint.set_shader_parameter(color[0], color[1])
	return paint


func _floor() -> void:
	if not has_levels():
		_sheet(0.0, _grid())
		return
	var paint := _grid()
	paint.set_shader_parameter("brightest", _light_at(HIGHEST))
	_floors(paint, func(height: float) -> Color: return Color.WHITE * (_light_at(height) / _light_at(HIGHEST)))
	_begin()
	_sides(func(high: float, low: float) -> Color: return Color(SIDE * _light_at((high + low) / 2.0), 1.0), EDGE, SMALL_EDGE)
	_finish(self)


## The deeper the darker.
func _light_at(height: float) -> float:
	return 1.0 + 0.42 * height


func _wall_paint(_pieces: int) -> Material:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = PANEL
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	return paint


func _on_wall(i: int, length: float, pieces: int) -> void:
	var quarter := posmod(roundi(atan2(out[i].x, out[i].z) / (PI / 2.0)), 4)
	var top := _wall_top(i)
	_box(Vector3(0, top + 0.09, 0.16), Vector3(length + _longer(0.3), 0.18, 0.44), RAIL)
	_box(Vector3(0, top - WALL_HEIGHT + 0.72, 0.0), Vector3(length, 0.16, 0.02), QUARTERS[quarter], Basis.IDENTITY, _glow)
	for k in range(1, pieces):
		_box(Vector3((float(k) / pieces - 0.5) * length, top / 2.0, 0.0), Vector3(0.08, top, 0.015), GAP)
	if out[i].dot(Vector3.BACK.rotated(Vector3.UP, quarter * PI / 2.0)) > 0.99:
		for k in quarter + 1:
			var x := (k - quarter / 2.0) * MARK * 1.6
			_box(Vector3(x, top + 0.72, 0.2), Vector3(MARK, MARK, 0.12), QUARTERS[quarter].darkened(0.1), Basis.IDENTITY, _glow)
			_box(Vector3(x, top + 0.2, 0.2), Vector3(0.12, 0.3, 0.1), GAP)


## A mark here lies on one floor with all of it.
func _is_flat(spot: Vector3, turned: Basis) -> bool:
	for corner: Vector3 in [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
		if absf(floor_at(turned * (spot + corner * MARK * 0.55)) - floor_at(turned * spot)) > 0.001:
			return false
	return true


func _surround() -> void:
	_begin()
	for i in out.size():
		var turned := _towards(i)
		_box(turned * Vector3(0, -0.55, _rules[i].from_middle + 0.3), Vector3(_rules[i].length + _longer(0.55), 1.0, 0.5), GAP, turned)
		var quarter := posmod(roundi(atan2(out[i].x, out[i].z) / (PI / 2.0)), 4)
		if out[i].dot(Vector3.BACK.rotated(Vector3.UP, quarter * PI / 2.0)) <= 0.99:
			continue
		for before in MARKS_BEFORE: # the same marks in the floor, for when the wall hides
			var spots: Array[Vector3] = []
			for k in quarter + 1:
				spots.append(Vector3((k - quarter / 2.0) * MARK * 1.6, 0.0, _rules[i].from_middle - before))
			if not spots.all(_is_flat.bind(turned)):
				continue
			for spot in spots:
				var at := turned * spot
				_box(at + Vector3.UP * floor_at(at), Vector3(MARK, 0.01, MARK), QUARTERS[quarter].darkened(0.5), turned)
			break
	_finish(self)
	var ground := _grid()
	ground.set_shader_parameter("ground", true)
	ground.set_shader_parameter("ends", GROUND)
	var all := PlaneMesh.new()
	all.size = Vector2.ONE * GROUND * 2.4
	_show(all, ground, Transform3D(Basis.IDENTITY, Vector3.DOWN * 1.0))
