extends RefCounted
## Small aim help (DECISIONS #54): while you are comboing an enemy, the aim you
## send goes to them, so a juggle that drifts sideways does not drop. It turns
## the fighter only, never the camera, and the rules know nothing about it.

const MAX_DEGREES := 35.0
const MAX_DISTANCE := 4.0
## On the floor or getting up they can't be hit, so there is nothing to follow.
const OUT_OF_REACH := ["knockdown", "get_up", "knocked_out"]

var on := true

var _target := -1


## Remember who you just hit. Of several, the one closest to where you aim.
func note_hits(hits: Array[Dictionary], local_slot: int, aim: float, fighters: Array) -> void:
	var best := INF
	for hit in hits:
		if hit.attacker != local_slot or hit.blocked or hit.parried:
			continue
		var off := _degrees_off(aim, fighters[local_slot], fighters[hit.defender])
		if off < best:
			best = off
			_target = hit.defender


func forget() -> void:
	_target = -1


## The yaw to send when the player aims along `aim`.
func apply(aim: float, local_slot: int, fighters: Array) -> float:
	if _target < 0:
		return aim
	var me: Dictionary = fighters[local_slot]
	var target: Dictionary = fighters[_target]
	if target.combo_hits == 0 or target.state in OUT_OF_REACH:
		_target = -1
		return aim
	if not on or not _near(me, target):
		return aim
	var off := _degrees_off(aim, me, target)
	if off > MAX_DEGREES:
		return aim
	# Turning to somebody else wins over the help.
	for other: Dictionary in fighters:
		if other.team != me.team and other.slot != _target and _near(me, other) and _degrees_off(aim, me, other) < off:
			return aim
	return _yaw_to(me, target)


static func _near(me: Dictionary, other: Dictionary) -> bool:
	return _flat(me, other).length() < MAX_DISTANCE


static func _degrees_off(aim: float, me: Dictionary, other: Dictionary) -> float:
	return absf(rad_to_deg(angle_difference(aim, _yaw_to(me, other))))


static func _yaw_to(me: Dictionary, other: Dictionary) -> float:
	var way := _flat(me, other)
	return atan2(way.x, way.y)


static func _flat(me: Dictionary, other: Dictionary) -> Vector2:
	return Vector2(other.position.x - me.position.x, other.position.z - me.position.z)
