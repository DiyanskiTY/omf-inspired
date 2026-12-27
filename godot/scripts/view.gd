class_name View
## Turns sim positions (metres, x right, y up, z towards the viewer) into
## pixels for the tilted camera. The sprites are baked for the same tilt.

const PIXELS_PER_METRE := 50.0
const TILT_DEGREES := 40.0

const FRIEND := Color("5aa9c8")
const FOE := Color("c8463c")
const ME := Color("9fe0f2")


static func ground_squash() -> float:
	return sin(deg_to_rad(TILT_DEGREES))


## Where a point's shadow falls on screen.
static func ground(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z * ground_squash()) * PIXELS_PER_METRE


## How many pixels up a height is.
static func lift(height: float) -> float:
	return height * cos(deg_to_rad(TILT_DEGREES)) * PIXELS_PER_METRE


static func point(p: Vector3) -> Vector2:
	return ground(p) - Vector2(0.0, lift(p.y))


## The point at `height` metres above the floor that is drawn at `pixel`.
static func unproject(pixel: Vector2, height: float) -> Vector3:
	var flat := (pixel + Vector2(0.0, lift(height))) / PIXELS_PER_METRE
	return Vector3(flat.x, height, flat.y / ground_squash())


## Sim yaw (forward = (sin, cos) in x, z) of a flat direction.
static func yaw_of(direction: Vector2) -> float:
	return atan2(direction.x, direction.y)


## Which of the eight drawn directions is closest: 0 right, 1 up-right, 2 up...
static func direction_index(yaw: float) -> int:
	return posmod(roundi((rad_to_deg(yaw) - 90.0) / 45.0), 8)


static func team_color(fighter: Dictionary, local_team: int) -> Color:
	return FRIEND if fighter.team == local_team else FOE
