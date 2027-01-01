extends "res://scripts/arena_base.gd"
## What the painted arenas share (DECISIONS #106): somebody who watches and lights up after a knockout, and a sign above
## the wall of each of the four directions. Who watches and which signs is up to the arena: `_window` and `_crest`.

const CROWD := preload("res://arenas/crowd.gdshader")

const CHEER_FADES := 0.6 ## seconds
const WAVE := 0.9 ## turns a second to each side
const CREST := 1.15 ## metres from its middle to its rim
const CREST_HEIGHT := 2.75

var _crowd := _shader(CROWD)
var _cheer_for := 0.0 ## seconds they go on
var _cheered := 0.0 ## and since when they have
var _lamps: SurfaceTool ## what they light up, a third mesh next to `_lit` and `_glow`


func _process(delta: float) -> void:
	super(delta)
	if _cheer_for > 0.0:
		_cheer_for -= delta
		_cheered += delta
		_crowd.set_shader_parameter("cheer", clampf(_cheer_for / CHEER_FADES, 0.0, 1.0))
		_crowd.set_shader_parameter("reach", _cheered * WAVE)


## They cheer for this many seconds, first those closest to this spot.
func cheer(at: Vector3, seconds: float) -> void:
	if _cheer_for <= 0.0:
		_cheered = 0.0
		_crowd.set_shader_parameter("from", atan2(at.x, at.z) / TAU)
	_cheer_for = maxf(_cheer_for, seconds)


## Everybody is back at the start: they are quiet again.
func calm_down() -> void:
	_cheer_for = 0.0
	_crowd.set_shader_parameter("cheer", 0.0)


## Which of the four directions wall i faces: 0 to 3 = +z, +x, -z and -x, -1 = none of them.
func _quarter(i: int) -> int:
	for which in 4:
		if out[i].dot(Vector3.BACK.rotated(Vector3.UP, which * PI / 2.0)) > 0.99:
			return which
	return -1


## A sign on a disc above the middle of a wall. It hides together with the wall. Its shapes have no dents, x goes to the
## right and y up, 1 = its rim. `frame`, `stand` and `dark` are the colours of what it is on.
func _crest(which: int, shapes: Array[PackedVector2Array], color: Color, frame: Color, stand: Color, dark: Color) -> void:
	var middle := Vector3(0, CREST_HEIGHT, 0.34)
	_box(Vector3(0, (WALL_HEIGHT + CREST_HEIGHT) / 2.0, 0.44), Vector3(0.5, CREST_HEIGHT - WALL_HEIGHT, 0.12), stand)
	_disc(middle + Vector3.BACK * 0.04, CREST, frame, Vector3.FORWARD, 24, _lit)
	_disc(middle, CREST * 0.90, dark, Vector3.FORWARD, 24, _lit)
	for shape in shapes:
		_lamps.set_uv(Vector2(which / 4.0, 1.0))
		var corners: Array[Vector3] = []
		for p in shape:
			corners.append(middle + Vector3(-p.x, p.y, -0.03 / CREST) * CREST * 0.74)
		_face(_lamps, corners, color)


## Something that somebody who watches lights up. Whether they are there is up to its luck (crowd.gdshader).
func _window(at: Vector3, size: Vector2, color: Color, luck: float, turned: Basis) -> void:
	_lamps.set_uv(Vector2(fposmod(atan2(at.x, at.z) / TAU, 1.0), 0.0))
	color.a = luck
	var corners: Array[Vector3] = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
		corners.append(at + turned * Vector3(c.x * size.x / 2.0, c.y * size.y / 2.0, -0.05))
	_face(_lamps, corners, color)


## Corners of an even shape, for `_crest`.
func _round(n: int, r: float, at := Vector2.ZERO, turn := 0.0) -> PackedVector2Array:
	return PackedVector2Array(range(n).map(func(k: int) -> Vector2: return at + Vector2.from_angle(TAU * k / n + turn) * r))


func _begin() -> void:
	super()
	_lamps = SurfaceTool.new()
	_lamps.begin(Mesh.PRIMITIVE_TRIANGLES)


func _finish(on: Node3D) -> void:
	super(on)
	var lamps := _lamps.commit()
	if lamps.get_surface_count():
		_show(lamps, _crowd, Transform3D.IDENTITY, on)
