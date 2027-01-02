extends RefCounted
## Keeps the feet on the floor. A foot that stands stays on its spot while the body moves on; then it steps after the body.
## On stairs each of them stands on its own step. Works for whatever a fighter does on the ground and in every direction, so nobody glides in a fixed pose. Looks only.

const THIGH := 0.43 # metres, tools/sprites/rig.py
const SHIN := 0.42
const TOE := Vector3(0, 0.16, -0.092) # of the sole, seen from the ankle
const HEEL := Vector3(0, -0.09, -0.092)

## A step at two metres a second: seconds in the air, seconds both feet stand until the next. Faster, both get shorter.
const SWING := 7.0 / 60.0
const BOTH_STAND := 4.0 / 60.0
const QUICKEST := 0.55
const LIFT := 0.075
## Metres a foot may land ahead of where it is drawn, and be left behind before it slips after all.
const AHEAD := 0.28
const BEHIND := 0.40
## The hips sink this far at most, so that a leg reaches the spot its foot stands on, metres. A leg is never quite straight.
const SINKS := 0.12
const LONGEST := (THIGH + SHIN) * 0.99
## Left behind this far it wants to step, and standing still again it steps back into the drawn stance, metres.
const STEPS_FROM := 0.10
const SETTLES_FROM := 0.06
## Held this far from where it is drawn a foot steps, whichever way that is, metres.
const TOO_FAR := 0.30
## The body turned this far over a standing foot: it steps, in radians.
const TWIST := 0.6
## Drawn higher than this a foot is in the air, metres. Going over the floor faster than this it can't be held, metres per
## second: then it flies this far above it instead of scraping along.
const IN_THE_AIR := 0.03
const TOO_FAST := 5.0
const FLIES := 0.05
const FLIES_IN_A_DASH := 0.13 # from one and a half times that speed on
## Slower than this he stands, metres per second.
const STILL := 0.3
## A floor this much higher or lower than the one below the middle of him is no step of stairs, and his foot stays level,
## metres. How quickly a foot goes up or down to its step, and how far the hips sink more for the lower one.
const REACHES := 0.4
const CLIMBS := 30.0
## After a longer break than this between two pictures the feet are simply where they are drawn, seconds.
const BREAK := 0.2
## A foot that was up this far and is down to this again has come down, metres.
const LIFTED := 0.02
const DOWN := 0.012


## A foot has come down (for its sound).
signal came_down


class Foot:
	var side := ""
	var bones: Array[int] = [] # thigh, shin, foot
	var off := Vector3.ZERO # from where it is drawn to where it stands
	var twist := 0.0 # the same for the way it points
	var home := Vector3.ZERO # where it is drawn, last time
	var heading := 0.0
	var swing := -1.0 # 0 to 1 through a step, below 0 it stands
	var from := Vector3.ZERO
	var from_twist := 0.0
	var high := 0.0
	var step := 0.0 # how high the floor is below it, from the floor below the middle of him
	var floor_there := 0.0 # and in the arena
	var lands := false # drawn on the floor
	var flies := false # but too fast to stand on it
	var ends: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] # toe and heel, from the ankle as drawn
	var stood: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] # where they were, last time
	var went := Vector3.ZERO # how far the drawing would carry it off its spot now
	var turned := 0.0
	var drawn_up := 0.0 # metres above the floor as drawn
	var was_up := 0.0 # and the highest since it last came down


## Says how high the floor is drawn (arena_base.gd); none = flat, at 0.
var ground: Node3D

var _skeleton: Skeleton3D
var _pelvis := 0
var _feet: Array[Foot] = []
var _place := Vector3.ZERO
var _speed := Vector3.ZERO
var _since_step := 1.0
var _last: Foot # that stepped
var _known := false
## The pose before the feet were held, to give back.
var _drawn := {}
var _drawn_pelvis := Vector3.ZERO


func setup(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_pelvis = skeleton.find_bone("pelvis")
	for side in ["R", "L"]:
		var foot := Foot.new()
		foot.side = side
		for bone in ["thigh.", "shin.", "foot."]:
			foot.bones.append(skeleton.find_bone(bone + side))
		_feet.append(foot)


## Put somewhere else: the feet go along.
func reset() -> void:
	_known = false


## Every drawn frame, last of all. `stands`: he is on the ground and in a pose drawn standing. `on_feet`: on the ground,
## and only with his feet.
func hold(delta: float, stands: bool, on_feet := true) -> void:
	var world := _skeleton.global_transform
	_known = _known and delta < BREAK
	if not _known:
		_place = world.origin
		_speed = Vector3.ZERO
	var now := (world.origin - _place) / maxf(delta, 0.0001)
	now.y = 0.0
	_speed = _speed.lerp(now, 1.0 - exp(-40.0 * delta))
	_place = world.origin
	_since_step += delta
	_drawn.clear()
	_drawn_pelvis = _skeleton.get_bone_pose_position(_pelvis)
	for foot in _feet:
		_look(foot, world, delta, stands)
	_let_fly(delta, stands)
	if stands:
		_step_out()
	for foot in _feet:
		_swing(foot, delta)
	for foot in _feet:
		for i in 2:
			foot.stood[i] = foot.home + foot.off + foot.ends[i].rotated(Vector3.UP, foot.twist)
	for foot in _feet:
		_find_step(foot, world.origin, delta, on_feet)
	_known = true
	var goals: Array[Vector3] = []
	var held := false
	for foot in _feet:
		goals.append(world * _skeleton.get_bone_global_pose(foot.bones[2]).origin + foot.off + Vector3.UP * (foot.high + foot.step))
		_come_down(foot)
		held = held or foot.off.length() > 0.0005 or absf(foot.twist) > 0.002 or foot.high > 0.0005 or absf(foot.step) > 0.0005
	if not held:
		return
	_move_hips(world, Vector3.DOWN * _too_short(world, goals))
	for i in 2:
		place(_feet[i].side, goals[i], _feet[i].twist)


## Gives the skeleton back the pose it had before `hold`.
func undo() -> void:
	for bone: int in _drawn:
		_skeleton.set_bone_pose_rotation(bone, _drawn[bone])
	if _known:
		_skeleton.set_bone_pose_position(_pelvis, _drawn_pelvis)


## Bends a leg so that its ankle gets to this spot of the arena, the foot turned by `twist`. The knee keeps its side.
func place(side: String, at: Vector3, twist: float) -> void:
	var foot: Foot = _feet[0] if side == "R" else _feet[1]
	var hip := _skeleton.get_bone_global_pose(foot.bones[0])
	var knee := _skeleton.get_bone_global_pose(foot.bones[1])
	var ankle := _skeleton.get_bone_global_pose(foot.bones[2])
	for bone in foot.bones:
		if not _drawn.has(bone):
			_drawn[bone] = _skeleton.get_bone_pose_rotation(bone)
	var goal := _skeleton.global_transform.affine_inverse() * at
	var old_way := ankle.origin - hip.origin
	var way := goal - hip.origin
	var far := clampf(way.length(), 0.15, (THIGH + SHIN) * 0.998)
	way = way.normalized()
	var swung := Quaternion(old_way.normalized(), way)
	var bend := swung * (knee.origin - hip.origin)
	bend = (bend - way * bend.dot(way)).normalized()
	var along := (THIGH * THIGH - SHIN * SHIN + far * far) / (2.0 * far)
	var new_knee := hip.origin + way * along + bend * sqrt(maxf(THIGH * THIGH - along * along, 0.0))
	var new_ankle := hip.origin + way * far
	var thigh := _turned(swung, knee.origin - hip.origin, new_knee - hip.origin) * hip.basis.get_rotation_quaternion()
	var shin := _turned(swung, ankle.origin - knee.origin, new_ankle - new_knee) * knee.basis.get_rotation_quaternion()
	var sole := Quaternion(_up(), twist) * ankle.basis.get_rotation_quaternion()
	var above := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(foot.bones[0])).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(foot.bones[0], above.inverse() * thigh)
	_skeleton.set_bone_pose_rotation(foot.bones[1], thigh.inverse() * shin)
	_skeleton.set_bone_pose_rotation(foot.bones[2], shin.inverse() * sole)


## Turns both legs round the middle of the figure, below hips that stay as they are.
func turn_legs(angle: float) -> void:
	var world := _skeleton.global_transform
	var middle := Vector3(world.origin.x, 0.0, world.origin.z)
	for foot in _feet:
		var at := world * _skeleton.get_bone_global_pose(foot.bones[2]).origin - middle
		place(foot.side, middle + at.rotated(Vector3.UP, angle), angle)
	_drawn.clear()


## Where the foot is drawn now, and how far that is from where it stands. It is the end on the floor that stands: on
## tiptoe the toe stays, and the ankle goes on.
func _look(foot: Foot, world: Transform3D, delta: float, stands: bool) -> void:
	var pose := world * _skeleton.get_bone_global_pose(foot.bones[2])
	var toe := pose * TOE
	var heel := pose * HEEL
	var home := Vector3(pose.origin.x, 0.0, pose.origin.z)
	var heading := atan2(toe.x - home.x, toe.z - home.z)
	var turned := angle_difference(heading, foot.heading) if _known else 0.0
	foot.turned = clampf(foot.twist + turned, -TWIST * 1.5, TWIST * 1.5) - foot.twist
	foot.home = home
	foot.heading = heading
	foot.ends[0] = Vector3(toe.x, 0.0, toe.z) - home
	foot.ends[1] = Vector3(heel.x, 0.0, heel.z) - home
	var end := 0 if toe.y <= heel.y else 1
	foot.went = foot.stood[end] - home - foot.off - foot.ends[end].rotated(Vector3.UP, foot.twist + foot.turned) if _known else Vector3.ZERO
	if not _known:
		foot.off = Vector3.ZERO
		foot.twist = 0.0
		foot.swing = -1.0
	foot.drawn_up = minf(toe.y, heel.y) - world.origin.y
	foot.lands = stands and foot.drawn_up < IN_THE_AIR
	if not _known:
		foot.was_up = 0.0


func _come_down(foot: Foot) -> void:
	var up := foot.drawn_up + foot.high
	if up > LIFTED:
		foot.was_up = maxf(foot.was_up, up)
	elif up < DOWN and foot.was_up > 0.0:
		came_down.emit()
		foot.was_up = 0.0


## The step of the stairs that this foot is over, the upper one if it is over two. A foot that stands does not move
## while the body goes up or down.
func _find_step(foot: Foot, at: Vector3, delta: float, on_feet: bool) -> void:
	if ground == null:
		return
	var there := at.y
	if on_feet:
		var floors: Array[float] = []
		for end in foot.ends:
			var below: float = ground.floor_at(foot.home + foot.off + end.rotated(Vector3.UP, foot.twist))
			if absf(below - at.y) <= REACHES:
				floors.append(below)
		if floors:
			there = floors.max()
	if not _known:
		foot.floor_there = there
	foot.floor_there = lerpf(foot.floor_there, there, 1.0 - exp(-CLIMBS * delta))
	foot.step = clampf(foot.floor_there - at.y, -REACHES, REACHES)


## Holds the feet that can be held and lets go of the others.
func _let_fly(delta: float, stands: bool) -> void:
	var fast: Array[bool] = []
	for i in 2:
		fast.append(_feet[i].went.length() > TOO_FAST * delta)
	var stays: Array[bool] = [_stays(0, fast), _stays(1, fast)]
	for i in 2:
		var foot := _feet[i]
		foot.flies = stands and foot.lands and not stays[i]
		if foot.lands and stays[i]:
			if foot.swing < 0.0:
				foot.off = (foot.off + foot.went).limit_length(maxf(BEHIND, foot.off.length()))
				foot.twist += foot.turned
			continue
		foot.swing = -1.0
		foot.off *= exp(-16.0 * delta)
		foot.twist *= exp(-16.0 * delta)


## Turning on the spot both feet are drawn too fast to be held. Then one of them holds all the same as long as the leg
## reaches: the one that stood already, else the slower one.
func _stays(i: int, fast: Array[bool]) -> bool:
	var foot := _feet[i]
	var other := _feet[1 - i]
	if not fast[i]:
		return true
	if _speed.length() > TOO_FAST or (foot.off + foot.went).length() > BEHIND:
		return false
	if not other.lands or other.swing >= 0.0:
		return true
	if not fast[1 - i]:
		return false
	return not foot.flies if foot.flies != other.flies else foot.went.length() <= other.went.length()


## Which foot steps next, if any: one at a time and by turns, else the one left behind furthest.
func _step_out() -> void:
	if _feet.any(func(foot: Foot) -> bool: return foot.swing >= 0.0 or foot.flies):
		return
	var walking := _speed.length() > STILL
	var way := _speed.normalized()
	var next: Foot = null
	var most := 0.0
	for foot in _feet:
		var need := absf(foot.twist) / TWIST
		if foot.off.length() > TOO_FAR:
			need = 1.0 + foot.off.length()
		if walking:
			var behind := -foot.off.dot(way)
			if behind > STEPS_FROM and (_since_step > BOTH_STAND * _hurry() or behind > AHEAD):
				need = maxf(need, 1.0 + behind + (0.0 if foot == _last else 0.2))
		elif _since_step > BOTH_STAND and (foot.off.length() > SETTLES_FROM or absf(foot.twist) > TWIST / 3.0):
			need = maxf(need, 1.0 + foot.off.length())
		if need >= 1.0 and need > most:
			next = foot
			most = need
	if next:
		_last = next
		next.swing = 0.0
		next.from = next.home + next.off
		next.from_twist = next.heading + next.twist


func _swing(foot: Foot, delta: float) -> void:
	if foot.swing < 0.0:
		var up := lerpf(FLIES, FLIES_IN_A_DASH, clampf(_speed.length() / TOO_FAST * 2.0 - 2.0, 0.0, 1.0))
		foot.high = lerpf(up if foot.flies else 0.0, foot.high, exp(-45.0 * delta))
		return
	foot.swing = minf(foot.swing + delta / (SWING * _hurry()), 1.0)
	var on := foot.swing * foot.swing * (3.0 - 2.0 * foot.swing)
	var ahead := (_speed * (SWING / 2.0 + BOTH_STAND) * _hurry()).limit_length(AHEAD) if _speed.length() > STILL else Vector3.ZERO
	foot.off = foot.from.lerp(foot.home + ahead, on) - foot.home
	foot.twist = angle_difference(foot.heading, foot.from_twist) * (1.0 - on)
	foot.high = LIFT * sin(PI * foot.swing) * clampf(foot.from.distance_to(foot.home + ahead) / 0.25, 0.4, 1.0)
	if foot.swing >= 1.0:
		foot.swing = -1.0
		foot.high = 0.0
		_since_step = 0.0


## The faster he goes, the shorter his steps last.
func _hurry() -> float:
	return clampf(2.0 / maxf(_speed.length(), 0.1), QUICKEST, 1.0)


## How far the hips have to sink until both legs reach the spots their feet go to.
func _too_short(world: Transform3D, goals: Array[Vector3]) -> float:
	var most := 0.0
	for i in 2:
		var hip := world * _skeleton.get_bone_global_pose(_feet[i].bones[0]).origin
		var side := Vector2(hip.x - goals[i].x, hip.z - goals[i].z).length()
		most = maxf(most, hip.y - goals[i].y - sqrt(maxf(LONGEST * LONGEST - side * side, 0.0)))
	return minf(most, SINKS - minf(_feet[0].step, _feet[1].step) if _feet[0].step < 0.0 or _feet[1].step < 0.0 else SINKS)


func _move_hips(world: Transform3D, shift: Vector3) -> void:
	var parent := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(_pelvis)).basis.orthonormalized()
	_skeleton.set_bone_pose_position(_pelvis, _drawn_pelvis + parent.inverse() * (world.basis.orthonormalized().inverse() * shift))


## Up in the arena, seen from the skeleton.
func _up() -> Vector3:
	return (_skeleton.global_transform.basis.orthonormalized().inverse() * Vector3.UP).normalized()


## The turn that brings a bone from its old direction to its new one, on top of `swung`.
static func _turned(swung: Quaternion, old: Vector3, new: Vector3) -> Quaternion:
	return Quaternion((swung * old).normalized(), new.normalized()) * swung
