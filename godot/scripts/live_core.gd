extends MeshInstance3D
## The core of the arena, the disc in the middle that charges and then shocks (DECISIONS #101), as `SimHost.core` tells
## it. Looks only. It is drawn exactly as far as the rules shock.

const CORE := preload("res://arenas/core.gdshader")
const HEIGHT := 0.012 ## metres above the floor, just below the panels
const GOES_OUT := 12.0 ## ticks in which it gets dark at the end

## How far it shocks from the middle right now (m), 0 = it doesn't. For the lightning over it.
var live := 0.0

var _paint := ShaderMaterial.new()
var _live_for := 0


func _ready() -> void:
	_paint.shader = CORE
	_paint.render_priority = -1 # over the glass, below the panels
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = PlaneMesh.new()
	position.y = HEIGHT
	visible = false


## Once a tick.
func on_tick(core: Dictionary) -> void:
	visible = core.get("lit", false)
	var shocks: bool = visible and core.left == 0
	live = core.radius if shocks else 0.0
	_live_for = _live_for + 1 if shocks else 0
	if not visible:
		return
	mesh.size = Vector2.ONE * core.radius * 2.0
	_paint.set_shader_parameter("radius", core.radius)
	_paint.set_shader_parameter("live", clampf((core.live - _live_for + 1) / GOES_OUT, 0.01, 1.0) if shocks else 0.0)
	_paint.set_shader_parameter("grown", 1.0 - float(core.left) / core.warn)
