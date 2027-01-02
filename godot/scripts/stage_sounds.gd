extends RefCounted
## What the stage and the tournament sound like: the floor that is about to go off and then does, what it does to somebody,
## the horn, the ring of zone mode, and who watches. Part of fight_sounds.gd. Decides nothing.
##
## **A warning is meant for you:** you hear it only if what glows is under you or a step away, once, as a short sign and not
## as a siren (the owner wants nothing that charges up, hums on or plays all the time). Going off is heard close by, and faint.
## Horn and ring are for everybody. Those who watch cheer for every knockout, once the blow itself is over.

const Desk := preload("res://scripts/sound_desk.gd")
const BUS := &"Stage"
## Metres from the edge of what glows at which you are warned, and from which you hear it go off.
const WARNED_WITHIN := 1.0
const HEARD_WITHIN := 3.0
## Later than this many ticks before it goes off a warning is none.
const TOO_LATE := 15
## Ticks for which somebody must hold the ring before the horn says so, or it would go to and fro with every step.
const HOLDS := 60
## Ticks after a knockout until they cheer. Any sooner and the blow covers it: that is why nobody heard it in the Foundry (#122).
const CHEER_AFTER := 20
## For as long they cheer. Who goes down meanwhile has had it, unless that one counts for more.
const CHEERS_FOR := 60
## Decibels: the end of a round, a knockout in your own fight, one of others.
const CHEER_AT_THE_END := 3.0
const CHEER_FOR_YOU := 0.0
const CHEER_FOR_OTHERS := -5.0
## Ticks after the last blow of a match until the horn: first the blow, then the cheer.
const HORN_AFTER := 75

var fights: Node3D ## fight_sounds.gd
var desk: Desk
## The cheer of those who watch here, "" where nobody does.
var crowd := ""

var _tick := 0
var _hurt := 0 ## how many of your fight the floor has got on this tick
var _hurt_others := false ## and somebody else
var _phase := ""
var _warned := {} ## what glows -> you have been warned of it
var _went := {} ## what went off -> it still does
var _horn_at := -1
var _cheer_at := -1 ## the tick on which they will cheer
var _how_loud := 0.0
var _cheered := -CHEERS_FOR
var _cheered_at := 0.0 ## decibels of that one
var _holder := -1 ## the team the horn named last
var _held := [-1, 0] ## who holds the ring now, for how many ticks
var _next_told := false


func clear() -> void:
	_hurt = 0
	_hurt_others = false
	_phase = ""
	_warned.clear()
	_went.clear()
	_horn_at = -1
	_cheer_at = -1
	_cheered = _tick - CHEERS_FOR
	_holder = -1
	_held = [-1, 0]
	_next_told = false


## The floor or the wire has got somebody. `mine`: you, or whoever you fight. Both of you at once is one shock, and a bit.
## However many of the others it gets at once, you hear one.
func hurts(event: Dictionary, mine: bool) -> void:
	if not mine and _hurt_others:
		return
	desk.play("wire" if event.wall >= 0 else "burn" if event.burns else "shock", event.position, &"Blows",
		Desk.Rank.MINE if mine else Desk.Rank.OTHERS, fights.OTHERS if not mine else fights.BESIDE if _hurt > 0 else 0.0)
	if mine:
		_hurt += 1
	else:
		_hurt_others = true


## Somebody was knocked out on the tick that is just being told. `mine`: in your own fight.
func knocked_out(mine: bool) -> void:
	_will_cheer(CHEER_FOR_YOU if mine else CHEER_FOR_OTHERS, _tick + 1)


## Once a tick, after the rules have said how the match stands. All of it as `SimHost` gives it.
func on_tick(fighters: Array, panels: Dictionary, core: Dictionary, fire: Dictionary, zone: Dictionary, match_state: Dictionary) -> void:
	_tick += 1
	var me: Dictionary = fighters[fights.watched]
	_floor("panel", not panels.get("lit", PackedVector2Array()).is_empty(), panels, _on_panels, me)
	_floor("core", core.get("lit", false), core, _on_core, me)
	_floor("fire", fire.get("lit", false), fire, _on_fire, me)
	_ring(zone, match_state, fighters)
	_follow(match_state)
	_hurt = 0
	_hurt_others = false


# ---- the floor

## `nearest`: the place of it that is closest to a spot (x, z).
func _floor(what: String, lit: bool, state: Dictionary, nearest: Callable, me: Dictionary) -> void:
	if not lit:
		_warned.erase(what)
		_went.erase(what)
		return
	var goes_off: bool = state.left == 0
	if goes_off and what in _went or not goes_off and (what in _warned or state.left < TOO_LATE or me.state == "knocked_out"):
		return
	var spot := Vector2(me.position.x, me.position.z)
	var at: Vector2 = nearest.call(state, spot)
	var away := at.distance_to(spot)
	if goes_off:
		_went[what] = true
		if away <= HEARD_WITHIN and _hurt == 0: # or you hear it by what it does
			desk.play(what + "_goes", Vector3(at.x, me.position.y, at.y), BUS, Desk.Rank.LEAST)
	elif away <= WARNED_WITHIN:
		_warned[what] = true
		desk.play(what + "_warns", Vector3(at.x, me.position.y, at.y), BUS, Desk.Rank.MINE)


## Each panel is a flower of seven hexagons: nearly as round as a disc that reaches one and a half of them from its middle.
func _on_panels(panels: Dictionary, spot: Vector2) -> Vector2:
	var best := Vector2.INF
	for middle: Vector2 in panels.lit:
		var at := middle + (spot - middle).limit_length(panels.tile * 1.5)
		if at.distance_to(spot) < best.distance_to(spot):
			best = at
	return best


func _on_core(core: Dictionary, spot: Vector2) -> Vector2:
	return spot.limit_length(core.radius)


func _on_fire(fire: Dictionary, spot: Vector2) -> Vector2:
	var middle: float = fire.middles[fire.arc]
	var turned := clampf(angle_difference(middle, atan2(spot.x, spot.y)), -fire.wide / 2.0, fire.wide / 2.0)
	var out := Vector2(sin(middle + turned), cos(middle + turned))
	return out * clampf(spot.dot(out), fire.from, fire.to)


# ---- the tournament

## "Fight", the end of a round, the end of the match. In practice there is none of it but the cheers.
func _follow(match_state: Dictionary) -> void:
	var before := _phase
	_phase = match_state.phase
	if before == "countdown" and _phase == "fight":
		_say("horn_fight")
	elif before == "fight" and _phase != "fight":
		if _phase == "over":
			_horn_at = _tick + HORN_AFTER
		_will_cheer(CHEER_AT_THE_END, _tick)
	if _horn_at == _tick:
		_say("horn_over")
	if _cheer_at == _tick:
		_cheer_at = -1
		if _tick - _cheered >= CHEERS_FOR or _how_loud > _cheered_at:
			_cheered = _tick
			_cheered_at = _how_loud
			if crowd:
				desk.play(crowd, fights.ears(), &"Crowd", Desk.Rank.MINE, _how_loud)


## Who has the ring, once they have held it for a second, and only if it was somebody else before. And where it goes next.
func _ring(zone: Dictionary, match_state: Dictionary, fighters: Array) -> void:
	if zone.is_empty() or match_state.phase != "fight":
		return
	if zone.has("next_at") and not _next_told:
		_say("ring_moves")
	_next_told = zone.has("next_at")
	_held = [zone.holds, _held[1] + 1 if zone.holds == _held[0] else 1]
	if _held[0] >= 0 and _held[0] != _holder and _held[1] >= HOLDS:
		_holder = _held[0]
		_say("ring_ours" if _holder == fighters[fights.watched].team else "ring_theirs")


## Several at once are one cheer, as loud as the one that counts most.
func _will_cheer(decibels: float, since: int) -> void:
	if _cheer_at < 0:
		_cheer_at = since + CHEER_AFTER
		_how_loud = decibels
	else:
		_how_loud = maxf(_how_loud, decibels)


## To everybody, so it comes from no direction.
func _say(what: String) -> void:
	desk.play(what, fights.ears(), BUS, Desk.Rank.MINE)
