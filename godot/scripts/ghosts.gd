extends Node3D
## Fading copies of a fighter that stay where it was a moment ago. Decoration only.

const GhostShader := preload("res://figures/ghost.gdshader")
## Ticks until a copy is gone.
const FADE := 13.0

var _of: Skeleton3D
var _copies: Array[Node3D] = []
var _skeletons: Array[Skeleton3D] = []
var _paints: Array[ShaderMaterial] = []
var _ages: Array[float] = []
var _strength := 0.0
var _wanted := false


## `count` copies of the figure at most, `strength` is how solid a new one looks (0 to 1).
func setup(figure: String, of: Skeleton3D, color: Color, count: int, strength: float) -> void:
	_of = of
	_strength = strength
	for i in count:
		var copy: Node3D = load(figure).instantiate()
		copy.find_children("*", "AnimationPlayer", true, false)[0].free()
		copy.top_level = true
		copy.visible = false
		add_child(copy)
		var paint := ShaderMaterial.new()
		paint.shader = GhostShader
		paint.set_shader_parameter("color", color)
		for part: MeshInstance3D in copy.find_children("*", "MeshInstance3D", true, false):
			part.material_override = paint
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_copies.append(copy)
		_skeletons.append(copy.find_children("*", "Skeleton3D", true, false)[0])
		_paints.append(paint)
		_ages.append(FADE)
	# Only then the pose is complete, with the cloth where it swung.
	_of.skeleton_updated.connect(_copy_pose)


## Leaves a copy of the pose that is drawn next.
func leave() -> void:
	_wanted = true


func on_tick() -> void:
	for i in _copies.size():
		_ages[i] = minf(_ages[i] + 1.0, FADE)
		_copies[i].visible = _ages[i] < FADE
		_paints[i].set_shader_parameter("alpha", _strength * (1.0 - _ages[i] / FADE))


## No copy is left.
func clear() -> void:
	_wanted = false
	_ages.fill(FADE)
	on_tick()


func _copy_pose() -> void:
	if not _wanted:
		return
	_wanted = false
	var oldest := _ages.find(_ages.max())
	_ages[oldest] = 0.0
	_copies[oldest].global_transform = (_of.get_parent() as Node3D).global_transform
	for i in _of.get_bone_count():
		_skeletons[oldest].set_bone_pose(i, _of.get_bone_pose(i))
