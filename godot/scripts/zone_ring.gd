extends Node3D
## The ring of zone mode (DECISIONS #108), as `SimHost.zone` tells it: plain for now. Looks only. Its outer edge is
## exactly where the rules stop counting.
##
## Colour and shape both say who scores: a dashed white line nobody, two blue lines your team, a red line with teeth
## the others. The place it goes to next is a thin dashed line.

const HEIGHT := 0.014 ## metres above the floor: over the core, below the panels, which hurt
const LINE := 0.24 ## metres wide
const THIN := 0.1
const TOOTH := 0.5 ## metres from the edge to the tip
const PIECES := 96 ## round the ring, a multiple of both below
const DASH := 4 ## pieces drawn, and then as many left out
const TEETH := 16
const TINTED := 8 ## rings of pieces the inside is tinted in where the floor has steps
const FILLED := 0.09 ## how strong the floor inside is tinted
const NOBODY := Color("e8ecee")

enum Holds { NOBODY, MINE, THEIRS }

## How high the floor is somewhere; not set = flat, at 0.
var floor_at := Callable():
	set(value):
		floor_at = value
		_forget()

## Each place is drawn once, as it is announced, so that nothing is built in the middle of a fight:
## where (x, z) -> its parts.
var _places := {}
var _paints: Array[StandardMaterial3D] = [] ## for a line in the colour of each of `Holds`
var _tints: Array[StandardMaterial3D] = [] ## and for the floor inside
var _tool := SurfaceTool.new()


func _ready() -> void:
	for color: Color in [NOBODY, View.FRIEND, View.FOE]:
		_paints.append(_paint(color))
		_tints.append(_paint(Color(color, FILLED)))


## Once a tick. Empty = no ring in this mode, and none is left: every start forgets the places.
func on_tick(zone: Dictionary, my_team: int) -> void:
	if zone.is_empty():
		return
	for spot: Vector2 in _places:
		_places[spot].all.visible = spot in [zone.at, zone.get("next_at")]
	var now := _place(zone.at, zone.radius)
	var holds := Holds.NOBODY if zone.holds < 0 else Holds.MINE if zone.holds == my_team else Holds.THEIRS
	for who: int in Holds.values():
		now.lines[who].visible = who == holds
	now.inside.visible = true
	now.inside.material_override = _tints[holds]
	now.next.visible = false
	if zone.has("next_at"):
		var soon := _place(zone.next_at, zone.radius)
		for part: MeshInstance3D in soon.lines + [soon.inside]:
			part.visible = false
		soon.next.visible = true


static func color_of(holds: Holds) -> Color:
	return [NOBODY, View.FRIEND, View.FOE][holds]


func _forget() -> void:
	for spot: Vector2 in _places:
		_places[spot].all.queue_free()
	_places.clear()


static func _paint(color: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = color
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.render_priority = -1
	return paint


func _place(at: Vector2, radius: float) -> Dictionary:
	if not _places.has(at):
		var all := Node3D.new()
		add_child(all)
		var lines: Array[MeshInstance3D] = []
		for who: int in Holds.values():
			lines.append(_part(all, _line_of.bind(at, radius, who), _paints[who]))
		_places[at] = {"all": all, "lines": lines, "inside": _part(all, _inside.bind(at, radius), _tints[0]), "next": _part(all, _line.bind(at, radius - THIN, radius, true), _paints[0])}
	return _places[at]


func _part(all: Node3D, build: Callable, paint: StandardMaterial3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	build.call()
	node.mesh = _tool.commit()
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.sorting_offset = 50.0 # after the core, which has the same priority
	all.add_child(node)
	return node


func _line_of(at: Vector2, radius: float, who: Holds) -> void:
	_line(at, radius - LINE, radius, who == Holds.NOBODY)
	if who == Holds.MINE:
		_line(at, radius - LINE * 2.4, radius - LINE * 1.7)
	elif who == Holds.THEIRS:
		for k in TEETH:
			var a := TAU * k / TEETH
			var half := 0.18 / radius
			_corners(at, a - half, radius - 0.01, a + half, radius - 0.01, a, radius + TOOTH)


func _inside(at: Vector2, radius: float) -> void:
	var steps := TINTED if floor_at.is_valid() else 1
	for k in steps:
		_line(at, radius * k / steps, radius * (k + 1) / steps)


## Round the middle, from so many metres to so many.
func _line(at: Vector2, from: float, to: float, dashed := false) -> void:
	for k in PIECES:
		if dashed and k / DASH % 2 == 1:
			continue
		var a := TAU * k / PIECES
		var b := TAU * (k + 1) / PIECES
		_corners(at, a, from, b, from, b, to)
		_corners(at, a, from, b, to, a, to)


## A triangle, each corner as a direction and metres from the middle, all on the floor below its own middle.
func _corners(at: Vector2, a: float, a_out: float, b: float, b_out: float, c: float, c_out: float) -> void:
	var one := Vector3(at.x + sin(a) * a_out, HEIGHT, at.y + cos(a) * a_out)
	var two := Vector3(at.x + sin(b) * b_out, HEIGHT, at.y + cos(b) * b_out)
	var three := Vector3(at.x + sin(c) * c_out, HEIGHT, at.y + cos(c) * c_out)
	if floor_at.is_valid():
		var up := Vector3.UP * float(floor_at.call((one + two + three) / 3.0))
		one += up
		two += up
		three += up
	_tool.add_vertex(one)
	_tool.add_vertex(two)
	_tool.add_vertex(three)
