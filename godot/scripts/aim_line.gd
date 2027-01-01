extends MeshInstance3D
## The thin line on the floor along your aim. Over steps and stairs it goes up and down with them.

const FROM := 1.0 ## metres from the fighter
const TO := 14.0
const WIDE := 0.07
const ABOVE := 0.025
const PIECE := 0.125 ## metres, where the floor is not flat

## How high the floor is somewhere; not set = flat, at 0.
var floor_at := Callable()

var _line := ImmediateMesh.new()


func _ready() -> void:
	mesh = _line


## From this fighter the way of this yaw.
func lay(at: Vector3, yaw: float) -> void:
	var ahead := Vector3(sin(yaw), 0.0, cos(yaw))
	var side := ahead.cross(Vector3.UP) * WIDE / 2.0
	var start := Vector3(at.x, 0.0, at.z)
	_line.clear_surfaces()
	_line.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var pieces := roundi((TO - FROM) / PIECE) if floor_at.is_valid() else 1
	var begins := FROM
	var height := _floor_below(start + ahead * (FROM + (TO - FROM) / pieces / 2.0))
	for k in range(1, pieces + 1): # as long as the floor stays the same it is one piece
		var next := _floor_below(start + ahead * lerpf(FROM, TO, (k + 0.5) / pieces)) if k < pieces else INF
		if is_equal_approx(next, height):
			continue
		var ends := lerpf(FROM, TO, float(k) / pieces)
		var near := start + ahead * begins + Vector3.UP * (height + ABOVE)
		var far := start + ahead * ends + Vector3.UP * (height + ABOVE)
		for corner: Vector3 in [near - side, far - side, far + side, near - side, far + side, near + side]:
			_line.surface_add_vertex(corner)
		begins = ends
		height = next
	_line.surface_end()


func _floor_below(at: Vector3) -> float:
	return floor_at.call(at) if floor_at.is_valid() else 0.0
