extends Node3D
## The panels in the floor that glow and then shock (DECISIONS #97), as `SimHost.panels` tells it. Looks only. Each is
## the seven hexagons the rules shock on, so what glows is what hurts.

const PANEL := preload("res://arenas/panel.gdshader")
const HEIGHT := 0.015 ## metres above the floor
const GOES_OUT := 8.0 ## ticks in which a panel gets dark at the end

## Where they shock right now (x, z), for the lightning over them.
var live: PackedVector2Array = []

var _shown: Array[MeshInstance3D] = []
var _paint := ShaderMaterial.new() # all of them are as far as each other
var _mesh: ArrayMesh
var _live_for := 0


func _ready() -> void:
	_paint.shader = PANEL


## Once a tick. `lasts`: ticks they shock.
func on_tick(panels: Dictionary) -> void:
	var lit: PackedVector2Array = panels.get("lit", PackedVector2Array())
	if not lit.is_empty() and _mesh == null:
		_mesh = _seven(panels.tile)
		_paint.set_shader_parameter("half_tile", panels.tile / 2.0)
	while _shown.size() < lit.size():
		var node := MeshInstance3D.new()
		node.mesh = _mesh
		node.material_override = _paint
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_shown.append(node)
	for i in _shown.size():
		_shown[i].visible = i < lit.size()
		if _shown[i].visible:
			_shown[i].position = Vector3(lit[i].x, HEIGHT, lit[i].y)
	var shocks: bool = not lit.is_empty() and panels.left == 0
	live = lit if shocks else PackedVector2Array()
	_live_for = _live_for + 1 if shocks else 0
	if shocks:
		_paint.set_shader_parameter("live", clampf((panels.live - _live_for + 1) / GOES_OUT, 0.01, 1.0))
	elif not lit.is_empty():
		_paint.set_shader_parameter("live", 0.0)
		_paint.set_shader_parameter("grown", 1.0 - float(panels.left) / panels.warn)


## A hexagon with its points towards z, as the floor is painted, and the six round it.
func _seven(tile: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner := func(i: int) -> Vector3: return Vector3.BACK.rotated(Vector3.UP, i * TAU / 6.0) * tile / sqrt(3.0)
	for k in 7:
		var middle := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 6.0) * tile if k < 6 else Vector3.ZERO
		for i in 6:
			var out: Vector3 = (corner.call(i) + corner.call(i + 1)).normalized() * tile
			# A side with none of the seven behind it.
			tool.set_color(Color.WHITE if (middle + out).length() > tile * 1.1 else Color.BLACK)
			for point: Array in [[Vector3.ZERO, 0.0], [corner.call(i + 1), 1.0], [corner.call(i), 1.0]]:
				tool.set_uv(Vector2(point[1], 0.0))
				tool.add_vertex(middle + point[0])
	return tool.commit()
