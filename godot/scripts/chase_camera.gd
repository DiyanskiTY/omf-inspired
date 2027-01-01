extends Camera3D
## Raised camera behind the local fighter (DECISIONS #53). The mouse turns it,
## and where it looks is where the fighter aims.

## Metres from the point it looks at.
@export_range(4.0, 14.0) var distance := 8.0
@export_range(10.0, 60.0) var tilt_degrees := 30.0
## Height of the point it looks at. Higher puts the fighter lower on screen.
@export_range(0.0, 3.0) var look_height := 1.9
## Metres to the right, so the fighter does not cover what is straight ahead.
@export_range(-1.5, 1.5) var side := 0.5
## Radians per pixel of mouse movement.
@export var mouse_speed := 0.004

@export_group("Crowd")
## With this many enemies close by, it eases back by `crowd_extra` metres.
@export var crowd_size := 3
@export var crowd_radius := 6.0
@export var crowd_extra := 2.0

## Looking at the fighter's face: closer, lower and a little from the side he turns his chest to.
const FRONT_DISTANCE := 0.6 # of the normal distance
const FRONT_TILT := 10.0
const FRONT_TURN := deg_to_rad(155.0)

const FOLLOW_SPEED := 14.0
## Jumps move the view only part of the way up.
const FOLLOW_HEIGHT := 0.6
## The floor below him moves it all the way, but no faster than this, or running off an edge would jerk it.
const FOLLOW_FLOOR := 7.0
## It never gets closer to a floor than this, metres.
const OVER_FLOOR := 0.5
## Slow on purpose: quick zooms make melee range hard to judge.
const EASE_OUT := 1.5
const EASE_BACK := 0.6

## Direction the fighter aims along, as a sim yaw: forward = (sin, 0, cos).
var yaw := 0.0
## Shows him from the front for as long as it is on. Aim and controls stay as they are.
var from_front := false
## Extra metres from the crowd rule right now.
var pulled_back := 0.0

## How high the floor is somewhere (x, z); not set = flat, at 0.
var floor_at := Callable()

var _follow := Vector3.ZERO
var _level := 0.0


func turn(pixels: float) -> void:
	yaw = wrapf(yaw - pixels * mouse_speed, -PI, PI)


## A stick or WASD direction (x right, y towards the viewer) as the sim's x, z.
func to_world(stick: Vector2) -> Vector2:
	var ahead := Vector2(sin(yaw), cos(yaw))
	var right := Vector2(-ahead.y, ahead.x)
	return right * stick.x - ahead * stick.y


func jump_to(fighter: Vector3) -> void:
	_level = _floor_below(fighter)
	_follow = _follow_point(fighter)
	pulled_back = 0.0
	_place(Vector3.ZERO)


func follow(fighter: Vector3, enemies: Array[Vector3], delta: float, shake := Vector3.ZERO) -> void:
	var near := enemies.filter(func(e: Vector3) -> bool: return e.distance_to(fighter) < crowd_radius).size()
	var goal := crowd_extra if near >= crowd_size else 0.0
	var speed := EASE_OUT if goal > pulled_back else EASE_BACK
	pulled_back = lerpf(pulled_back, goal, 1.0 - exp(-speed * delta))
	_level = lerpf(_level, _floor_below(fighter), 1.0 - exp(-FOLLOW_FLOOR * delta))
	_follow = _follow.lerp(_follow_point(fighter), 1.0 - exp(-FOLLOW_SPEED * delta))
	_place(shake)


## Screen position of a point. Behind the camera there is none, so the result
## lies far off screen in the direction you would have to turn.
func to_screen(point: Vector3) -> Vector2:
	if not is_position_behind(point):
		return unproject_position(point)
	var way := point - _follow
	var angle := angle_difference(atan2(way.x, way.z), _view_yaw())
	return get_viewport().get_visible_rect().size / 2.0 + Vector2(sin(angle), -cos(angle)) * 10000.0


func _follow_point(fighter: Vector3) -> Vector3:
	return Vector3(fighter.x, lerpf(_level, fighter.y, FOLLOW_HEIGHT), fighter.z)


func _floor_below(at: Vector3) -> float:
	return floor_at.call(Vector2(at.x, at.z)) if floor_at.is_valid() else 0.0


func _view_yaw() -> float:
	return yaw + (FRONT_TURN if from_front else 0.0)


func _place(shake: Vector3) -> void:
	var tilt := deg_to_rad(FRONT_TILT if from_front else tilt_degrees)
	var ahead := Vector3(sin(_view_yaw()), 0.0, cos(_view_yaw()))
	var right := Vector3(-ahead.z, 0.0, ahead.x)
	var look := _follow + shake + (Vector3.UP * 1.1 if from_front else Vector3.UP * look_height + right * side)
	var away := distance * FRONT_DISTANCE if from_front else distance + pulled_back
	var eye := look - (ahead * cos(tilt) - Vector3.UP * sin(tilt)) * away
	eye.y = maxf(eye.y, _floor_below(eye) + OVER_FLOOR)
	look_at_from_position(eye, look)
