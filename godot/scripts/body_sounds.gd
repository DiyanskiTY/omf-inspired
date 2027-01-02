extends RefCounted
## What a body sounds like that is not being struck: a cry, its feet, going somewhere, and what is broken or lit in it.
## Part of fight_sounds.gd, which says who is watched and who is who. Decides nothing.
##
## Nobody speaks. Only somebody who is hit cries out, and seldom: on the first hit of a combo, and a worse one on every tenth
## (the owner, #119), and not again right after the last one. Heavy blows, skills, breaking out and dying have no voice, and holding a blow back is silent (#117).
## With which voice, machine or throat, is chosen on the page "Sound" (#120).
## Steps are quiet and the first to give way when there is too much to hear.

const Desk := preload("res://scripts/sound_desk.gd")
const Loudness := preload("res://scripts/loudness.gd")
const BUS := &"Bodies"
## The hits of a combo that are cried out at, besides the first.
const EVERY := 10
## Ticks until the same fighter cries out at a first hit again. Most combos in a real fight are over after a hit or two, so
## without this it would be every other second.
const RESTS := 300
## How loud, decibels: "a bit more silent" (the owner, #119).
const CRIES := -4.0
## Ticks after the blow until you hear it, or the blow would cover it. The blow still sounds then, so there is no gap.
const PAIN_AFTER := 3
const AGONY_AFTER := 4
## Decibels for steps and dashes of others, and how near they have to be, metres.
const STEPS_OF_OTHERS := -7.0
const DASH_OF_OTHERS := -8.0
const NEAR := 6.0
const OTHERS := -12.0
## Steps are heard only from somebody who really walks: this fast, metres a second, and for so many ticks already. Turning on
## the spot, a small step aside and the feet of a strike are silent. And they are very faint (the owner, #117).
const WALKS := 2.0
const WALKS_FOR := 15
const STEPS := -12.0
const LIMPS := -6.0
## Coming down faster than this he lands, metres a second. At the speed of a jump it is at its loudest.
const LANDS := 2.0
const FULL_FALL := 8.0
## Ticks between two heartbeats in Overdrive, and in its last two seconds.
const BEATS := 48
const BEATS_LAST := 28
const LAST := 120
## Ticks between two sparks of a jammed arm.
const FIZZLES := 32

var fights: Node3D ## fight_sounds.gd
var rival := -1 ## whom you hit last, or who hit you
var desk: Desk

var _tick := 0
var _now: Array = []
var _soon := {} ## slot -> [on which tick, what]: who is about to cry out
var _cried := {} ## slot -> tick of the last cry
var _steps := {} ## slot -> how many
var _walked := {} ## slot -> for how many ticks
var _blades := {} ## which one -> ticket


func clear() -> void:
	_now = []
	for kept: Dictionary in [_soon, _cried, _steps, _walked, _blades]:
		kept.clear()
	rival = -1


# ---- cries

## `who` was hit, in your fight. `had`: how many hits of this combo they had taken the tick before.
func hurt(who: Dictionary, had: int) -> void:
	var hits: int = who.combo_hits
	if hits == 0 or not fights.about(who.robot).has("voice"):
		return
	if hits == 1 or hits < had or had == 0:
		if _tick - _cried.get(who.slot, -RESTS) < RESTS:
			return
		_soon[who.slot] = [_tick + 1 + PAIN_AFTER, "pain"] # this tick counts once everything has happened on it
	elif hits / EVERY > had / EVERY:
		_soon[who.slot] = [_tick + 1 + AGONY_AFTER, "agony"]


func _cry() -> void:
	for slot: int in _soon.keys():
		var who: Dictionary = _now[slot]
		if who.state == "knocked_out": # a knockout is one sound
			_soon.erase(slot)
		elif _soon[slot][0] <= _tick:
			desk.play("%s_%s_%s" % [Loudness.voice, fights.about(who.robot).voice, _soon[slot][1]], who.position + Vector3.UP * 1.5, BUS, Desk.Rank.MINE, CRIES)
			_cried[slot] = _tick
			_soon.erase(slot)


# ---- what touches the floor

## A foot has come down. Called when it is seen, between two ticks.
func step(slot: int) -> void:
	if _walked.get(slot, 0) < WALKS_FOR:
		return
	var f: Dictionary = _now[slot]
	_touch(f, "step", STEPS)
	_steps[slot] = _steps.get(slot, 0) + 1
	if f.slowed > 0 and _steps[slot] % 2 == 0 and _in_my_fight(f):
		desk.play("limp", f.position, BUS, Desk.Rank.LEAST, LIMPS)


func _touch(f: Dictionary, what: String, decibels := 0.0) -> void:
	var sound := "%s_%s" % [what, fights.floor_of] if what == "roll" else "%s_%s_%s" % [what, fights.floor_of, fights.about(f.robot).body]
	_quietly(f, sound, decibels, STEPS_OF_OTHERS)


## Yours, or that of somebody near you.
func _quietly(f: Dictionary, sound: String, decibels: float, others: float, pitch := 1.0) -> void:
	var mine: bool = f.slot == fights.watched
	if mine or f.position.distance_to(_now[fights.watched].position) < NEAR:
		desk.play(sound, f.position, BUS, Desk.Rank.LEAST, decibels + (0.0 if mine else others), pitch)


# ---- once a tick

## After everything else of this tick. `before`: the tick before, empty at the start. `clip_of`: which movement a fighter is
## drawn in. `blades`: what flies.
func on_tick(fighters: Array, before: Array, clip_of: Callable, blades: Array) -> void:
	_tick += 1
	_now = fighters
	for i in fighters.size():
		_walk(fighters[i])
		if before.size() == fighters.size():
			_move(fighters[i], before[i], clip_of)
			_parts(fighters[i], before[i])
	_cry()
	_fly(blades)


func _walk(f: Dictionary) -> void:
	var walks: bool = f.state == "free" and f.grounded and Vector2(f.velocity.x, f.velocity.z).length() > WALKS
	_walked[f.slot] = _walked.get(f.slot, 0) + 1 if walks else 0


func _move(f: Dictionary, was: Dictionary, clip_of: Callable) -> void:
	var body: String = fights.about(f.robot).body
	var begins: bool = f.state != was.state or f.state in ["dodge", "floor_roll"] and f.ticks < was.ticks
	if f.grounded and not was.grounded and f.state not in ["launched", "knockdown", "knocked_out"] and was.velocity.y < -LANDS:
		_touch(f, "stomp", linear_to_db(clampf(-was.velocity.y / FULL_FALL, 0.4, 1.0)))
	elif was.grounded and not f.grounded and f.state == "free" and f.velocity.y > LANDS:
		_quietly(f, "jump_" + body, 0.0, DASH_OF_OTHERS)
	if begins:
		match f.state:
			"dodge": _quietly(f, "dash_" + body, 0.0, DASH_OF_OTHERS)
			"pursuit": _quietly(f, "dash_" + body, 1.0, DASH_OF_OTHERS, 1.12)
			"floor_roll": _quietly(f, "dash_" + body, -5.0, DASH_OF_OTHERS, 0.92)
	if f.state in ["dodge", "floor_roll"] and (begins or f.ticks != was.ticks):
		for touch: Array in fights.about(f.robot).get("touches", {}).get(clip_of.call(f), []):
			if touch[0] == f.ticks:
				_touch(f, touch[1])


## Slowed legs, jammed arms, Overdrive and the glow. Only yours and those of whoever you fight.
func _parts(f: Dictionary, was: Dictionary) -> void:
	if not _in_my_fight(f) or f.state == "knocked_out":
		return
	var mine: bool = f.slot == fights.watched
	var at: Vector3 = f.position + Vector3.UP * 1.2
	if f.jammed > 0 and f.jammed < was.jammed and f.jammed % FIZZLES == 0:
		desk.play("fizzle", at, BUS, Desk.Rank.LEAST)
	if mine and (was.jammed > 0 and f.jammed == 0 or was.slowed > 0 and f.slowed == 0):
		desk.play("works_again", at, BUS, Desk.Rank.MINE)
	if f.overdrive > 0 and was.overdrive > 0 and f.overdrive % (BEATS_LAST if f.overdrive <= LAST else BEATS) == 0:
		desk.play("overdrive_beats", at, BUS, Desk.Rank.LEAST, 0.0 if mine else STEPS_OF_OTHERS)
	elif was.overdrive == 1 and f.overdrive == 0: # not used up by F
		desk.play("power_ends", at, BUS, Desk.Rank.MINE, 0.0 if mine else STEPS_OF_OTHERS)
	elif mine and was.glow == 1 and f.glow == 0 and f.overdrive == 0:
		desk.play("glow_ends", at, BUS, Desk.Rank.LEAST)


## Flying blades sound as long as they fly, from where they are. One that comes at you is a threat.
func _fly(blades: Array) -> void:
	var gone := _blades.duplicate()
	for b: Dictionary in blades:
		var which := Vector2i(b.owner, _tick + b.ticks_left) # the same for as long as it flies
		gone.erase(which)
		if which in _blades:
			desk.move(_blades[which], b.position)
			continue
		var me: Dictionary = _now[fights.watched]
		var to_me: Vector3 = (me.position - b.position) * Vector3(1, 0, 1)
		var mine: bool = b.owner == fights.watched
		var threat: bool = b.team != me.team and to_me.normalized().dot((b.velocity * Vector3(1, 0, 1)).normalized()) > 0.9
		_blades[which] = desk.play("blade_flies", b.position, BUS, Desk.Rank.MINE if mine or threat else Desk.Rank.OTHERS,
			-3.0 if mine else 0.0 if threat else OTHERS, 0.8 if b.radius > 0.7 else 1.0)
	for which: Vector2i in gone:
		desk.end(_blades[which])
		_blades.erase(which)


func _in_my_fight(f: Dictionary) -> bool:
	return f.slot == fights.watched or f.slot == rival
