extends Node3D
## Grey stand-in for a fighter in the 3D test: the capsule the rules use for
## getting hit, an arm that swings with the move's real timing, and a ball where
## the attack hits. The real figures replace this file.

const GREY := Color("8b919b")
const WIND_UP := Color("e0b040")
const STRUCK := Color("ffffff")
const SAFE := Color("6fc4e0")
const DOWN := Color("5a5f68")
const HIT_BALL := Color(1.0, 0.45, 0.1, 0.55)

const LEAN := {"launched": -65.0, "knockdown": -90.0, "knocked_out": -90.0, "get_up": -40.0, "guard_broken": -22.0, "hit_stun": -16.0, "pursuit": 35.0, "dodge": 40.0, "floor_roll": 60.0}

## Says how high the floor is drawn (arena_base.gd); none = flat, at 0.
var ground: Node3D
var _pose := Node3D.new()
var _body := MeshInstance3D.new()
var _arm := MeshInstance3D.new()
var _shield := MeshInstance3D.new()
var _ring := MeshInstance3D.new()
var _ball := MeshInstance3D.new()
var _skin := StandardMaterial3D.new()

var _yaw := 0.0
var _prev_yaw := 0.0
var _lean := 0.0
var _flash := 0
var _radius := 0.6
## Towards whoever hit last: a falling fighter falls away from them, while its
## facing in the rules stays as it was.
var _fall_yaw := 0.0


func setup(f: Dictionary, team_color: Color) -> void:
	_radius = f.radius
	_yaw = f.facing
	_prev_yaw = _yaw
	_fall_yaw = _yaw
	add_child(_pose)
	var capsule := CapsuleMesh.new()
	capsule.radius = f.radius * 0.72
	capsule.height = f.height
	_part(_body, capsule, _skin, _pose)
	_body.position.y = f.height / 2.0
	var visor := MeshInstance3D.new()
	_part(visor, _box(Vector3(f.radius * 0.95, 0.14, 0.2)), _paint(team_color, true), _pose)
	visor.position = Vector3(0.0, f.height * 0.84, f.radius * 0.62)
	_part(_arm, _box(Vector3(0.2, 0.2, 1.0)), _skin, _pose)
	_part(_shield, _box(Vector3(1.1, 1.3, 0.08)), _paint(Color(SAFE, 0.5), true), _pose)
	_shield.position = Vector3(0.0, 1.15, f.radius + 0.25)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.8
	_part(_ring, torus, _paint(team_color, true), self)
	_ring.scale.y = 0.15
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	_part(_ball, sphere, _paint(HIT_BALL, true), self)
	_ball.top_level = true
	_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Once per sim tick.
func on_tick(f: Dictionary) -> void:
	_prev_yaw = _yaw
	_yaw = f.facing
	_flash = maxi(_flash - 1, 0)


## Back at the start.
func start_over(f: Dictionary) -> void:
	_yaw = f.facing
	_prev_yaw = _yaw
	_flash = 0


## The arena has shocked him.
func take_shock(_event: Dictionary, _me: Dictionary, _to_wire: Vector3) -> void:
	_flash = 6


func take_hit(from: Dictionary, me: Dictionary) -> void:
	_flash = 4
	var way := Vector2(from.position.x - me.position.x, from.position.z - me.position.z)
	_fall_yaw = atan2(way.x, way.y) if way.length() > 0.05 else float(me.facing)


## Every drawn frame. `fraction` blends the last two ticks.
func show_state(f: Dictionary, fraction: float, delta: float) -> void:
	position = f.prev_position.lerp(f.position, fraction)
	_ring.position.y = (ground.lies_at(position) if ground else 0.0) + 0.03 - position.y
	var yaw := lerp_angle(_prev_yaw, _yaw, fraction)
	if f.state in ["launched", "knockdown", "get_up", "knocked_out"]:
		yaw = _fall_yaw
	elif f.state in ["dodge", "floor_roll"]:
		yaw = atan2(f.velocity.x, f.velocity.z) if Vector2(f.velocity.x, f.velocity.z).length() > 0.1 else yaw
	_lean = lerpf(_lean, LEAN.get(f.state, 0.0), 1.0 - exp(-22.0 * delta))
	_pose.rotation = Vector3(deg_to_rad(_lean), yaw, 0.0)
	# Lying down, the capsule rests on the floor instead of sinking into it.
	_pose.position = Vector3(0.0, sin(deg_to_rad(absf(_lean))) * _radius * 0.72, 0.0)
	if f.frozen:
		_pose.position.x = 0.04 if Engine.get_process_frames() % 4 < 2 else -0.04
	_shield.visible = f.state in ["guard", "block_stun"]
	_ball.visible = f.hit_radius > 0.0
	if _ball.visible:
		_ball.global_position = f.hit_at
		_ball.scale = Vector3.ONE * f.hit_radius
	_swing(f)
	_skin.albedo_color = _color(f)


## The arm: pulled back in the wind-up, at the hit spot while it can hit.
func _swing(f: Dictionary) -> void:
	var shoulder := Vector3(-_radius * 0.75, 1.4, 0.0)
	var hand := shoulder + Vector3(0.0, -0.35, 0.3)
	if f.state in ["charging", "skill_charging"]:
		hand = shoulder + Vector3(-0.15, 0.3, -0.7)
	elif f.state == "attack":
		if f.frame <= f.startup:
			hand = shoulder + Vector3(-0.15, 0.3, -0.7 * f.frame / maxf(f.startup, 1.0))
		elif f.hit_radius > 0.0:
			hand = _pose.global_transform.affine_inverse() * Vector3(f.hit_at)
		else:
			var left: float = f.startup + f.active + f.recovery - f.frame
			hand = shoulder + Vector3(0.1, -0.35, 0.3 + 0.9 * clampf(left / maxf(f.recovery, 1.0), 0.0, 1.0))
	var way := hand - shoulder
	_arm.position = shoulder + way / 2.0
	_arm.basis = Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.95 else Vector3.RIGHT) * Basis.from_scale(Vector3(1.0, 1.0, way.length()))


func _color(f: Dictionary) -> Color:
	if _flash > 0:
		return STRUCK
	if f.invulnerable or f.safe > 0:
		return DOWN if f.state in ["knockdown", "knocked_out"] else SAFE
	if f.state in ["charging", "skill_charging"] or (f.state == "attack" and f.frame <= f.startup):
		return WIND_UP
	return GREY


static func _part(node: MeshInstance3D, mesh: Mesh, material: Material, parent: Node3D) -> void:
	node.mesh = mesh
	node.material_override = material
	parent.add_child(node)


static func _box(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


static func _paint(color: Color, glows := false) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	if glows:
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return paint
